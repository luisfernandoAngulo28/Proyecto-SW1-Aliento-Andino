import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'package:mobile/features/practice/posture/pose_frame_source.dart';
import 'package:mobile/features/practice/posture/pose_landmark_mapper.dart';

/// [SUB-06-A] Fuente de fotogramas de pose con **ML Kit Pose Detection**
/// (33 landmarks BlazePose, la misma topología de MediaPipe Pose).
///
/// Abre la cámara frontal, procesa los frames con throttle y emite un
/// [PoseFrame] por cada persona detectada. La inferencia es 100% on-device:
/// ningún fotograma sale del dispositivo. Solo Android (formato NV21).
///
/// Si la cámara o el modelo fallan, [start] lanza la excepción con la causa
/// real; nunca emite landmarks inventados.
class MlKitPoseFrameSource implements PoseFrameSource {
  MlKitPoseFrameSource({PoseDetector? detector})
    : _detector =
          detector ??
          PoseDetector(
            options: PoseDetectorOptions(mode: PoseDetectionMode.stream),
          );

  final PoseDetector _detector;
  final StreamController<PoseFrame> _controller =
      StreamController<PoseFrame>.broadcast();

  CameraController? _camera;
  CameraDescription? _description;
  bool _busy = false;
  bool _disposed = false;
  DateTime _lastRun = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _minInterval = Duration(milliseconds: 70); // ~14 fps

  /// Controlador de cámara activo (para mostrar la vista previa), o `null`.
  CameraController? get cameraController => _camera;

  @override
  Stream<PoseFrame> get poseFrameStream => _controller.stream;

  @override
  Future<void> start() async {
    if (_disposed) {
      throw const PoseTrackingException('El detector de pose ya fue liberado.');
    }
    if (_camera != null) return;
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw const PoseTrackingException(
        'La detección de postura solo está disponible en Android.',
      );
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const PoseTrackingException('Este dispositivo no tiene cámara.');
      }
      final description = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await controller.initialize();
      _description = description;
      _camera = controller;
      await controller.startImageStream(_onImage);
    } on CameraException catch (e) {
      await _releaseCamera();
      if (e.code == 'CameraAccessDenied' ||
          e.code == 'CameraAccessDeniedWithoutPrompt' ||
          e.code == 'CameraAccessRestricted') {
        throw const CameraPermissionDeniedException();
      }
      throw PoseTrackingException(
        'No se pudo abrir la cámara: ${e.description ?? e.code}',
      );
    } on PoseTrackingException {
      await _releaseCamera();
      rethrow;
    } catch (e) {
      await _releaseCamera();
      throw PoseTrackingException('No se pudo iniciar la postura: $e');
    }
  }

  Future<void> _onImage(CameraImage image) async {
    if (_busy || _disposed || _controller.isClosed) return;
    final now = DateTime.now();
    if (now.difference(_lastRun) < _minInterval) return;
    _busy = true;
    _lastRun = now;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final poses = await _detector.processImage(input);
      if (poses.isEmpty || _controller.isClosed) return;

      final rotated = _isSideways(input.metadata!.rotation);
      final width = rotated ? image.height.toDouble() : image.width.toDouble();
      final height = rotated ? image.width.toDouble() : image.height.toDouble();
      _controller.add(
        PoseFrame(
          poseLandmarks: PoseLandmarkMapper.toNormalized(
            poses.first.landmarks,
            width: width,
            height: height,
          ),
        ),
      );
    } catch (e) {
      if (!_controller.isClosed) {
        _controller.addError(
          PoseTrackingException('Fallo al procesar el fotograma: $e'),
        );
      }
    } finally {
      _busy = false;
    }
  }

  static bool _isSideways(InputImageRotation r) =>
      r == InputImageRotation.rotation90deg ||
      r == InputImageRotation.rotation270deg;

  static const Map<DeviceOrientation, int> _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  InputImage? _toInputImage(CameraImage image) {
    final camera = _camera;
    final description = _description;
    if (camera == null || description == null) return null;

    final sensor = description.sensorOrientation;
    final deviceDegrees = _orientations[camera.value.deviceOrientation];
    if (deviceDegrees == null) return null;
    final rotationDegrees =
        description.lensDirection == CameraLensDirection.front
        ? (sensor + deviceDegrees) % 360
        : (sensor - deviceDegrees + 360) % 360;
    final rotation = InputImageRotationValue.fromRawValue(rotationDegrees);
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (rotation == null ||
        format == null ||
        format != InputImageFormat.nv21 ||
        image.planes.length != 1) {
      return null;
    }
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _releaseCamera() async {
    final camera = _camera;
    _camera = null;
    _description = null;
    if (camera == null) return;
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
    } catch (_) {}
    try {
      await camera.dispose();
    } catch (_) {}
  }

  @override
  Future<void> stop() => _releaseCamera();

  @override
  Future<void> dispose() async {
    _disposed = true;
    await _releaseCamera();
    try {
      await _detector.close();
    } catch (_) {}
    await _controller.close();
  }
}
