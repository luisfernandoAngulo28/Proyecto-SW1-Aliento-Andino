import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/features/lessons/data/models/note_sequence_model.dart';
import 'package:mobile/features/lessons/presentation/widgets/note_sequence_viewer.dart';
import 'package:mobile/features/lessons/presentation/widgets/staff_view.dart';

NoteSequenceModel n(
  int pos,
  String note, {
  double duration = 1,
  bool rest = false,
  String? hand,
  int? group,
}) => NoteSequenceModel(
  id: 'n$pos',
  position: pos,
  note: note,
  duration: duration,
  isRest: rest,
  hand: hand,
  chordGroup: group,
  isChord: group != null,
);

/// Melodia variada: alteraciones, silencios, acordes, registros extremos y
/// duraciones de negra, blanca y redonda.
List<NoteSequenceModel> variedNotes() => [
  n(1, 'C4'),
  n(2, 'C#4', duration: 0.5),
  n(3, 'Db5', duration: 2),
  n(4, 'R', rest: true),
  n(5, 'E4', hand: 'right', group: 1),
  n(6, 'G4', hand: 'right', group: 1),
  n(7, 'C6', duration: 4),
  n(8, 'C2', hand: 'left'),
  n(9, 'B1', hand: 'left', duration: 2),
  n(10, 'A3', hand: 'left'),
  n(11, 'F#3'),
];

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('StaffView', () {
    testWidgets('modo estatico dibuja la partitura completa', (tester) async {
      await tester.pumpWidget(host(StaffView(notes: variedNotes())));
      await tester.pumpAndSettle();
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin notas no dibuja nada en modo estatico', (tester) async {
      await tester.pumpWidget(host(const StaffView(notes: [])));
      await tester.pumpAndSettle();
      expect(find.byType(SingleChildScrollView), findsNothing);
    });

    testWidgets('modo en vivo resalta y desplaza segun la posicion', (
      tester,
    ) async {
      Widget live(int pos) => host(
        StaffView(notes: variedNotes(), currentPosition: pos, height: 220),
      );
      await tester.pumpWidget(live(0));
      await tester.pumpAndSettle();
      for (final pos in [1, 3, 4, 6, 10]) {
        await tester.pumpWidget(live(pos));
        await tester.pumpAndSettle();
      }
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('modo en vivo sin notas no falla', (tester) async {
      await tester.pumpWidget(
        host(const StaffView(notes: [], currentPosition: 0)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('alturas pequenas y grandes ajustan la geometria', (
      tester,
    ) async {
      for (final h in [60.0, 400.0]) {
        await tester.pumpWidget(
          host(StaffView(notes: variedNotes(), height: h)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('tema oscuro tambien se dibuja', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: StaffView(notes: variedNotes())),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('NoteSequenceViewer', () {
    testWidgets('muestra una tarjeta por nota y los silencios', (tester) async {
      await tester.pumpWidget(host(NoteSequenceViewer(notes: variedNotes())));
      await tester.pumpAndSettle();
      expect(find.text('C4'), findsOneWidget);
      expect(find.byType(ListView), findsOneWidget);
    });

    testWidgets('se desplaza al cambiar la nota actual', (tester) async {
      Widget viewer(int? pos, {Set<int> done = const {}}) => host(
        NoteSequenceViewer(
          notes: variedNotes(),
          currentPosition: pos,
          completedPositions: done,
        ),
      );
      await tester.pumpWidget(viewer(0));
      await tester.pumpAndSettle();
      for (final pos in [4, 5, 9, 10, -1, 99]) {
        await tester.pumpWidget(viewer(pos, done: {0, 1, 2}));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(viewer(null));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('lista vacia no falla', (tester) async {
      await tester.pumpWidget(
        host(const NoteSequenceViewer(notes: [], currentPosition: 0)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
