/// The sixteen Carnatic swaras (shodasha nama) collapsed onto the twelve
/// swarasthanas plus the upper Sa (position 12).
enum Swara {
  s('S', 'S', 0),
  r1('R', 'R1', 1),
  r2('R', 'R2', 2),
  r3('R', 'R3', 3),
  g1('G', 'G1', 2),
  g2('G', 'G2', 3),
  g3('G', 'G3', 4),
  m1('M', 'M1', 5),
  m2('M', 'M2', 6),
  p('P', 'P', 7),
  d1('D', 'D1', 8),
  d2('D', 'D2', 9),
  d3('D', 'D3', 10),
  n1('N', 'N1', 9),
  n2('N', 'N2', 10),
  n3('N', 'N3', 11),
  sUpper('S', "S'", 12);

  const Swara(this.letter, this.token, this.semitone);

  /// The bare swara letter (S, R, G, M, P, D, N).
  final String letter;

  /// Canonical token used in the data file, e.g. `R2`, `S'`.
  final String token;

  /// Semitone offset from Sa on the 12-tone grid; 12 is the upper Sa.
  final int semitone;

  int get pitchClass => semitone % 12;

  static final Map<String, Swara> _byToken = {for (final s in values) s.token: s};

  static Swara parse(String token) {
    final s = _byToken[token];
    if (s == null) throw FormatException('Unknown swara token: $token');
    return s;
  }

  static bool isKnown(String token) => _byToken.containsKey(token);

  /// The 13-column chart labels: S R1 R2/G1 R3/G2 G3 M1 M2 P D1 D2/N1 D3/N2 N3 S'
  static const List<String> positionLabels = [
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
    "S'",
  ];

  /// The 12 pitch-class labels (without the octave column).
  static const List<String> pitchClassLabels = [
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

  /// Main swara letter for a position 0..12 (S' for 12).
  static String letterForPosition(int pos) {
    if (pos == 12) return 'S';
    final label = pitchClassLabels[pos];
    return label.substring(0, label.indexOf('/') > 0 ? label.indexOf('/') : label.length);
  }
}
