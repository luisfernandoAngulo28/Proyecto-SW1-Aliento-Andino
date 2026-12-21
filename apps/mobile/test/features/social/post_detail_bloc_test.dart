import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:mobile/features/social/data/models/comment_model.dart';
import 'package:mobile/features/social/data/models/post_model.dart';
import 'package:mobile/features/social/data/repositories/social_repository.dart';
import 'package:mobile/features/social/presentation/bloc/post_detail/post_detail_bloc.dart';
import 'package:mobile/features/social/presentation/bloc/post_detail/post_detail_event.dart';
import 'package:mobile/features/social/presentation/bloc/post_detail/post_detail_state.dart';

import '../../helpers/fake_api.dart';

class MockSocialRepository extends Mock implements SocialRepository {}

void main() {
  late MockSocialRepository repo;
  late PostDetailBloc bloc;

  PostModel post() => PostModel.fromJson(postJson());
  CommentModel comment(String id) => CommentModel.fromJson(commentJson(id: id));

  Map<String, dynamic> page(
    List<CommentModel> items, {
    int page = 1,
    int pages = 1,
  }) => {'items': items, 'total': items.length, 'page': page, 'pages': pages};

  PostDetailLoaded loaded() => bloc.state as PostDetailLoaded;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  Future<void> load({int pages = 1}) async {
    when(() => repo.getPostDetail('p1')).thenAnswer((_) async => post());
    when(
      () => repo.getComments('p1'),
    ).thenAnswer((_) async => page([comment('c1')], pages: pages));
    bloc.add(const PostDetailLoad('p1'));
    await settle();
  }

  setUp(() {
    repo = MockSocialRepository();
    bloc = PostDetailBloc(socialRepository: repo);
  });

  tearDown(() => bloc.close());

  test('cargar entrega post, comentarios y si hay mas paginas', () async {
    await load(pages: 2);
    expect(loaded().comments.length, 1);
    expect(loaded().hasMoreComments, isTrue);
  });

  test('error al cargar muestra la causa real', () async {
    when(() => repo.getPostDetail('p1')).thenThrow(Exception('404'));
    bloc.add(const PostDetailLoad('p1'));
    await settle();
    expect((bloc.state as PostDetailError).message, contains('404'));
  });

  group('me gusta y guardar', () {
    test('like optimista se confirma', () async {
      await load();
      when(() => repo.toggleLike('p1')).thenAnswer((_) async => {});
      bloc.add(const PostDetailToggleLike());
      await settle();
      expect(loaded().post.isLikedByMe, isTrue);
      expect(loaded().post.likesCount, 3);
    });

    test('like se revierte si falla la red', () async {
      await load();
      when(() => repo.toggleLike('p1')).thenThrow(Exception('red'));
      bloc.add(const PostDetailToggleLike());
      await settle();
      expect(loaded().post.isLikedByMe, isFalse);
      expect(loaded().post.likesCount, 2);
    });

    test('guardar optimista y rollback', () async {
      await load();
      when(() => repo.toggleSave('p1')).thenAnswer((_) async => true);
      bloc.add(const PostDetailToggleSave());
      await settle();
      expect(loaded().post.isSavedByMe, isTrue);

      when(() => repo.toggleSave('p1')).thenThrow(Exception('red'));
      bloc.add(const PostDetailToggleSave());
      await settle();
      expect(loaded().post.isSavedByMe, isTrue);
    });

    test('eventos antes de cargar se ignoran', () async {
      bloc
        ..add(const PostDetailToggleLike())
        ..add(const PostDetailToggleSave())
        ..add(const PostDetailEditPost('x'))
        ..add(const PostDetailDeleteComment('c1'))
        ..add(const PostDetailToggleCommentLike('c1'))
        ..add(const PostDetailEditComment('c1', 'x'))
        ..add(const PostDetailAddComment('x'))
        ..add(const PostDetailLoadMoreComments());
      await settle();
      expect(bloc.state, isA<PostDetailInitial>());
    });
  });

  group('comentarios', () {
    test('comentario raiz se agrega al inicio y suma el contador', () async {
      await load();
      when(
        () => repo.createComment('p1', 'Hola', parentCommentId: null),
      ).thenAnswer((_) async => comment('c2'));
      bloc.add(const PostDetailAddComment('Hola'));
      await settle();
      expect(loaded().comments.first.id, 'c2');
      expect(loaded().post.commentsCount, 2);
      expect(loaded().isSubmittingComment, isFalse);
    });

    test('respuesta incrementa replies del padre sin listarla', () async {
      await load();
      when(
        () => repo.createComment('p1', 'Re', parentCommentId: 'c1'),
      ).thenAnswer((_) async => comment('c9'));
      bloc.add(const PostDetailAddComment('Re', parentCommentId: 'c1'));
      await settle();
      expect(loaded().comments.length, 1);
      expect(loaded().comments.first.repliesCount, 1);
    });

    test('si falla crear, deja de mostrar el envio', () async {
      await load();
      when(
        () => repo.createComment('p1', 'Hola', parentCommentId: null),
      ).thenThrow(Exception('red'));
      bloc.add(const PostDetailAddComment('Hola'));
      await settle();
      expect(loaded().isSubmittingComment, isFalse);
      expect(loaded().comments.length, 1);
    });

    test('cargar mas agrega la pagina siguiente', () async {
      await load(pages: 2);
      when(
        () => repo.getComments('p1', page: 2),
      ).thenAnswer((_) async => page([comment('c3')], page: 2, pages: 2));
      bloc.add(const PostDetailLoadMoreComments());
      await settle();
      expect(loaded().comments.map((c) => c.id), ['c1', 'c3']);
      expect(loaded().hasMoreComments, isFalse);
    });

    test('cargar mas con error no rompe el estado', () async {
      await load(pages: 2);
      when(() => repo.getComments('p1', page: 2)).thenThrow(Exception('red'));
      bloc.add(const PostDetailLoadMoreComments());
      await settle();
      expect(loaded().comments.length, 1);
    });

    test('borrar quita el comentario y baja los contadores', () async {
      await load();
      when(() => repo.deleteComment('p1', 'c1')).thenAnswer((_) async {});
      bloc.add(const PostDetailDeleteComment('c1'));
      await settle();
      expect(loaded().comments, isEmpty);
      expect(loaded().commentsTotal, 0);
    });

    test('borrar con error conserva el comentario', () async {
      await load();
      when(() => repo.deleteComment('p1', 'c1')).thenThrow(Exception('red'));
      bloc.add(const PostDetailDeleteComment('c1'));
      await settle();
      expect(loaded().comments.length, 1);
    });

    test('like de comentario optimista y rollback', () async {
      await load();
      when(() => repo.toggleCommentLike('c1')).thenAnswer((_) async => {});
      bloc.add(const PostDetailToggleCommentLike('c1'));
      await settle();
      expect(loaded().comments.first.isLikedByMe, isTrue);

      when(() => repo.toggleCommentLike('c1')).thenThrow(Exception('red'));
      bloc.add(const PostDetailToggleCommentLike('c1'));
      await settle();
      expect(loaded().comments.first.isLikedByMe, isTrue);
    });

    test('editar comentario y rollback si falla', () async {
      await load();
      when(
        () => repo.updateComment('c1', 'Nuevo'),
      ).thenAnswer((_) async => comment('c1'));
      bloc.add(const PostDetailEditComment('c1', 'Nuevo'));
      await settle();
      expect(loaded().comments.first.content, 'Nuevo');

      when(() => repo.updateComment('c1', 'Otro')).thenThrow(Exception('red'));
      bloc.add(const PostDetailEditComment('c1', 'Otro'));
      await settle();
      expect(loaded().comments.first.content, 'Nuevo');
    });
  });

  group('editar publicacion', () {
    test('edita y confirma', () async {
      await load();
      when(
        () => repo.updatePost('p1', 'Editado'),
      ).thenAnswer((_) async => post());
      bloc.add(const PostDetailEditPost('Editado'));
      await settle();
      expect(loaded().post.content, 'Editado');
    });

    test('revierte si falla', () async {
      await load();
      when(() => repo.updatePost('p1', 'X')).thenThrow(Exception('red'));
      bloc.add(const PostDetailEditPost('X'));
      await settle();
      expect(loaded().post.content, 'Practicando quena');
    });
  });
}
