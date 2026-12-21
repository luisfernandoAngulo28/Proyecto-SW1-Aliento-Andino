import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/lessons/presentation/services/chord_detector.dart';

List<double> mix(List<double> freqs, {int n = ChordDetector.fftSize}) {
  return List<double>.generate(n, (i) {
    var v = 0.0;
    for (final f in freqs) {
      v += math.sin(2 * math.pi * f * i / ChordDetector.sampleRate);
    }
    return v / freqs.length;
  });
}

DetectedPitch pitch(int midi) => DetectedPitch(
  frequency: 440 * math.pow(2, (midi - 69) / 12).toDouble(),
  magnitude: 1,
  note: 'x',
  midi: midi,
);

void main() {
  final detector = ChordDetector();

  group('detectNotes', () {
    test('buffer corto no devuelve notas', () {
      expect(detector.detectNotes(List.filled(100, 0.5)), isEmpty);
    });

    test('silencio no devuelve notas', () {
      expect(
        detector.detectNotes(List.filled(ChordDetector.fftSize, 0.0)),
        isEmpty,
      );
    });

    test('un tono de A4 se detecta como A4', () {
      final notes = detector.detectNotes(mix([440.0]));
      expect(notes, isNotEmpty);
      expect(notes.first.note, 'A4');
      expect(notes.first.frequency, closeTo(440, 3));
    });

    test('tres tonos dan tres notas y se descartan los armonicos', () {
      // C4 + E4 + G4
      final notes = detector.detectNotes(mix([261.63, 329.63, 392.0]));
      final names = notes.map((n) => n.note).toSet();
      expect(names, containsAll(['C4', 'E4', 'G4']));
      expect(notes.length, lessThanOrEqualTo(4));
    });

    test('maxNotes limita la cantidad', () {
      final notes = detector.detectNotes(
        mix([261.63, 329.63, 392.0, 523.25]),
        maxNotes: 2,
      );
      expect(notes.length, lessThanOrEqualTo(2));
    });

    test('usa solo los ultimos fftSize samples', () {
      final long = [
        ...List<double>.filled(5000, 0.0),
        ...mix([440.0]),
      ];
      expect(detector.detectNotes(long).first.note, 'A4');
    });
  });

  group('identifyChord', () {
    test('menos de 3 notas no es acorde', () {
      expect(detector.identifyChord([pitch(60), pitch(64)]), isNull);
    });

    test('notas repetidas en distinta octava no cuentan como 3', () {
      expect(detector.identifyChord([pitch(60), pitch(72), pitch(64)]), isNull);
    });

    test('mayor, menor, disminuido y aumentado', () {
      expect(
        detector.identifyChord([pitch(60), pitch(64), pitch(67)])!.quality,
        'major',
      );
      final minor = detector.identifyChord([pitch(57), pitch(60), pitch(64)])!;
      expect(minor.quality, 'minor');
      expect(minor.label, 'Am (Menor)');
      expect(
        detector.identifyChord([pitch(59), pitch(62), pitch(65)])!.quality,
        'diminished',
      );
      expect(
        detector.identifyChord([pitch(60), pitch(64), pitch(68)])!.quality,
        'augmented',
      );
    });

    test('inversion de un acorde mayor se reconoce', () {
      final c = detector.identifyChord([pitch(64), pitch(67), pitch(72)])!;
      expect(c.root, 'C');
      expect(c.label, 'C (Mayor)');
    });

    test('notas sin forma de triada no devuelven acorde', () {
      expect(detector.identifyChord([pitch(60), pitch(61), pitch(62)]), isNull);
    });

    test('toString de DetectedPitch es legible', () {
      expect(pitch(69).toString(), contains('440.0Hz'));
    });
  });
}
