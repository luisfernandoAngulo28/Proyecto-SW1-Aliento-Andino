/// Etiqueta devuelta por el modelo de visión (nombre en inglés + confianza).
class RecognizedLabel {
  final String label;
  final double confidence;

  const RecognizedLabel(this.label, this.confidence);
}

/// Qué tan específico fue el reconocimiento.
enum RecognitionKind {
  /// El modelo vio un aerófono (flauta, instrumento de viento, etc.).
  windInstrument,

  /// El modelo vio un instrumento musical, sin precisar que sea de viento.
  musicalInstrument,

  /// No se reconoció ningún instrumento musical.
  none,
}

/// Resultado interpretado de una foto.
class RecognitionResult {
  final RecognitionKind kind;

  /// Etiqueta que motivó el veredicto (`null` si [kind] es `none`).
  final RecognizedLabel? matched;

  /// Todas las etiquetas devueltas por el modelo, de mayor a menor confianza.
  final List<RecognizedLabel> allLabels;

  const RecognitionResult({
    required this.kind,
    required this.matched,
    required this.allLabels,
  });
}

/// Interpreta las etiquetas del modelo base de ML Kit (on-device).
///
/// El modelo base **no distingue** quena, zampoña o tarka: solo sabe si en la
/// imagen hay un instrumento de viento u otro instrumento musical. Esta clase
/// no inventa más precisión de la que el modelo ofrece.
class InstrumentLabelInterpreter {
  const InstrumentLabelInterpreter._();

  /// Confianza mínima para aceptar una etiqueta.
  static const double minConfidence = 0.5;

  static const Set<String> _windLabels = {
    'flute',
    'pan flute',
    'wind instrument',
    'woodwind instrument',
    'woodwind',
    'recorder',
    'ocarina',
    'clarinet',
    'oboe',
    'saxophone',
    'brass instrument',
    'trumpet',
    'harmonica',
    'bagpipes',
  };

  static const Set<String> _genericLabels = {'musical instrument', 'musical'};

  static RecognitionResult interpret(List<RecognizedLabel> labels) {
    final sorted = [...labels]
      ..sort((a, b) => b.confidence.compareTo(a.confidence));

    RecognizedLabel? firstIn(Set<String> names) {
      for (final l in sorted) {
        if (l.confidence >= minConfidence &&
            names.contains(l.label.trim().toLowerCase())) {
          return l;
        }
      }
      return null;
    }

    final wind = firstIn(_windLabels);
    if (wind != null) {
      return RecognitionResult(
        kind: RecognitionKind.windInstrument,
        matched: wind,
        allLabels: sorted,
      );
    }
    final generic = firstIn(_genericLabels);
    if (generic != null) {
      return RecognitionResult(
        kind: RecognitionKind.musicalInstrument,
        matched: generic,
        allLabels: sorted,
      );
    }
    return RecognitionResult(
      kind: RecognitionKind.none,
      matched: null,
      allLabels: sorted,
    );
  }
}
