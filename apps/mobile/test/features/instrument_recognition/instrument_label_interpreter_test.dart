import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/instrument_recognition/instrument_label_interpreter.dart';

void main() {
  group('InstrumentLabelInterpreter', () {
    test('una flauta con buena confianza es un instrumento de viento', () {
      final r = InstrumentLabelInterpreter.interpret(const [
        RecognizedLabel('Hand', 0.9),
        RecognizedLabel('Flute', 0.82),
        RecognizedLabel('Musical instrument', 0.7),
      ]);
      expect(r.kind, RecognitionKind.windInstrument);
      expect(r.matched!.label, 'Flute');
    });

    test('solo "Musical instrument" no afirma que sea de viento', () {
      final r = InstrumentLabelInterpreter.interpret(const [
        RecognizedLabel('Musical instrument', 0.8),
      ]);
      expect(r.kind, RecognitionKind.musicalInstrument);
    });

    test('etiquetas bajo la confianza mínima se ignoran', () {
      final r = InstrumentLabelInterpreter.interpret(const [
        RecognizedLabel('Flute', 0.4),
      ]);
      expect(r.kind, RecognitionKind.none);
      expect(r.matched, isNull);
    });

    test('sin etiquetas relevantes no reconoce nada', () {
      final r = InstrumentLabelInterpreter.interpret(const [
        RecognizedLabel('Table', 0.95),
        RecognizedLabel('Furniture', 0.9),
      ]);
      expect(r.kind, RecognitionKind.none);
      expect(r.allLabels.first.label, 'Table');
    });

    test('ignora mayúsculas y espacios y ordena por confianza', () {
      final r = InstrumentLabelInterpreter.interpret(const [
        RecognizedLabel('  PAN FLUTE ', 0.6),
        RecognizedLabel('Hand', 0.95),
      ]);
      expect(r.kind, RecognitionKind.windInstrument);
      expect(r.allLabels.first.label, 'Hand');
    });

    test('lista vacía no rompe', () {
      expect(
        InstrumentLabelInterpreter.interpret(const []).kind,
        RecognitionKind.none,
      );
    });
  });
}
