import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

import 'instrument_label_interpreter.dart';

/// Reconoce un instrumento en una foto. Interfaz para poder simularlo en tests.
abstract class InstrumentRecognizer {
  Future<RecognitionResult> recognize(String imagePath);
  Future<void> dispose();
}

/// Implementación on-device con ML Kit Image Labeling (modelo base). La foto
/// se procesa en el teléfono y no se envía a ningún servidor.
class MlKitInstrumentRecognizer implements InstrumentRecognizer {
  MlKitInstrumentRecognizer({ImageLabeler? labeler})
    : _labeler =
          labeler ??
          ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.3));

  final ImageLabeler _labeler;

  @override
  Future<RecognitionResult> recognize(String imagePath) async {
    final labels = await _labeler.processImage(
      InputImage.fromFilePath(imagePath),
    );
    return InstrumentLabelInterpreter.interpret([
      for (final l in labels) RecognizedLabel(l.label, l.confidence),
    ]);
  }

  @override
  Future<void> dispose() => _labeler.close();
}
