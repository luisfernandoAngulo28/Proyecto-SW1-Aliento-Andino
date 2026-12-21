import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/database/app_database.dart';
import 'package:mobile/features/rankings/data/repositories/ranking_repository.dart';

import '../../helpers/fake_api.dart';

void main() {
  late FakeAdapter adapter;
  late AppDatabase db;
  late RankingRepository repo;

  final entry = {
    'rank': 1,
    'user_id': 'u1',
    'username': 'ana',
    'full_name': 'Ana Quena',
    'total_xp': 500,
  };

  setUp(() {
    adapter = FakeAdapter();
    db = AppDatabase(NativeDatabase.memory());
    repo = RankingRepository(apiClient: fakeApiClient(adapter), db: db);
  });

  tearDown(() async => db.close());

  group('leaderboards con cache offline', () {
    final global = {
      'leaderboard': [entry],
      'my_rank': 4,
      'my_xp': 120,
      'my_level': 3,
    };

    test('global: parsea la respuesta online', () async {
      adapter.on('GET /rankings/global', global);
      final r = await repo.getGlobalLeaderboard();
      expect(r['my_rank'], 4);
      expect((r['leaderboard'] as List).length, 1);
    });

    test('global: sin red devuelve el ultimo snapshot', () async {
      adapter.on('GET /rankings/global', global);
      await repo.getGlobalLeaderboard();
      adapter.onError('GET /rankings/global', 500);
      final r = await repo.getGlobalLeaderboard();
      expect(r['my_xp'], 120);
    });

    test('global: sin red y sin cache propaga el error real', () async {
      adapter.onError('GET /rankings/global', 500);
      expect(repo.getGlobalLeaderboard(), throwsA(isA<DioException>()));
    });

    test('amigos: online y fallback a cache', () async {
      adapter.on('GET /rankings/friends', global);
      expect((await repo.getFriendsLeaderboard())['my_level'], 3);
      adapter.onError('GET /rankings/friends', 503);
      expect((await repo.getFriendsLeaderboard())['my_rank'], 4);
    });

    test('amigos: sin cache propaga', () async {
      adapter.onError('GET /rankings/friends', 503);
      expect(repo.getFriendsLeaderboard(), throwsA(isA<DioException>()));
    });

    test('semanal: online y fallback a cache', () async {
      final weekly = {
        'leaderboard': [entry],
        'my_rank': 2,
        'my_weekly_xp': 80,
        'days_remaining': 3,
      };
      adapter.on('GET /rankings/weekly', weekly);
      expect((await repo.getWeeklyLeaderboard())['days_remaining'], 3);
      adapter.onError('GET /rankings/weekly', 500);
      expect((await repo.getWeeklyLeaderboard())['my_weekly_xp'], 80);
    });

    test('semanal: sin cache propaga', () async {
      adapter.onError('GET /rankings/weekly', 500);
      expect(repo.getWeeklyLeaderboard(), throwsA(isA<DioException>()));
    });

    test('rachas: online, fallback y sin my_rank', () async {
      final streaks = {
        'leaderboard': [
          {'rank': 1, 'user_id': 'u1', 'username': 'ana', 'current_streak': 7},
        ],
        'my_streak': 7,
        'my_longest': 9,
      };
      adapter.on('GET /rankings/streaks', streaks);
      final online = await repo.getStreaksLeaderboard();
      expect(online['my_rank'], 0);
      adapter.onError('GET /rankings/streaks', 500);
      expect((await repo.getStreaksLeaderboard())['my_longest'], 9);
    });

    test('rachas: sin cache propaga', () async {
      adapter.onError('GET /rankings/streaks', 500);
      expect(repo.getStreaksLeaderboard(), throwsA(isA<DioException>()));
    });
  });

  group('instrumento, leccion y XP', () {
    final lb = {
      'items': [
        {'rank': 1, 'user_id': 'u1', 'username': 'ana', 'xp': 300},
      ],
      'user_rank': 5,
    };

    test('por instrumento envia instrumento y alcance', () async {
      adapter.on('GET /v1/rankings/leaderboard', lb);
      final r = await repo.getInstrumentLeaderboard('quena', scope: 'all_time');
      expect(r.items.first.xp, 300);
      expect(adapter.last.queryParameters, {
        'instrument': 'quena',
        'scope': 'all_time',
      });
    });

    test('por instrumento: cache separado por instrumento', () async {
      adapter.on('GET /v1/rankings/leaderboard', lb);
      await repo.getInstrumentLeaderboard('quena');
      adapter.onError('GET /v1/rankings/leaderboard', 500);
      expect((await repo.getInstrumentLeaderboard('quena')).userRank, 5);
      expect(
        repo.getInstrumentLeaderboard('zampona'),
        throwsA(isA<DioException>()),
      );
    });

    test('ranking de leccion parsea mejor puntaje', () async {
      adapter.on('GET /rankings/lesson/l1', {
        'leaderboard': [
          {'rank': 1, 'user_id': 'u1', 'username': 'ana', 'score': 95.5},
        ],
        'my_best_score': 88,
      });
      final r = await repo.getLessonLeaderboard('l1');
      expect(r['my_best_score'], 88.0);
      expect(r['my_rank'], 0);
    });

    test('Mi XP: online, cache y error', () async {
      adapter.on('GET /rankings/my-xp', {'total_xp': 900, 'level': 4});
      expect((await repo.getMyXP()).totalXp, 900);
      adapter.onError('GET /rankings/my-xp', 500);
      expect((await repo.getMyXP()).level, 4);
    });

    test('Mi XP sin cache propaga el error', () async {
      adapter.onError('GET /rankings/my-xp', 500);
      expect(repo.getMyXP(), throwsA(isA<DioException>()));
    });
  });

  group('logros', () {
    test('todos los logros con totales', () async {
      adapter.on('GET /rankings/achievements', {
        'achievements': [
          {'id': 'a1', 'code': 'first', 'name': 'Primera', 'is_unlocked': true},
        ],
        'total_unlocked': 1,
        'total_available': 20,
      });
      final r = await repo.getAllAchievements();
      expect(r['total_available'], 20);
      expect((r['achievements'] as List).length, 1);
    });

    test('logros recientes', () async {
      adapter.on('GET /rankings/achievements/recent', [
        {'id': 'a1', 'code': 'first', 'name': 'Primera'},
      ]);
      final r = await repo.getRecentAchievements();
      expect(r.single.code, 'first');
    });
  });

  test('sin base de datos tampoco falla online', () async {
    final noDb = RankingRepository(apiClient: fakeApiClient(adapter));
    adapter.on('GET /rankings/my-xp', {'total_xp': 1});
    expect((await noDb.getMyXP()).totalXp, 1);
    adapter.onError('GET /rankings/my-xp', 500);
    expect(noDb.getMyXP(), throwsA(isA<DioException>()));
  });
}
