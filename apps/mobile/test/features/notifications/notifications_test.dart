import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/features/notifications/data/notification_model.dart';
import 'package:mobile/features/notifications/data/notification_repository.dart';
import 'package:mobile/features/notifications/presentation/screens/notifications_screen.dart';

import '../../helpers/fake_api.dart';

class _MockRepo extends Mock implements NotificationRepository {}

Map<String, dynamic> json(
  String id,
  String type, {
  bool read = false,
  Map<String, dynamic>? data,
}) => {
  'id': id,
  'type': type,
  'title': 'Titulo $id',
  'body': 'Cuerpo $id',
  'data': data,
  'is_read': read,
  'created_at': DateTime.now()
      .subtract(const Duration(minutes: 5))
      .toIso8601String(),
};

void main() {
  group('NotificationRepository', () {
    late FakeAdapter adapter;
    late NotificationRepository repo;

    setUp(() {
      adapter = FakeAdapter();
      repo = NotificationRepository(apiClient: fakeApiClient(adapter));
    });

    test('list parsea items, total y no leidas', () async {
      adapter.on('GET /notifications', {
        'items': [json('n1', 'like')],
        'total': 7,
        'unread_count': 3,
      });
      final r = await repo.list(limit: 10);
      expect(r.items.single.id, 'n1');
      expect(r.total, 7);
      expect(r.unreadCount, 3);
      expect(adapter.last.queryParameters, {'limit': 10});
    });

    test('list sin totales usa cero', () async {
      adapter.on('GET /notifications', {'items': <dynamic>[]});
      final r = await repo.list();
      expect(r.total, 0);
      expect(r.unreadCount, 0);
    });

    test('contador, marcar una y marcar todas', () async {
      adapter.on('GET /notifications/unread-count', {'unread_count': 4});
      adapter.on('POST /notifications/mark-read/n1', {});
      adapter.on('POST /notifications/mark-all-read', {});
      expect(await repo.unreadCount(), 4);
      await repo.markRead('n1');
      await repo.markAllRead();
      expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
        'GET /notifications/unread-count',
        'POST /notifications/mark-read/n1',
        'POST /notifications/mark-all-read',
      ]);
    });

    test('contador sin campo devuelve cero', () async {
      adapter.on('GET /notifications/unread-count', {});
      expect(await repo.unreadCount(), 0);
    });
  });

  test('NotificationModel usa valores por defecto', () {
    final m = NotificationModel.fromJson({
      'id': 'x',
      'type': 'otro',
      'title': 't',
      'body': 'b',
    });
    expect(m.isRead, isFalse);
    expect(m.data, isNull);
    expect(m.createdAt, isA<DateTime>());
  });

  group('NotificationsScreen', () {
    late _MockRepo repo;
    late List<String> visited;

    NotificationListResult result(List<Map<String, dynamic>> items) =>
        NotificationListResult(
          items: items.map(NotificationModel.fromJson).toList(),
          total: items.length,
          unreadCount: items.length,
        );

    Widget app() {
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const NotificationsScreen()),
          for (final p in [
            '/social/post/:id',
            '/social/user/:id',
            '/achievements',
            '/lessons',
          ])
            GoRoute(
              path: p,
              builder: (_, state) {
                visited.add(state.uri.toString());
                return Scaffold(body: Text('destino ${state.uri}'));
              },
            ),
        ],
      );
      return RepositoryProvider<NotificationRepository>.value(
        value: repo,
        child: MaterialApp.router(routerConfig: router),
      );
    }

    setUp(() {
      repo = _MockRepo();
      visited = [];
      when(() => repo.markRead(any())).thenAnswer((_) async {});
      when(() => repo.markAllRead()).thenAnswer((_) async {});
    });

    testWidgets('lista las notificaciones con su titulo', (tester) async {
      when(() => repo.list()).thenAnswer(
        (_) async => result([json('1', 'like'), json('2', 'achievement')]),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Notificaciones'), findsOneWidget);
      expect(find.text('Titulo 1'), findsOneWidget);
      expect(find.text('Titulo 2'), findsOneWidget);
    });

    testWidgets('vacio muestra el mensaje', (tester) async {
      when(() => repo.list()).thenAnswer((_) async => result([]));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Aún no tienes notificaciones'), findsOneWidget);
    });

    testWidgets('error muestra el aviso de fallo', (tester) async {
      when(() => repo.list()).thenAnswer((_) async => throw Exception('red'));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Error al cargar'), findsOneWidget);
    });

    testWidgets('marcar todas llama al repositorio y recarga', (tester) async {
      when(
        () => repo.list(),
      ).thenAnswer((_) async => result([json('1', 'like')]));
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Marcar todas'));
      await tester.pumpAndSettle();
      verify(() => repo.markAllRead()).called(1);
      verify(() => repo.list()).called(2);
    });

    testWidgets('tocar una no leida la marca y navega segun su tipo', (
      tester,
    ) async {
      final cases = <String, (Map<String, dynamic>?, String)>{
        'like': ({'post_id': 'p9'}, '/social/post/p9'),
        'follow': ({'user_id': 'u3'}, '/social/user/u3'),
        'level_up': (null, '/achievements'),
        'streak_warning': (null, '/lessons'),
      };
      for (final entry in cases.entries) {
        visited.clear();
        when(() => repo.list()).thenAnswer(
          (_) async =>
              result([json('n-${entry.key}', entry.key, data: entry.value.$1)]),
        );
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Titulo n-${entry.key}'));
        await tester.pumpAndSettle();
        expect(visited, contains(entry.value.$2), reason: entry.key);
        verify(() => repo.markRead('n-${entry.key}')).called(1);
      }
    });

    testWidgets('una ya leida no vuelve a marcarse y un tipo raro no navega', (
      tester,
    ) async {
      when(() => repo.list()).thenAnswer(
        (_) async => result([json('r1', 'desconocido', read: true)]),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Titulo r1'));
      await tester.pumpAndSettle();
      verifyNever(() => repo.markRead(any()));
      expect(visited, isEmpty);
    });

    testWidgets('cada tipo se dibuja sin errores', (tester) async {
      const types = [
        'like',
        'comment',
        'comment_reply',
        'mention',
        'follow',
        'achievement',
        'level_up',
        'streak_warning',
        'otro',
      ];
      when(() => repo.list()).thenAnswer(
        (_) async => result([for (final t in types) json('t-$t', t)]),
      );
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      for (final t in types) {
        expect(find.text('Titulo t-$t'), findsOneWidget);
      }
    });
  });
}
