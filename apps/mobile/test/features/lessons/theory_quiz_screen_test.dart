import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:mobile/features/lessons/presentation/screens/theory_quiz_screen.dart';

/// Las cuatro opciones de la pregunta actual.
Finder optionTiles() => find.byWidgetPredicate(
  (w) => w is GestureDetector && w.onTap != null && w.child is Container,
);

Widget app() {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => context.push('/quiz'),
              child: const Text('Abrir quiz'),
            ),
          ),
        ),
      ),
      GoRoute(path: '/quiz', builder: (_, _) => const TheoryQuizScreen()),
    ],
  );
  return MaterialApp.router(routerConfig: router);
}

/// Responde la pregunta actual con la primera opcion y avanza.
Future<void> answerAndAdvance(WidgetTester tester) async {
  await tester.tap(optionTiles().first);
  await tester.pumpAndSettle();
  final next = find.text('Siguiente');
  final finish = find.text('Ver resultado');
  await tester.tap(next.evaluate().isNotEmpty ? next : finish);
  await tester.pumpAndSettle();
}

Future<void> playRound(WidgetTester tester) async {
  var guard = 0;
  while (find.text('Jugar de nuevo').evaluate().isEmpty && guard < 30) {
    await answerAndAdvance(tester);
    guard++;
  }
}

/// Tamano de un telefono (el viewport por defecto de los tests es apaisado y
/// deja la pregunta sin espacio vertical).
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('muestra una pregunta con sus cuatro opciones', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir quiz'));
    await tester.pumpAndSettle();
    expect(find.text('Quiz de teoría'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(optionTiles(), findsNWidgets(4));
  });

  testWidgets('responder muestra la explicacion y el boton siguiente', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir quiz'));
    await tester.pumpAndSettle();
    expect(find.text('Siguiente'), findsNothing);

    await tester.tap(optionTiles().first);
    await tester.pumpAndSettle();
    expect(find.text('Siguiente'), findsOneWidget);
  });

  testWidgets('una segunda respuesta en la misma pregunta se ignora', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir quiz'));
    await tester.pumpAndSettle();
    await tester.tap(optionTiles().at(0));
    await tester.pumpAndSettle();
    await tester.tap(optionTiles().at(1));
    await tester.pumpAndSettle();
    expect(find.text('Siguiente'), findsOneWidget);
  });

  testWidgets('una ronda completa termina en el resultado y se reinicia', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir quiz'));
    await tester.pumpAndSettle();

    await playRound(tester);
    expect(find.text('Jugar de nuevo'), findsOneWidget);
    expect(find.text('Salir'), findsOneWidget);

    await tester.tap(find.text('Jugar de nuevo'));
    await tester.pumpAndSettle();
    expect(find.text('Jugar de nuevo'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('salir vuelve a la pantalla anterior', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app());
    await tester.tap(find.text('Abrir quiz'));
    await tester.pumpAndSettle();
    await playRound(tester);
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('Abrir quiz'), findsOneWidget);
  });
}
