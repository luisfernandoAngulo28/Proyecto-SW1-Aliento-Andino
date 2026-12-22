import 'package:flutter/material.dart';

import '../../../../../core/audio/fingering_models.dart';
import '../../../../../core/theme/app_theme.dart';

/// Tarka diagram: a wooden body with 6 rectangular front holes.
/// Covered holes are filled cyan, open holes are transparent with a muted
/// border.
class TarkaFingeringWidget extends StatelessWidget {
  /// Note to display (e.g. `C5`). Ignored when [fingering] is given.
  final String? note;
  final TarkaFingering? fingering;

  const TarkaFingeringWidget({super.key, this.note, this.fingering});

  static const double holeSize = 48;

  @override
  Widget build(BuildContext context) {
    final resolved =
        fingering ??
        (note == null
            ? null
            : (TarkaFingering.forNote(note!) ??
                  TarkaFingering.forNoteOrNearest(note!)));
    if (resolved == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text(
          'Nota no disponible en la escala de tarka',
          key: Key('tarka-out-of-range'),
          textAlign: TextAlign.center,
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          key: const Key('tarka-position-badge'),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: AppTheme.cyan.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.cyan.withValues(alpha: 0.5)),
          ),
          child: Text(
            'Tarka · N° ${resolved.numericLabel}',
            style: const TextStyle(
              color: AppTheme.cyan,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF8B5E3C), // wood tone
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < TarkaFingering.holeCount; i++) ...[
                _Hole(
                  key: Key('tarka-hole-${i + 1}'),
                  holeNumber: i + 1,
                  covered: resolved.holesCovered[i],
                ),
                if (i < TarkaFingering.holeCount - 1) const SizedBox(height: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 10, color: AppTheme.cyan),
            SizedBox(width: 4),
            Text(
              'Tapar',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
            SizedBox(width: 12),
            Icon(Icons.circle_outlined, size: 10, color: AppTheme.muted),
            SizedBox(width: 4),
            Text(
              'Destapar',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
      ],
    );
  }
}

class _Hole extends StatelessWidget {
  final int holeNumber;
  final bool covered;

  const _Hole({super.key, required this.holeNumber, required this.covered});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: covered ? 'Hole covered' : 'Hole open',
      child: Container(
        width: TarkaFingeringWidget.holeSize,
        height: TarkaFingeringWidget.holeSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: covered ? AppTheme.cyan : Colors.transparent,
          border: Border.all(
            color: covered ? AppTheme.cyan : AppTheme.muted,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: ExcludeSemantics(
          child: Text(
            '$holeNumber',
            style: TextStyle(
              color: covered ? Colors.black87 : Colors.white70,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }
}
