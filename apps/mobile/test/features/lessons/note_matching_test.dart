import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/lessons/presentation/services/note_matching.dart';
import 'package:pitch_detector_dart/pitch_detector.dart';

/// Tono con armónicos y ruido de aire, parecido a un aerófono real.
List<double> _breathyTone(double hz, {double noise = 0.05, int n = 4096}) {
  final rnd = math.Random(7);
  return List.generate(n, (i) {
    final t = i / 44100;
    final tone =
        0.6 * math.sin(2 * math.pi * hz * t) +
        0.2 * math.sin(2 * math.pi * 2 * hz * t) +
        0.08 * math.sin(2 * math.pi * 3 * hz * t);
    return tone + noise * (rnd.nextDouble() * 2 - 1);
  });
}

void main() {
  group('noteNameToFrequency', () {
    test('A4 = 440 Hz y C4 ~ 261.63 Hz', () {
      expect(noteNameToFrequency('A4'), closeTo(440.0, 0.001));
      expect(noteNameToFrequency('C4'), closeTo(261.63, 0.01));
    });

    test('respeta A4 personalizado y alteraciones', () {
      expect(noteNameToFrequency('A4', a4: 442), closeTo(442.0, 0.001));
      expect(noteNameToFrequency('Bb3'), closeTo(233.08, 0.01));
      expect(noteNameToFrequency('F#5'), closeTo(739.99, 0.01));
    });

    test('devuelve null para REST o texto inválido', () {
      expect(noteNameToFrequency('REST'), isNull);
      expect(noteNameToFrequency(''), isNull);
    });
  });

  group('matchesExpectedFrequency', () {
    double detune(double hz, double cents) => hz * math.pow(2, cents / 1200);

    test('acepta la nota exacta y desviaciones de hasta 40 cents', () {
      final a4 = noteNameToFrequency('A4')!;
      for (final c in [0.0, 40.0, -40.0]) {
        expect(
          matchesExpectedFrequency(
            detectedHz: detune(a4, c),
            expected: 'A4',
            tolerateOctave: false,
          ),
          isTrue,
          reason: '$c cents',
        );
      }
    });

    test('rechaza el semitono vecino', () {
      final a4 = noteNameToFrequency('A4')!;
      for (final c in [100.0, -100.0]) {
        expect(
          matchesExpectedFrequency(
            detectedHz: detune(a4, c),
            expected: 'A4',
            tolerateOctave: true,
          ),
          isFalse,
          reason: '$c cents',
        );
      }
    });

    test('la octava solo cuenta si se tolera', () {
      final a5 = noteNameToFrequency('A5')!;
      expect(
        matchesExpectedFrequency(
          detectedHz: a5,
          expected: 'A4',
          tolerateOctave: true,
        ),
        isTrue,
      );
      expect(
        matchesExpectedFrequency(
          detectedHz: a5,
          expected: 'A4',
          tolerateOctave: false,
        ),
        isFalse,
      );
    });

    test('un instrumento afinado a 442 Hz pasa con A4 = 442', () {
      expect(
        matchesExpectedFrequency(
          detectedHz: 442,
          expected: 'A4',
          tolerateOctave: false,
          a4: 442,
        ),
        isTrue,
      );
    });

    test('REST y frecuencia 0 nunca coinciden', () {
      expect(
        matchesExpectedFrequency(
          detectedHz: 440,
          expected: 'REST',
          tolerateOctave: true,
        ),
        isFalse,
      );
      expect(
        matchesExpectedFrequency(
          detectedHz: 0,
          expected: 'A4',
          tolerateOctave: true,
        ),
        isFalse,
      );
    });
  });

  group('YIN con tonos con aire (como quena/zampoña)', () {
    final detector = PitchDetector(audioSampleRate: 44100, bufferSize: 4096);

    for (final note in ['G4', 'A4', 'D5', 'E5', 'A5']) {
      test('reconoce $note con confianza >= 0.80 y coincide', () async {
        final hz = noteNameToFrequency(note)!;
        final r = await detector.getPitchFromFloatBuffer(_breathyTone(hz));
        expect(r.pitched, isTrue);
        expect(r.probability, greaterThanOrEqualTo(0.80));
        expect(
          matchesExpectedFrequency(
            detectedHz: r.pitch,
            expected: note,
            tolerateOctave: false,
          ),
          isTrue,
          reason: '$note detectada como ${r.pitch} Hz',
        );
      });
    }

    test(
      'reconoce una nota muy soplada (confianza entre 0.80 y 0.92)',
      () async {
        final hz = noteNameToFrequency('A4')!;
        final r = await detector.getPitchFromFloatBuffer(
          _breathyTone(hz, noise: 0.3),
        );
        // Con el umbral anterior (0.92) esta nota se descartaba.
        expect(r.probability, lessThan(0.92));
        expect(r.probability, greaterThanOrEqualTo(0.80));
        expect(
          matchesExpectedFrequency(
            detectedHz: r.pitch,
            expected: 'A4',
            tolerateOctave: false,
          ),
          isTrue,
        );
      },
    );

    test('no reconoce una nota distinta a la esperada', () async {
      final r = await detector.getPitchFromFloatBuffer(
        _breathyTone(noteNameToFrequency('B4')!),
      );
      expect(
        matchesExpectedFrequency(
          detectedHz: r.pitch,
          expected: 'A4',
          tolerateOctave: true,
        ),
        isFalse,
      );
    });
  });
}
