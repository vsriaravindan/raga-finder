import 'dart:math' as math;

/// Western note names, sharp spelling (matches the key strip in the app).
const List<String> noteNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

String noteName(int pitchClass) => noteNames[((pitchClass % 12) + 12) % 12];

/// e.g. 61 -> "C#4" (MIDI 60 = C4).
String midiName(int midi) => '${noteName(midi % 12)}${midi ~/ 12 - 1}';

double midiToHz(num midi) => 440.0 * math.pow(2, (midi - 69) / 12.0);

/// Pitch-class name of a swarasthana position 0..11 (S, R1, R2/G1 ... N3).
String swaraClassName(int position) => position == 12 ? "S'" : _swaraNames[position % 12];

const List<String> _swaraNames = [
  'S',
  'R1',
  'R2/G1',
  'R3/G2',
  'G3',
  'M1',
  'M2',
  'P',
  'D1',
  'D2/N1',
  'D3/N2',
  'N3',
];

/// A fixed hue per pitch class so a note keeps its colour on every screen
/// (chord diagrams, keyboards, the full fretboard) and in both themes.
const List<int> pitchClassColors = [
  0xFFB5651D, // C  – copper
  0xFF9C4F7A, // C# – mulberry
  0xFFD99B2B, // D  – gold
  0xFF8A6D3B, // D# – bronze
  0xFFC9627A, // E  – rose
  0xFF4F8FBF, // F  – sky
  0xFF3E8E7E, // F# – pine
  0xFF5E9E57, // G  – leaf
  0xFF7B6AB8, // G# – iris
  0xFF8A63C9, // A  – violet
  0xFFC27C3A, // A# – ochre
  0xFFC54F4F, // B  – brick
];

int colorForPitchClass(int pc) => pitchClassColors[((pc % 12) + 12) % 12];

/// Swara positions for ascending or descending motion.
class ScalePositions {
  const ScalePositions._();

  /// 13 booleans (S..N3, S') for how a line is sung.
  ///
  /// In Carnatic notation the first S of a line is the lower Sa when ascending
  /// and the upper Sa when descending; the final S is the upper Sa when
  /// ascending and the lower Sa when descending.
  static List<bool> mask(
    List<String> swaras, {
    required bool ascending,
  }) {
    final mask = List<bool>.filled(13, false);
    for (var i = 0; i < swaras.length; i++) {
      final token = swaras[i];
      int pos;
      if (token == "S'") {
        pos = 12;
      } else if (token == 'S') {
        // ascending: the first/intermediate S is the lower Sa, a closing S is the upper Sa.
        // descending: the opening S is the upper Sa, every later S is the lower Sa.
        pos = ascending ? (i == swaras.length - 1 ? 12 : 0) : (i == 0 ? 12 : 0);
      } else {
        // Swara.semitone for the named swara
        pos = _semitone[token] ?? 0;
      }
      mask[pos] = true;
    }
    return mask;
  }

  static const Map<String, int> _semitone = {
    'R1': 1,
    'R2': 2,
    'R3': 3,
    'G1': 2,
    'G2': 3,
    'G3': 4,
    'M1': 5,
    'M2': 6,
    'P': 7,
    'D1': 8,
    'D2': 9,
    'D3': 10,
    'N1': 9,
    'N2': 10,
    'N3': 11,
  };
}
