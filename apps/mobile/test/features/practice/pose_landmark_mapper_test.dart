import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:mobile/features/practice/posture/pose_landmark_mapper.dart';

PoseLandmark _lm(PoseLandmarkType t, double x, double y, {double l = 0.9}) =>
    PoseLandmark(type: t, x: x, y: y, z: 0, likelihood: l);

void main() {
  group('PoseLandmarkMapper', () {
    test('devuelve 33 puntos y respeta el orden de MediaPipe', () {
      final out = PoseLandmarkMapper.toNormalized(
        {
          PoseLandmarkType.nose: _lm(PoseLandmarkType.nose, 240, 320),
          PoseLandmarkType.leftShoulder: _lm(
            PoseLandmarkType.leftShoulder,
            120,
            480,
          ),
          PoseLandmarkType.rightShoulder: _lm(
            PoseLandmarkType.rightShoulder,
            360,
            480,
          ),
        },
        width: 480,
        height: 640,
      );
      expect(out, hasLength(33));
      // Índices MediaPipe: 0 nariz, 11 hombro izq., 12 hombro der.
      expect(out[0].x, closeTo(0.5, 1e-9));
      expect(out[0].y, closeTo(0.5, 1e-9));
      expect(out[11].x, closeTo(0.25, 1e-9));
      expect(out[12].x, closeTo(0.75, 1e-9));
      expect(out[11].y, closeTo(0.75, 1e-9));
      expect(out[11].visibility, closeTo(0.9, 1e-9));
    });

    test('un landmark ausente queda invisible, no inventado', () {
      final out = PoseLandmarkMapper.toNormalized(
        {PoseLandmarkType.nose: _lm(PoseLandmarkType.nose, 10, 10)},
        width: 100,
        height: 100,
      );
      expect(out[13].visibility, 0);
      expect(out[13].x, 0);
    });

    test('limita coordenadas fuera de imagen a [0, 1]', () {
      final out = PoseLandmarkMapper.toNormalized(
        {PoseLandmarkType.nose: _lm(PoseLandmarkType.nose, -50, 900, l: 1.4)},
        width: 100,
        height: 100,
      );
      expect(out[0].x, 0);
      expect(out[0].y, 1);
      expect(out[0].visibility, 1);
    });

    test('dimensiones inválidas no producen NaN', () {
      final out = PoseLandmarkMapper.toNormalized(
        {PoseLandmarkType.nose: _lm(PoseLandmarkType.nose, 10, 10)},
        width: 0,
        height: 0,
      );
      expect(out[0].visibility, 0);
      expect(out[0].x.isNaN, isFalse);
    });
  });
}
