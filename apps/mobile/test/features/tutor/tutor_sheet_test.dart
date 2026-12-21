import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/connectivity/connectivity_service.dart';
import 'package:mobile/features/tutor/data/tutor_repository.dart';
import 'package:mobile/features/tutor/presentation/tutor_action_executor.dart';
import 'package:mobile/features/tutor/presentation/tutor_sheet.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_api.dart';

class _MockConnectivity extends Mock implements ConnectivityService {}

class _MockExecutor extends Mock implements TutorActionExecutor {}

void main() {
  late FakeAdapter adapter;
  late _MockConnectivity connectivity;
  late TutorRepository repo;
  late _MockExecutor executor;

  setUp(() {
    adapter = FakeAdapter();
    connectivity = _MockConnectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    repo = TutorRepository(
      apiClient: fakeApiClient(adapter),
      connectivity: connectivity,
    );
    executor = _MockExecutor();
    when(() => executor.run(any())).thenAnswer((_) async {});
  });

  Widget buildSheet() {
    return MaterialApp(
      home: Scaffold(
        body: TutorSheet(
          repository: repo,
          executor: executor,
          currentRoute: '/lessons',
        ),
      ),
    );
  }

  group('TutorActionExecutor descriptions', () {
    test('describes navigate_to correctly', () {
      const action = TutorAction(
        tool: 'navigate_to',
        args: {'route': '/lessons'},
      );
      final desc = TutorActionExecutor.describeAction(action);
      expect(desc.title, 'Ir a Lecciones');
      expect(desc.icon, Icons.music_note_rounded);
    });

    test('describes highlight_element correctly', () {
      const action = TutorAction(
        tool: 'highlight_element',
        args: {'target': 'first_lesson_card', 'hint': 'Toca para practicar'},
      );
      final desc = TutorActionExecutor.describeAction(action);
      expect(desc.title, 'Abrir Lección');
      expect(desc.subtitle, 'Toca para practicar');
    });

    test('describes combined navigate + highlight actions', () {
      const actions = [
        TutorAction(tool: 'navigate_to', args: {'route': '/lessons'}),
        TutorAction(
          tool: 'highlight_element',
          args: {
            'target': 'first_lesson_card',
            'hint': 'Toca la primera lección',
          },
        ),
      ];
      final desc = TutorActionExecutor.describeActions(actions);
      expect(desc.title, contains('Ir a Lecciones y señalar'));
      expect(desc.subtitle, 'Toca la primera lección');
    });
  });

  group('TutorSheet UI and interactions', () {
    testWidgets(
      'renders welcome text and suggestion chips on empty conversation',
      (tester) async {
        await tester.pumpWidget(buildSheet());

        expect(find.textContaining('Soy Vivi'), findsOneWidget);
        expect(find.text('¿Cómo practico una lección?'), findsOneWidget);
        expect(find.text('¿Dónde veo mi progreso?'), findsOneWidget);
      },
    );

    testWidgets('renders action card and executes action on click', (
      tester,
    ) async {
      repo.conversation.add(
        const TutorMessage(
          role: 'model',
          text: 'Te enseño a practicar lecciones.',
          actions: [
            TutorAction(tool: 'navigate_to', args: {'route': '/lessons'}),
            TutorAction(
              tool: 'highlight_element',
              args: {
                'target': 'first_lesson_card',
                'hint': 'Toca aquí para iniciar tu práctica.',
              },
            ),
          ],
        ),
      );

      await tester.pumpWidget(buildSheet());
      await tester.pumpAndSettle();

      expect(find.text('Te enseño a practicar lecciones.'), findsOneWidget);
      expect(find.text('Vivi · Tutor Agéntico'), findsOneWidget);
      expect(find.text('CLICK PARA IR'), findsOneWidget);
      expect(find.textContaining('Ir a Lecciones y señalar'), findsOneWidget);

      // Tocar la tarjeta de acción
      await tester.tap(find.text('CLICK PARA IR'));
      await tester.pumpAndSettle();

      // Debe haber ejecutado las acciones en el ejecutor
      verify(() => executor.run(any())).called(1);
    });

    testWidgets(
      'infers action card when message has no actions but mentions practicing',
      (tester) async {
        repo.conversation.add(
          const TutorMessage(
            role: 'model',
            text: 'Abrí una lección desde Lecciones y tocá Practicar.',
          ),
        );

        await tester.pumpWidget(buildSheet());
        await tester.pumpAndSettle();

        expect(find.text('CLICK PARA IR'), findsOneWidget);
        expect(find.textContaining('Ir a Lecciones'), findsOneWidget);
      },
    );
  });
}
