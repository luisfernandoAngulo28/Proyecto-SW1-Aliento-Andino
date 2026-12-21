import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/core/connectivity/connectivity_service.dart';
import 'package:mobile/core/network/network_error.dart';
import 'package:mobile/features/lessons/data/models/progress_stats_model.dart';
import 'package:mobile/features/lessons/data/repositories/practice_repository.dart';
import 'package:mobile/features/lessons/presentation/bloc/progress/progress_bloc.dart';
import 'package:mobile/features/lessons/presentation/bloc/progress/progress_event.dart';
import 'package:mobile/features/lessons/presentation/bloc/progress/progress_state.dart';
import 'package:mobile/features/lessons/presentation/screens/progress_screen.dart';

import '../profile/practice_history_test_helpers.dart';

class _MockProgressBloc extends MockBloc<ProgressEvent, ProgressState>
    implements ProgressBloc {}

class _MockPracticeRepo extends Mock implements PracticeRepository {}

class _Online extends Fake implements ConnectivityService {
  @override
  Stream<bool> get statusStream => Stream<bool>.value(true);
}

class _FakeEvent extends Fake implements ProgressEvent {}

void main() {
  late _MockProgressBloc bloc;
  late _MockPracticeRepo repo;

  setUpAll(() => registerFallbackValue(_FakeEvent()));

  setUp(() {
    bloc = _MockProgressBloc();
    repo = _MockPracticeRepo();
    when(() => repo.getWeeklyChallenges()).thenAnswer(
      (_) async => (
        challenges: <WeeklyChallengeModel>[
          const WeeklyChallengeModel(
            key: 'days',
            title: 'Practica 5 dias',
            description: 'Constancia',
            target: 5,
            progress: 3,
            completed: false,
          ),
          const WeeklyChallengeModel(
            key: 'xp',
            title: 'Gana 500 XP',
            description: 'XP',
            target: 500,
            progress: 500,
            completed: true,
          ),
          const WeeklyChallengeModel(
            key: 'otro',
            title: 'Reto raro',
            description: 'x',
            target: 1,
            progress: 0,
            completed: false,
          ),
        ],
        daysRemaining: 1,
      ),
    );
  });

  Widget app() => MultiRepositoryProvider(
    providers: [
      RepositoryProvider<PracticeRepository>.value(value: repo),
      RepositoryProvider<ConnectivityService>.value(value: _Online()),
    ],
    child: BlocProvider<ProgressBloc>.value(
      value: bloc,
      child: const MaterialApp(home: ProgressScreen()),
    ),
  );

  ProgressLoaded loaded({
    bool withHistory = true,
    String? favorite = 'Soplo',
  }) => ProgressLoaded(
    stats: ProgressStatsModel(
      totalSessions: 12,
      totalLessonsPlayed: 5,
      averageScore: 78.6,
      bestScore: 98,
      totalPracticeTime: 3600,
      lessonsCompleted: 4,
      currentStreak: 6,
      favoriteCategory: favorite,
    ),
    weeklyData: const [
      WeeklyDataPoint(
        date: '2026-12-14',
        sessionsCount: 2,
        averageScore: 80,
        practiceMinutes: 20,
      ),
      WeeklyDataPoint(date: '2026-12-15'),
    ],
    history: withHistory
        ? [
            historySession('s1', score: 92, title: 'Escala de Re'),
            historySession('s2', score: 60, title: 'Llorando se fue'),
            historySession('s3', score: 20, title: 'Zampona basica'),
          ]
        : const [],
  );

  testWidgets('al abrir pide estadisticas, semana e historial', (tester) async {
    when(() => bloc.state).thenReturn(const ProgressInitial());
    await tester.pumpWidget(app());
    verify(() => bloc.add(const ProgressLoadStats())).called(1);
    verify(() => bloc.add(const ProgressLoadWeekly())).called(1);
    verify(() => bloc.add(const ProgressLoadHistory())).called(1);
  });

  testWidgets('cargando muestra el indicador', (tester) async {
    when(() => bloc.state).thenReturn(const ProgressLoading());
    await tester.pumpWidget(app());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('muestra estadisticas, desafios e historial', (tester) async {
    when(() => bloc.state).thenReturn(loaded());
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('Mi Progreso'), findsOneWidget);
    expect(find.text('Score Promedio'), findsOneWidget);
    expect(find.text('Sesiones'), findsOneWidget);
    expect(find.text('6 días'), findsOneWidget);
    expect(find.text('Progreso Semanal'), findsOneWidget);
    expect(find.text('Categoría Favorita'), findsOneWidget);
    expect(find.text('Soplo'), findsOneWidget);
    expect(find.text('Desafíos de la semana'), findsOneWidget);
    expect(find.text('Resetea en 1 día'), findsOneWidget);
    expect(find.text('Practica 5 dias'), findsOneWidget);
    expect(find.text('Historial Reciente'), findsOneWidget);
    expect(find.text('Escala de Re'), findsOneWidget);
    expect(find.text('92%'), findsWidgets);
    expect(find.text('20%'), findsWidgets);
  });

  testWidgets('sin historial ni categoria favorita', (tester) async {
    when(
      () => bloc.state,
    ).thenReturn(loaded(withHistory: false, favorite: null));
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('No hay sesiones recientes'), findsOneWidget);
    expect(find.text('Categoría Favorita'), findsNothing);
  });

  testWidgets('sin desafios la seccion no aparece', (tester) async {
    when(() => repo.getWeeklyChallenges()).thenAnswer(
      (_) async => (challenges: <WeeklyChallengeModel>[], daysRemaining: 0),
    );
    when(() => bloc.state).thenReturn(loaded());
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Desafíos de la semana'), findsNothing);
  });

  testWidgets('error muestra la causa y reintenta', (tester) async {
    when(() => bloc.state).thenReturn(const ProgressError('Servidor caido'));
    await tester.pumpWidget(app());
    expect(find.text('Servidor caido'), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    verify(() => bloc.add(const ProgressLoadStats())).called(2);
  });

  testWidgets('sin conexion usa el icono de wifi apagado', (tester) async {
    when(() => bloc.state).thenReturn(const ProgressError(offlineMessage));
    await tester.pumpWidget(app());
    expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
  });
}
