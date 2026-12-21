import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/tutor/local_slm_engine.dart';
import 'package:mobile/features/support/data/local_support_service.dart';
import 'package:mobile/features/support/presentation/screens/support_agent_screen.dart';
import 'package:mobile/features/tutor/offline/offline_faq_assistant.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalSupportService (IA Local On-Device)', () {
    late LocalSupportService service;

    setUp(() {
      service = LocalSupportService(
        faqAssistant: OfflineFaqAssistant(),
        ruleFallback: const RuleBasedTutorFallback(),
      );
    });

    test(
      'solicitud de soporte humano devuelve correo de contacto y acción',
      () async {
        final reply = await service.handleQuery(
          'necesito hablar con una persona de soporte',
        );
        expect(reply.isLocal, isTrue);
        expect(reply.reply, contains('soporte@alientoandino.org'));
        expect(reply.action, isNotNull);
        expect(reply.action!.tool, equals('contact_support'));
      },
    );

    test(
      'consulta sobre calibración respiratoria devuelve respuesta local y acción de navegación',
      () async {
        final reply = await service.handleQuery('como calibro mi respiracion');
        expect(reply.isLocal, isTrue);
        expect(reply.reply.toLowerCase(), contains('calibr'));
        expect(reply.action, isNotNull);
        expect(reply.action!.tool, equals('navigate_to'));
        expect(reply.action!.args['route'], equals('/calibration'));
      },
    );

    test(
      'consulta sobre técnica de Quena activa motor pedagógico andino on-device',
      () async {
        final reply = await service.handleQuery(
          'tengo problemas con la quena y la afinacion',
        );
        expect(reply.isLocal, isTrue);
        expect(reply.reply.toLowerCase(), contains('quena'));
      },
    );

    test(
      'consulta sobre Zampoña activa motor pedagógico andino on-device',
      () async {
        final reply = await service.handleQuery('como soplo en la zampoña');
        expect(reply.isLocal, isTrue);
        expect(reply.reply.toLowerCase(), contains('zampoña'));
      },
    );

    test(
      'consulta desconocida devuelve fallback local con contacto de soporte',
      () async {
        final reply = await service.handleQuery(
          'cual es la capital de francia y el dolar hoy',
        );
        expect(reply.isLocal, isTrue);
        expect(reply.reply, contains('soporte@alientoandino.org'));
        expect(reply.action?.tool, equals('contact_support'));
      },
    );

    test('consulta vacía solicita texto de forma limpia', () async {
      final reply = await service.handleQuery('   ');
      expect(reply.isLocal, isTrue);
      expect(reply.reply, contains('escribe tu consulta'));
    });
  });

  group('SupportAgentScreen (Accesibilidad y UI)', () {
    testWidgets(
      'renderiza pantalla accesible con mensaje de bienvenida y chips rápidos',
      (tester) async {
        final service = LocalSupportService();

        await tester.pumpWidget(
          MaterialApp(home: SupportAgentScreen(service: service)),
        );
        await tester.pump();

        // Verificamos título de appbar
        expect(find.text('Agente de Soporte'), findsOneWidget);

        // Verificamos badge de IA Local
        expect(find.text('Local'), findsOneWidget);
        expect(find.textContaining('Inferencia 100% Local'), findsOneWidget);

        // Verificamos mensaje inicial del agente
        expect(
          find.textContaining('agente de soporte y ayuda accesible'),
          findsOneWidget,
        );

        // Verificamos chips de preguntas rápidas accesibles
        expect(find.text('¿Cómo calibro mi respiración?'), findsOneWidget);
        expect(find.text('Hablar con soporte humano'), findsOneWidget);

        // Verificamos botón de envío con tamaño Ley de Fitts >= 52px
        final sendButtonFinder = find.byType(FilledButton);
        expect(sendButtonFinder, findsOneWidget);
        final sendSize = tester.getSize(sendButtonFinder);
        expect(sendSize.width, greaterThanOrEqualTo(52.0));
        expect(sendSize.height, greaterThanOrEqualTo(52.0));
      },
    );

    testWidgets(
      'tocar un chip rápido envía la consulta y actualiza el chat accesible',
      (tester) async {
        final service = LocalSupportService();

        await tester.pumpWidget(
          MaterialApp(home: SupportAgentScreen(service: service)),
        );
        await tester.pump();

        final chipFinder = find.text('Hablar con soporte humano');
        expect(chipFinder, findsOneWidget);

        await tester.tap(chipFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));

        // Debe aparecer el mensaje del usuario y la respuesta del agente
        expect(find.text('Hablar con soporte humano'), findsWidgets);
        expect(
          find.textContaining('soporte@alientoandino.org'),
          findsOneWidget,
        );
      },
    );

    testWidgets('alternar modo IA Local conmuta a Nube y viceversa', (
      tester,
    ) async {
      final service = LocalSupportService();

      await tester.pumpWidget(
        MaterialApp(home: SupportAgentScreen(service: service)),
      );
      await tester.pump();

      final modeButton = find.text('Local');
      expect(modeButton, findsOneWidget);

      await tester.tap(modeButton);
      await tester.pump();

      expect(find.text('Nube'), findsOneWidget);
      expect(find.textContaining('Modo Nube (Gemini)'), findsOneWidget);

      await tester.tap(find.text('Nube'));
      await tester.pump();

      expect(find.text('Local'), findsOneWidget);
      expect(find.textContaining('Inferencia 100% Local'), findsOneWidget);
    });

    testWidgets(
      'botón de limpiar chat abre diálogo accesible de confirmación',
      (tester) async {
        final service = LocalSupportService();

        await tester.pumpWidget(
          MaterialApp(home: SupportAgentScreen(service: service)),
        );
        await tester.pump();

        final clearButton = find.byIcon(Icons.delete_outline_rounded);
        expect(clearButton, findsOneWidget);

        await tester.tap(clearButton);
        await tester.pumpAndSettle();

        expect(find.text('¿Limpiar conversación?'), findsOneWidget);
        expect(find.text('Cancelar'), findsOneWidget);
        expect(find.text('Limpiar'), findsOneWidget);

        await tester.tap(find.text('Limpiar'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Conversación reiniciada'), findsOneWidget);
      },
    );
  });
}
