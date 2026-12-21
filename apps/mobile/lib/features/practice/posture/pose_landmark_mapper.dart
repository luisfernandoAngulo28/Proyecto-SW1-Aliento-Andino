import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import 'package:mobile/features/practice/posture/posture_scorer.dart';

/// Convierte los landmarks de ML Kit (píxeles) al formato normalizado que
/// consume [PostureAnalyzer]: 33 puntos en el mismo orden que MediaPipe Pose
/// (0 = nariz, 11/12 = hombros, 13/14 = codos...), con x e y en [0, 1].
///
/// Un punto que ML Kit no devolvió queda con `visibility = 0` para que el
/// análisis lo ignore, sin inventar su posición.
class PoseLandmarkMapper {
  const PoseLandmarkMapper._();

  /// Cantidad de landmarks de pose corporal (BlazePose).
  static const int landmarkCount = 33;

  /// [width] y [height] son las dimensiones de la imagen ya girada (la que
  /// ML Kit usa como sistema de coordenadas).
  static List<NormalizedLandmark> toNormalized(
    Map<PoseLandmarkType, PoseLandmark> landmarks, {
    required double width,
    required double height,
  }) {
    assert(PoseLandmarkType.values.length == landmarkCount);
    return List<NormalizedLandmark>.generate(landmarkCount, (i) {
      final lm = landmarks[PoseLandmarkType.values[i]];
      if (lm == null || width <= 0 || height <= 0) {
        return const NormalizedLandmark(x: 0, y: 0, z: 0, visibility: 0);
      }
      return NormalizedLandmark(
        x: (lm.x / width).clamp(0.0, 1.0),
        y: (lm.y / height).clamp(0.0, 1.0),
        // ML Kit da z en la misma escala que x (píxeles); se normaliza igual.
        z: lm.z / width,
        visibility: lm.likelihood.clamp(0.0, 1.0),
      );
    });
  }
}
