import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/tutor/data/tutor_repository.dart';
import 'package:mobile/features/tutor/presentation/tutor_action_executor.dart';

TutorAction action(String tool, [Map<String, dynamic> args = const {}]) =>
    TutorAction(tool: tool, args: args);

void main() {
  group('defaultHintForTarget', () {
    test('cada elemento guiado tiene su pista', () {
      const targets = [
        'first_lesson_card',
        'lessons_search',
        'lessons_categories',
        'rankings_tabs',
        'progress_stats',
        'create_post_button',
        'save_post_button',
        'profile_saved',
        'profile_settings',
      ];
      final hints = targets
          .map(TutorActionExecutor.defaultHintForTarget)
          .toList();
      expect(hints.toSet().length, targets.length);
      expect(hints.every((h) => h.isNotEmpty), isTrue);
    });

    test('un elemento desconocido usa la pista generica', () {
      expect(
        TutorActionExecutor.defaultHintForTarget('nada'),
        'Elemento guiado por Vivi.',
      );
    });
  });

  group('describeAction', () {
    String title(TutorAction a) => TutorActionExecutor.describeAction(a).title;

    test('navegar describe cada seccion de la app', () {
      final routes = {
        '/lessons': 'Ir a Lecciones',
        '/progress': 'Ver Mi Progreso',
        '/rankings': 'Ver Rankings',
        '/social/create-post': 'Crear Publicación',
        '/social': 'Ir a la Red Social',
        '/profile': 'Ir a Mi Perfil',
        '/settings': 'Ir a Configuración',
        '/achievements': 'Ver Logros',
      };
      routes.forEach((route, expected) {
        expect(title(action('navigate_to', {'route': route})), expected);
      });
    });

    test('ruta desconocida o vacia usa el texto generico', () {
      final d = TutorActionExecutor.describeAction(
        action('navigate_to', {'route': '/otra'}),
      );
      expect(d.title, 'Navegar en la App');
      expect(d.subtitle, '/otra');
      expect(
        TutorActionExecutor.describeAction(action('navigate_to')).subtitle,
        'Ir a la pantalla',
      );
    });

    test('iniciar leccion', () {
      expect(title(action('start_lesson')), 'Iniciar Práctica');
    });

    test('resaltar elementos conocidos y desconocidos', () {
      final targets = {
        'first_lesson_card': 'Abrir Lección',
        'lessons_search': 'Buscar Lección',
        'rankings_tabs': 'Ver Pestañas de Ranking',
        'create_post_button': 'Publicar Avance',
        'progress_stats': 'Ver Estadísticas',
        'otro': 'Señalar en pantalla',
      };
      targets.forEach((target, expected) {
        expect(
          title(action('highlight_element', {'target': target})),
          expected,
        );
      });
    });

    test('la pista explicita gana a la de por defecto', () {
      final d = TutorActionExecutor.describeAction(
        action('highlight_element', {
          'target': 'lessons_search',
          'hint': 'Mi pista',
        }),
      );
      expect(d.subtitle, 'Mi pista');
    });

    test('herramienta desconocida es una accion interactiva', () {
      final d = TutorActionExecutor.describeAction(action('magia'));
      expect(d.title, 'Acción interactiva');
      expect(d.icon, Icons.auto_awesome);
    });
  });

  test('ejecutar acciones sin navegador activo no falla', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await TutorActionExecutor().run([
      action('navigate_to', {'route': '/lessons'}),
    ]);
  });
}
