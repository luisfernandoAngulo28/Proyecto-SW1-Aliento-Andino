import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/features/social/data/models/comment_model.dart';
import 'package:mobile/features/social/data/models/post_model.dart';
import 'package:mobile/features/social/data/repositories/social_repository.dart';
import 'package:mobile/features/social/presentation/widgets/comment_tile.dart';
import 'package:mobile/features/social/presentation/widgets/social_post_card.dart';

import '../../helpers/fake_api.dart';

class _MockSocialRepo extends Mock implements SocialRepository {}

PostModel post({
  Map<String, dynamic> extra = const {},
  bool liked = false,
  bool saved = false,
}) => PostModel.fromJson({
  ...postJson(),
  'is_liked_by_me': liked,
  'is_saved_by_me': saved,
  ...extra,
});

CommentModel comment({
  String id = 'c1',
  int replies = 0,
  int likes = 0,
  bool liked = false,
}) => CommentModel.fromJson({
  ...commentJson(id: id),
  'replies_count': replies,
  'likes_count': likes,
  'is_liked_by_me': liked,
});

Widget host(Widget child, {SocialRepository? repo}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: repo == null
          ? child
          : RepositoryProvider<SocialRepository>.value(
              value: repo,
              child: child,
            ),
    ),
  ),
);

void main() {
  group('SocialPostCard', () {
    late Map<String, int> taps;

    SocialPostCard card(
      PostModel p, {
      bool owner = false,
      bool withSave = false,
      bool withReport = false,
    }) => SocialPostCard(
      post: p,
      onTap: () => taps['tap'] = (taps['tap'] ?? 0) + 1,
      onLike: () => taps['like'] = (taps['like'] ?? 0) + 1,
      onComment: () => taps['comment'] = (taps['comment'] ?? 0) + 1,
      onUserTap: () => taps['user'] = (taps['user'] ?? 0) + 1,
      onEdit: owner ? () => taps['edit'] = (taps['edit'] ?? 0) + 1 : null,
      onDelete: owner ? () => taps['delete'] = (taps['delete'] ?? 0) + 1 : null,
      onReport: withReport
          ? () => taps['report'] = (taps['report'] ?? 0) + 1
          : null,
      onSave: withSave ? () => taps['save'] = (taps['save'] ?? 0) + 1 : null,
    );

    setUp(() => taps = {});

    testWidgets('muestra contenido, autor y contadores', (tester) async {
      await tester.pumpWidget(host(card(post())));
      await tester.pumpAndSettle();
      expect(find.textContaining('Practicando quena'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // comentarios
    });

    testWidgets('los toques llaman a sus callbacks', (tester) async {
      await tester.pumpWidget(host(card(post(), withSave: true)));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.chat_bubble_outline));
      await tester.tap(find.byIcon(Icons.bookmark_border));
      await tester.tap(find.textContaining('Practicando quena'));
      await tester.pump();
      expect(taps['comment'], 1);
      expect(taps['save'], 1);
      expect(taps['tap'], 1);
    });

    testWidgets('guardada muestra el marcador relleno', (tester) async {
      await tester.pumpWidget(host(card(post(saved: true), withSave: true)));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bookmark), findsOneWidget);
    });

    testWidgets('sin onSave no hay boton de guardar', (tester) async {
      await tester.pumpWidget(host(card(post())));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.bookmark_border), findsNothing);
    });

    testWidgets('el menu del dueno edita y elimina', (tester) async {
      await tester.pumpWidget(host(card(post(), owner: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(taps['edit'], 1);

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(taps['delete'], 1);
    });

    testWidgets('un tercero puede reportar', (tester) async {
      await tester.pumpWidget(host(card(post(), withReport: true)));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reportar'));
      await tester.pumpAndSettle();
      expect(taps['report'], 1);
    });

    testWidgets('con imagen no rompe si no se puede cargar', (tester) async {
      final p = post(
        extra: {
          'media_url': 'https://example.com/foto.jpg',
          'post_type': 'image',
        },
      );
      await tester.pumpWidget(host(card(p)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('fecha invalida no rompe el encabezado', (tester) async {
      await tester.pumpWidget(
        host(card(post(extra: {'created_at': 'no-es-fecha'}))),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('CommentTile', () {
    late _MockSocialRepo repo;

    setUp(() => repo = _MockSocialRepo());

    testWidgets('muestra el comentario y responde con el padre', (
      tester,
    ) async {
      String? parent;
      String? who;
      await tester.pumpWidget(
        host(
          CommentTile(
            comment: comment(),
            onReply: (id, name) {
              parent = id;
              who = name;
            },
          ),
          repo: repo,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bravo'), findsOneWidget);
      await tester.tap(find.text('Responder'));
      expect(parent, 'c1');
      expect(who, isNotEmpty);
    });

    testWidgets('opciones de editar y eliminar solo si hay callbacks', (
      tester,
    ) async {
      var edited = 0;
      var deleted = 0;
      await tester.pumpWidget(
        host(
          CommentTile(
            comment: comment(),
            onEdit: () => edited++,
            onDelete: () => deleted++,
          ),
          repo: repo,
        ),
      );
      await tester.tap(find.text('Editar'));
      await tester.tap(find.byIcon(Icons.close));
      expect(edited, 1);
      expect(deleted, 1);
    });

    testWidgets('like raiz delega en el bloc', (tester) async {
      var likes = 0;
      await tester.pumpWidget(
        host(
          CommentTile(comment: comment(likes: 2), onLike: () => likes++),
          repo: repo,
        ),
      );
      await tester.tap(find.byIcon(Icons.favorite_border));
      expect(likes, 1);
    });

    testWidgets('like de respuesta es optimista y se confirma', (tester) async {
      when(
        () => repo.toggleCommentLike('c1'),
      ).thenAnswer((_) async => <String, dynamic>{});
      await tester.pumpWidget(
        host(
          CommentTile(comment: comment(likes: 2), isReply: true),
          repo: repo,
        ),
      );
      await tester.tap(find.byIcon(Icons.favorite_border));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('like de respuesta se revierte si falla', (tester) async {
      when(() => repo.toggleCommentLike('c1')).thenThrow(Exception('red'));
      await tester.pumpWidget(
        host(
          CommentTile(comment: comment(likes: 2), isReply: true),
          repo: repo,
        ),
      );
      await tester.tap(find.byIcon(Icons.favorite_border));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_border), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('expande y oculta las respuestas', (tester) async {
      when(
        () => repo.getReplies('c1'),
      ).thenAnswer((_) async => [comment(id: 'r1')]);
      await tester.pumpWidget(
        host(CommentTile(comment: comment(replies: 2)), repo: repo),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2 respuestas'), findsOneWidget);

      await tester.tap(find.textContaining('2 respuestas'));
      await tester.pumpAndSettle();
      expect(find.text('Ocultar'), findsOneWidget);
      expect(find.text('Bravo'), findsNWidgets(2));

      await tester.tap(find.text('Ocultar'));
      await tester.pumpAndSettle();
      expect(find.text('Bravo'), findsOneWidget);

      await tester.tap(find.textContaining('2 respuestas'));
      await tester.pumpAndSettle();
      verify(() => repo.getReplies('c1')).called(1);
    });

    testWidgets('si fallan las respuestas no se expande', (tester) async {
      when(() => repo.getReplies('c1')).thenThrow(Exception('red'));
      await tester.pumpWidget(
        host(CommentTile(comment: comment(replies: 1)), repo: repo),
      );
      await tester.tap(find.textContaining('1 respuesta'));
      await tester.pumpAndSettle();
      expect(find.text('Ocultar'), findsNothing);
    });
  });
}
