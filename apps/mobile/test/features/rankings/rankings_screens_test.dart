import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/core/connectivity/connectivity_service.dart';
import 'package:mobile/features/rankings/data/models/achievement_model.dart';
import 'package:mobile/features/rankings/data/models/lesson_ranking_model.dart';
import 'package:mobile/features/rankings/data/models/ranking_entry_model.dart';
import 'package:mobile/features/rankings/data/models/user_xp_model.dart';
import 'package:mobile/features/rankings/data/repositories/ranking_repository.dart';
import 'package:mobile/features/rankings/presentation/screens/achievements_screen.dart';
import 'package:mobile/features/rankings/presentation/screens/lesson_ranking_screen.dart';
import 'package:mobile/features/rankings/presentation/screens/my_xp_screen.dart';
import 'package:mobile/features/rankings/presentation/screens/rankings_screen.dart';

class _MockRepo extends Mock implements RankingRepository {}

class _Connectivity extends Fake implements ConnectivityService {
  _Connectivity(this._online);
  final bool _online;

  @override
  Stream<bool> get statusStream => Stream<bool>.value(_online);
}

RankingEntryModel entry(int rank, String name, {int xp = 100}) =>
    RankingEntryModel.fromJson({
      'rank': rank,
      'user_id': 'u$rank',
      'username': name,
      'full_name': 'Nombre $name',
      'total_xp': xp,
      'weekly_xp': xp ~/ 2,
      'level': 2,
      'current_streak': rank,
      'longest_streak': rank + 3,
    });

Widget app(RankingRepository repo, Widget child, {bool online = true}) =>
    MultiRepositoryProvider(
      providers: [
        RepositoryProvider<RankingRepository>.value(value: repo),
        RepositoryProvider<ConnectivityService>.value(
          value: _Connectivity(online),
        ),
      ],
      child: MaterialApp(home: child),
    );

void main() {
  late _MockRepo repo;

  setUp(() => repo = _MockRepo());

  Map<String, dynamic> board(List<RankingEntryModel> entries) => {
    'leaderboard': entries,
    'my_rank': 2,
    'my_xp': 150,
    'my_level': 3,
    'my_weekly_xp': 60,
    'days_remaining': 4,
    'my_streak': 5,
    'my_longest': 9,
  };

  group('RankingsScreen', () {
    testWidgets('muestra el ranking global y cambia de pestana', (
      tester,
    ) async {
      final data = board([entry(1, 'ana', xp: 900), entry(2, 'beto')]);
      when(() => repo.getGlobalLeaderboard()).thenAnswer((_) async => data);
      when(() => repo.getFriendsLeaderboard()).thenAnswer((_) async => data);
      when(() => repo.getWeeklyLeaderboard()).thenAnswer((_) async => data);
      when(() => repo.getStreaksLeaderboard()).thenAnswer((_) async => data);

      await tester.pumpWidget(app(repo, const RankingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Rankings'), findsOneWidget);
      expect(find.textContaining('ana'), findsWidgets);
      verify(() => repo.getGlobalLeaderboard()).called(1);

      for (final tab in ['Amigos', 'Semanal', 'Rachas', 'Global']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
      }
      verify(() => repo.getFriendsLeaderboard()).called(1);
      verify(() => repo.getWeeklyLeaderboard()).called(1);
      verify(() => repo.getStreaksLeaderboard()).called(1);
    });

    testWidgets('error: muestra la causa y permite reintentar', (tester) async {
      var calls = 0;
      when(() => repo.getGlobalLeaderboard()).thenAnswer((_) async {
        calls++;
        if (calls == 1) {
          throw DioException(
            requestOptions: RequestOptions(path: '/rankings/global'),
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: RequestOptions(path: '/rankings/global'),
              statusCode: 500,
              data: {'detail': 'Servidor caido'},
            ),
          );
        }
        return board([entry(1, 'ana')]);
      });

      await tester.pumpWidget(app(repo, const RankingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsOneWidget);

      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('Reintentar'), findsNothing);
      expect(calls, 2);
    });

    testWidgets('sin conexion aparece el aviso de datos guardados', (
      tester,
    ) async {
      when(
        () => repo.getGlobalLeaderboard(),
      ).thenAnswer((_) async => board([entry(1, 'ana')]));
      await tester.pumpWidget(app(repo, const RankingsScreen(), online: false));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin conexión'), findsOneWidget);
    });
  });

  group('MyXPScreen', () {
    testWidgets('muestra las estadisticas de XP', (tester) async {
      when(() => repo.getMyXP()).thenAnswer(
        (_) async => UserXPModel.fromJson({
          'total_xp': 900,
          'weekly_xp': 120,
          'level': 4,
          'current_streak': 3,
          'longest_streak': 8,
          'total_sessions': 12,
          'total_minutes': 95.5,
        }),
      );
      await tester.pumpWidget(app(repo, const MyXPScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Mi Progreso XP'), findsOneWidget);
      expect(find.text('XP Total'), findsOneWidget);
      expect(find.text('Mejor Racha'), findsOneWidget);
      expect(find.text('Sesiones'), findsOneWidget);
    });

    testWidgets('error de carga muestra el mensaje', (tester) async {
      when(() => repo.getMyXP()).thenThrow(Exception('boom'));
      await tester.pumpWidget(app(repo, const MyXPScreen()));
      await tester.pumpAndSettle();
      expect(find.text('XP Total'), findsNothing);
      expect(find.byType(Text), findsWidgets);
    });
  });

  group('LessonRankingScreen', () {
    testWidgets('lista el ranking de la leccion con su titulo', (tester) async {
      when(() => repo.getLessonLeaderboard('l1')).thenAnswer(
        (_) async => {
          'leaderboard': [
            LessonRankingModel.fromJson({
              'rank': 1,
              'user_id': 'u1',
              'username': 'ana',
              'full_name': 'Ana Quena',
              'score': 98.5,
              'tempo_accuracy': 90.0,
            }),
          ],
          'my_best_score': 80.0,
          'my_rank': 3,
        },
      );
      await tester.pumpWidget(
        app(
          repo,
          const LessonRankingScreen(lessonId: 'l1', lessonTitle: 'Escala'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ranking: Escala'), findsOneWidget);
      expect(find.textContaining('Ana Quena'), findsWidgets);
    });

    testWidgets('sin titulo usa el titulo generico', (tester) async {
      when(() => repo.getLessonLeaderboard('l2')).thenAnswer(
        (_) async => {
          'leaderboard': <LessonRankingModel>[],
          'my_best_score': 0.0,
          'my_rank': 0,
        },
      );
      await tester.pumpWidget(
        app(repo, const LessonRankingScreen(lessonId: 'l2')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ranking de Lección'), findsOneWidget);
    });
  });

  group('AchievementsScreen', () {
    AchievementModel ach(String id, String category, {bool unlocked = false}) =>
        AchievementModel.fromJson({
          'id': id,
          'code': id,
          'name': 'Logro $id',
          'description': 'desc',
          'category': category,
          'is_unlocked': unlocked,
          'rarity': 'rare',
          'requirement_value': 5,
          'progress': 2,
        });

    testWidgets('muestra logros y filtra por categoria', (tester) async {
      when(() => repo.getAllAchievements()).thenAnswer(
        (_) async => {
          'achievements': [
            ach('a1', 'practice', unlocked: true),
            ach('a2', 'streak'),
          ],
          'total_unlocked': 1,
          'total_available': 2,
        },
      );
      await tester.pumpWidget(app(repo, const AchievementsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Logros'), findsOneWidget);
      expect(find.text('Logro a1'), findsOneWidget);
      expect(find.text('Logro a2'), findsOneWidget);

      await tester.tap(find.text('Racha'));
      await tester.pumpAndSettle();
      expect(find.text('Logro a1'), findsNothing);
      expect(find.text('Logro a2'), findsOneWidget);

      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text('Logro a1'), findsOneWidget);
    });

    testWidgets('error de carga muestra el aviso', (tester) async {
      when(() => repo.getAllAchievements()).thenThrow(Exception('x'));
      await tester.pumpWidget(app(repo, const AchievementsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Error al cargar logros'), findsOneWidget);
    });
  });
}
