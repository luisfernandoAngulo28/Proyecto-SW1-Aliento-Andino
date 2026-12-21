import 'dart:math' as math;

/// Tolerancia por defecto (en cents) para dar por buena una nota tocada.
///
/// Los aerófonos andinos reales (quena, zampoña, tarka) rara vez están
/// afinados a A4 = 440 Hz exactos y el soplo hace oscilar la entonación. 60
/// cents deja pasar esas desviaciones sin confundir semitonos vecinos (100
/// cents de separación).
const double kDefaultNoteToleranceCents = 60.0;

/// Diferencia en cents entre [hz] y [referenceHz] (positivo = más agudo).
double centsBetween(double hz, double referenceHz) {
  return 1200 * (math.log(hz / referenceHz) / math.ln2);
}

/// Frecuencia en Hz de una nota tipo "C4", "F#5" o "Bb3" con A4 = [a4].
/// Devuelve `null` si el nombre no se puede interpretar (p. ej. "REST").
double? noteNameToFrequency(String note, {double a4 = 440.0}) {
  final m = RegExp(r'^([A-Ga-g])([#b]?)(\d+)').firstMatch(note.trim());
  if (m == null) return null;
  const letterToSemi = {
    'C': 0,
    'D': 2,
    'E': 4,
    'F': 5,
    'G': 7,
    'A': 9,
    'B': 11,
  };
  var semi = letterToSemi[m.group(1)!.toUpperCase()]!;
  if (m.group(2) == '#') semi++;
  if (m.group(2) == 'b') semi--;
  final midi = (int.parse(m.group(3)!) + 1) * 12 + semi;
  return a4 * math.pow(2, (midi - 69) / 12);
}

/// Indica si [detectedHz] corresponde a la nota [expected].
///
/// Compara por cents contra la frecuencia esperada, no por nombre redondeado,
/// así que una zampoña desafinada 40 cents sigue contando y una nota a
/// semitono de distancia no. Con [tolerateOctave] se acepta la misma nota en
/// cualquier octava (modo principiante).
bool matchesExpectedFrequency({
  required double detectedHz,
  required String expected,
  required bool tolerateOctave,
  double a4 = 440.0,
  double toleranceCents = kDefaultNoteToleranceCents,
}) {
  if (detectedHz <= 0) return false;
  final expectedHz = noteNameToFrequency(expected, a4: a4);
  if (expectedHz == null) return false;
  var cents = centsBetween(detectedHz, expectedHz);
  if (tolerateOctave) {
    // Distancia a la octava más cercana: reduce a (-600, 600].
    cents = cents - 1200 * (cents / 1200).round();
  }
  return cents.abs() <= toleranceCents;
}
