import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/features/lessons/data/models/lesson_model.dart';
import 'package:mobile/features/lessons/data/models/note_sequence_model.dart';
import 'package:mobile/features/lessons/data/models/practice_session_model.dart';
import 'package:mobile/features/lessons/data/repositories/lesson_repository.dart';
import 'package:mobile/features/lessons/data/repositories/practice_repository.dart';
import 'package:mobile/features/lessons/presentation/bloc/practice/practice_bloc.dart';
import 'package:mobile/features/lessons/presentation/bloc/practice/practice_event.dart';
import 'package:mobile/features/lessons/presentation/bloc/practice/practice_state.dart';

class MockPracticeRepository extends Mock implements PracticeRepository {}

class MockLessonRepository extends Mock implements LessonRepository {}

NoteSequenceModel n(
  int pos,
  String note, {
  bool rest = false,
  String? hand,
  int? group,
}) => NoteSequenceModel(
  id: 'n$pos',
  position: pos,
  note: note,
  duration: 1,
  isRest: rest,
  hand: hand,
  chordGroup: group,
  isChord: group != null,
);

LessonModel lesson({String difficulty = 'principiante'}) => LessonModel(
  id: 'l1',
  categoryId: 'c1',
  title: 'Leccion',
  description: 'd',
  instrument: 'quena',
  difficulty: difficulty,
  tempoBpm: 90,
  notesCount: 3,
);

void main() {
  late MockPracticeRepository practice;
  late MockLessonRepository lessons;

  PracticeBloc build() =>
      PracticeBloc(practiceRepository: practice, lessonRepository: lessons);

  setUp(() {
    practice = MockPracticeRepository();
    lessons = MockLessonRepository();
    when(
      () => lessons.getLessonDetail('l1'),
    ).thenAnswer((_) async => {'lesson': lesson()});
  });

  final three = [n(1, 'G4'), n(2, 'A4'), n(3, 'B4')];

  Future<PracticeBloc> started(List<NoteSequenceModel> notes) async {
    final bloc = build();
    bloc.add(PracticeStart(lessonId: 'l1', expectedNotes: notes));
    await bloc.stream.firstWhere((s) => s is! PracticeInitial);
    return bloc;
  }

  group('inicio', () {
    blocTest<PracticeBloc, PracticeState>(
      'emite Playing con la primera nota esperada',
      build: build,
      act: (b) => b.add(PracticeStart(lessonId: 'l1', expectedNotes: three)),
      expect: () => [
        isA<PracticePlaying>()
            .having((s) => s.currentExpectedNote, 'nota', 'G4')
            .having((s) => s.octaveStrict, 'octava estricta', false),
      ],
    );

    blocTest<PracticeBloc, PracticeState>(
      'solo silencios: error honesto',
      build: build,
      act: (b) => b.add(
        PracticeStart(lessonId: 'l1', expectedNotes: [n(1, 'R', rest: true)]),
      ),
      expect: () => [isA<PracticeError>()],
    );

    blocTest<PracticeBloc, PracticeState>(
      'falla la carga de la leccion: muestra la causa real',
      build: () {
        when(() => lessons.getLessonDetail('l1')).thenThrow(Exception('boom'));
        return build();
      },
      act: (b) => b.add(PracticeStart(lessonId: 'l1', expectedNotes: three)),
      expect: () => [
        isA<PracticeError>().having((s) => s.message, 'msg', contains('boom')),
      ],
    );

    blocTest<PracticeBloc, PracticeState>(
      'leccion intermedia exige octava',
      build: () {
        when(
          () => lessons.getLessonDetail('l1'),
        ).thenAnswer((_) async => {'lesson': lesson(difficulty: 'intermedio')});
        return build();
      },
      act: (b) => b.add(PracticeStart(lessonId: 'l1', expectedNotes: three)),
      expect: () => [
        isA<PracticePlaying>().having((s) => s.octaveStrict, 'estricta', true),
      ],
    );
  });

  group('avance y score', () {
    test('acertar todo a la primera da 100 y completa', () async {
      final bloc = await started(three);
      final done = bloc.stream.firstWhere((s) => s is PracticeCompleted);
      for (var i = 0; i < 3; i++) {
        bloc.add(PracticeNoteCorrect(i));
      }
      final s = await done as PracticeCompleted;
      expect(s.score, 100);
      expect(s.correctNotes, 3);
      expect(s.totalNotes, 3);
      expect(s.wrongNotes, 0);
      await bloc.close();
    });

    test('un error en una nota baja el score de primer intento', () async {
      final bloc = await started(three);
      final done = bloc.stream.firstWhere((s) => s is PracticeCompleted);
      bloc
        ..add(
          const PracticeNoteWrong(position: 0, expected: 'G4', played: 'A4'),
        )
        ..add(const PracticeNoteCorrect(0))
        ..add(const PracticeNoteCorrect(1))
        ..add(const PracticeNoteCorrect(2));
      final s = await done as PracticeCompleted;
      expect(s.score, closeTo(66.67, 0.1));
      expect(s.wrongNotes, 1);
      expect(s.errorsDetail.single['played'], 'A4');
      await bloc.close();
    });

    blocTest<PracticeBloc, PracticeState>(
      'error: sigue en la misma nota y avisa lo tocado',
      build: build,
      act: (b) async {
        b.add(PracticeStart(lessonId: 'l1', expectedNotes: three));
        await Future<void>.delayed(Duration.zero);
        b.add(
          const PracticeNoteWrong(position: 0, expected: 'G4', played: 'C4'),
        );
      },
      skip: 1,
      expect: () => [
        isA<PracticePlaying>()
            .having((s) => s.currentPosition, 'pos', 0)
            .having((s) => s.lastWrongPlayed, 'tocado', 'C4')
            .having((s) => s.wrongCount, 'errores', 1),
      ],
    );

    test('salta los silencios', () async {
      final bloc = await started([
        n(1, 'G4'),
        n(2, 'R', rest: true),
        n(3, 'A4'),
      ]);
      final next = bloc.stream.first;
      bloc.add(const PracticeNoteCorrect(0));
      final s = await next as PracticePlaying;
      expect(s.currentPosition, 2);
      expect(s.currentExpectedNote, 'A4');
      await bloc.close();
    });
  });

  group('pausa, reanudar y reintentar', () {
    test('pausa, reintentar y reanudar', () async {
      final bloc = await started(three);
      final states = <PracticeState>[];
      final sub = bloc.stream.listen(states.add);
      bloc
        ..add(const PracticePause())
        ..add(const PracticeRetry())
        ..add(const PracticePause())
        ..add(const PracticeResume());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(states[0], isA<PracticePaused>());
      expect((states[1] as PracticePlaying).currentPosition, 0);
      expect(states[2], isA<PracticePaused>());
      expect((states[3] as PracticePlaying).currentPosition, 1);
      await sub.cancel();
      await bloc.close();
    });

    test('reanudar en la ultima nota completa la leccion', () async {
      final bloc = await started([n(1, 'G4')]);
      final done = bloc.stream.firstWhere((s) => s is PracticeCompleted);
      bloc.add(const PracticeResume());
      expect(await done, isA<PracticeCompleted>());
      await bloc.close();
    });

    test('reiniciar vuelve a la primera nota y limpia errores', () async {
      final bloc = await started(three);
      bloc
        ..add(
          const PracticeNoteWrong(position: 0, expected: 'G4', played: 'F4'),
        )
        ..add(const PracticeNoteCorrect(0));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final next = bloc.stream.first;
      bloc.add(const PracticeRestart());
      final s = await next as PracticePlaying;
      expect(s.currentPosition, 0);
      expect(s.wrongCount, 0);
      expect(s.correctCount, 0);
      await bloc.close();
    });

    blocTest<PracticeBloc, PracticeState>(
      'reiniciar sin notas cargadas no hace nada',
      build: build,
      act: (b) => b.add(const PracticeRestart()),
      expect: () => <PracticeState>[],
    );
  });

  group('manos', () {
    final both = [
      n(1, 'G4', hand: 'left'),
      n(2, 'A4', hand: 'right'),
      n(3, 'B4', hand: 'right'),
    ];

    test('filtro disponible solo si hay ambas manos', () async {
      final bloc = await started(both);
      expect((bloc.state as PracticePlaying).handFilterAvailable, isTrue);
      await bloc.close();
      final single = await started(three);
      expect((single.state as PracticePlaying).handFilterAvailable, isFalse);
      await single.close();
    });

    test('elegir la mano derecha reinicia con esas notas', () async {
      final bloc = await started(both);
      final next = bloc.stream.first;
      bloc.add(const PracticeSetHand('right'));
      final s = await next as PracticePlaying;
      expect(s.handFilter, 'right');
      expect(s.notes.length, 2);
      expect(s.currentExpectedNote, 'A4');
      await bloc.close();
    });

    test('mano sin notas tocables se ignora', () async {
      final bloc = await started(both);
      final states = <PracticeState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(const PracticeSetHand('none'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(states, isEmpty);
      await sub.cancel();
      await bloc.close();
    });
  });

  group('loop de seccion', () {
    test('al llegar al final del rango vuelve al inicio', () async {
      final bloc = await started([
        n(1, 'G4'),
        n(2, 'A4'),
        n(3, 'B4'),
        n(4, 'C5'),
      ]);
      bloc.add(const PracticeSetLoop(enabled: true, start: 1, end: 2));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((bloc.state as PracticePlaying).currentPosition, 1);
      bloc
        ..add(const PracticeNoteCorrect(1))
        ..add(const PracticeNoteCorrect(2));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((bloc.state as PracticePlaying).currentPosition, 1);
      await bloc.close();
    });

    test('desactivar el loop deja avanzar hasta completar', () async {
      final bloc = await started([n(1, 'G4'), n(2, 'A4')]);
      bloc.add(const PracticeSetLoop(enabled: false, start: 0, end: 1));
      final done = bloc.stream.firstWhere((s) => s is PracticeCompleted);
      bloc
        ..add(const PracticeNoteCorrect(0))
        ..add(const PracticeNoteCorrect(1));
      expect(await done, isA<PracticeCompleted>());
      await bloc.close();
    });

    test('rango de solo silencios apaga el loop', () async {
      final bloc = await started([
        n(1, 'G4'),
        n(2, 'R', rest: true),
        n(3, 'A4'),
      ]);
      final states = <PracticeState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(const PracticeSetLoop(enabled: true, start: 1, end: 1));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(states, isEmpty);
      await sub.cancel();
      await bloc.close();
    });

    test('el loop no parte un acorde', () async {
      final bloc = await started([
        n(1, 'G4'),
        n(2, 'B4', group: 1),
        n(3, 'D5', group: 1),
        n(4, 'C5'),
      ]);
      bloc.add(const PracticeSetLoop(enabled: true, start: 2, end: 2));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((bloc.state as PracticePlaying).currentPosition, 1);
      await bloc.close();
    });
  });

  group('completar y enviar', () {
    test('PracticeComplete calcula el score con los aciertos', () async {
      final bloc = await started(three);
      bloc.add(const PracticeNoteCorrect(0));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final done = bloc.stream.firstWhere((s) => s is PracticeCompleted);
      bloc.add(const PracticeComplete());
      final s = await done as PracticeCompleted;
      expect(s.score, closeTo(33.33, 0.1));
      await bloc.close();
    });

    test('enviar resultado entrega sesion y feedback de IA', () async {
      final session = PracticeSessionModel.fromJson({
        'id': 's1',
        'user_id': 'u1',
        'lesson_id': 'l1',
        'score': 100,
        'correct_notes': 3,
        'total_notes': 3,
        'wrong_notes': 0,
        'missed_notes': 0,
        'average_tempo': 90,
        'expected_tempo': 90,
        'tempo_accuracy': 100,
        'total_time_seconds': 5,
        'xp_earned': 10,
        'completed': true,
      });
      when(
        () => practice.submitPractice(
          lessonId: any(named: 'lessonId'),
          score: any(named: 'score'),
          correctNotes: any(named: 'correctNotes'),
          totalNotes: any(named: 'totalNotes'),
          wrongNotes: any(named: 'wrongNotes'),
          missedNotes: any(named: 'missedNotes'),
          averageTempo: any(named: 'averageTempo'),
          totalTimeSeconds: any(named: 'totalTimeSeconds'),
          errorsDetail: any(named: 'errorsDetail'),
        ),
      ).thenAnswer((_) async => {'session': session, 'ai_feedback': 'Bien'});
      final bloc = await started(three);
      final next = bloc.stream.first;
      bloc.add(
        const PracticeSubmitResult(
          score: 100,
          correctNotes: 3,
          wrongNotes: 0,
          missedNotes: 0,
          averageTempo: 90,
          totalTimeSeconds: 5,
          errorsDetail: [],
        ),
      );
      final s = await next as PracticeResultSubmitted;
      expect(s.aiFeedback, 'Bien');
      expect(s.session.id, 's1');
      await bloc.close();
    });

    test('si falla el envio, muestra el error real', () async {
      when(
        () => practice.submitPractice(
          lessonId: any(named: 'lessonId'),
          score: any(named: 'score'),
          correctNotes: any(named: 'correctNotes'),
          totalNotes: any(named: 'totalNotes'),
          wrongNotes: any(named: 'wrongNotes'),
          missedNotes: any(named: 'missedNotes'),
          averageTempo: any(named: 'averageTempo'),
          totalTimeSeconds: any(named: 'totalTimeSeconds'),
          errorsDetail: any(named: 'errorsDetail'),
        ),
      ).thenThrow(Exception('sin red'));
      final bloc = await started(three);
      final next = bloc.stream.first;
      bloc.add(
        const PracticeSubmitResult(
          score: 0,
          correctNotes: 0,
          wrongNotes: 0,
          missedNotes: 3,
          averageTempo: 0,
          totalTimeSeconds: 1,
          errorsDetail: [],
        ),
      );
      final s = await next as PracticeError;
      expect(s.message, contains('sin red'));
      await bloc.close();
    });
  });
}
