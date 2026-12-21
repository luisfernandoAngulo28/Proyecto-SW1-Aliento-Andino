import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../instrument_label_interpreter.dart';
import '../instrument_recognizer.dart';

/// Reconoce con la cámara si el usuario sostiene un instrumento de viento.
///
/// 100% on-device: la foto se analiza en el teléfono y se borra al terminar.
/// El modelo base no distingue quena, zampoña o tarka; la pantalla lo dice
/// con claridad en lugar de aparentar más precisión.
class InstrumentRecognitionScreen extends StatefulWidget {
  const InstrumentRecognitionScreen({super.key, this.recognizer});

  /// Inyectable para pruebas; por defecto usa ML Kit.
  final InstrumentRecognizer? recognizer;

  @override
  State<InstrumentRecognitionScreen> createState() =>
      _InstrumentRecognitionScreenState();
}

class _InstrumentRecognitionScreenState
    extends State<InstrumentRecognitionScreen> {
  late final InstrumentRecognizer _recognizer =
      widget.recognizer ?? MlKitInstrumentRecognizer();
  CameraController? _camera;
  String? _error;
  bool _busy = false;
  RecognitionResult? _result;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw CameraException('NoCamera', 'Este dispositivo no tiene cámara.');
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.code.startsWith('CameraAccess')
            ? 'Permiso de cámara denegado. Actívalo en los ajustes del teléfono.'
            : 'No se pudo abrir la cámara: ${e.description ?? e.code}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'No se pudo abrir la cámara: $e');
    }
  }

  Future<void> _recognize() async {
    final camera = _camera;
    if (camera == null || _busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _busy = true;
      _error = null;
    });
    XFile? shot;
    try {
      shot = await camera.takePicture();
      final result = await _recognizer.recognize(shot.path);
      if (mounted) setState(() => _result = result);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo analizar la foto: $e');
    } finally {
      if (shot != null) {
        try {
          await File(shot.path).delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _camera?.dispose();
    _recognizer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final camera = _camera;
    return Scaffold(
      appBar: AppBar(title: const Text('Reconocer instrumento')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: camera == null
                      ? Center(
                          child: _error == null
                              ? const CircularProgressIndicator()
                              : Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    _error!,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ),
                        )
                      : CameraPreview(camera),
                ),
              ),
              const SizedBox(height: 12),
              if (_result != null) _ResultCard(result: _result!),
              if (_error != null && camera != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: camera == null || _busy ? null : _recognize,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                ),
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.camera_alt_rounded),
                label: Text(_busy ? 'Analizando…' : 'Reconocer instrumento'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final RecognitionResult result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, title, detail) = switch (result.kind) {
      RecognitionKind.windInstrument => (
        Icons.check_circle_rounded,
        'Instrumento de viento detectado',
        'El modelo reconoció "${result.matched!.label}" '
            '(${(result.matched!.confidence * 100).round()}%). Puede distinguir '
            'un aerófono, pero no si es quena, zampoña o tarka.',
      ),
      RecognitionKind.musicalInstrument => (
        Icons.music_note_rounded,
        'Instrumento musical detectado',
        'El modelo reconoció un instrumento musical, pero no puede confirmar '
            'que sea de viento. Acércalo y mejora la luz.',
      ),
      RecognitionKind.none => (
        Icons.help_outline_rounded,
        'No se reconoció un instrumento',
        'Encuadra el instrumento completo, con buena luz, y vuelve a intentar.',
      ),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 6),
            Text(detail, style: theme.textTheme.bodySmall),
            if (result.allLabels.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Etiquetas: ${result.allLabels.take(4).map((l) => '${l.label} ${(l.confidence * 100).round()}%').join(' · ')}',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
