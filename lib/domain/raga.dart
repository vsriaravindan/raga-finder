import 'swara.dart';
import 'music.dart';

/// A Carnatic raga: its name, ascending/descending lines and the notes they use.
class Raga {
  Raga({
    required this.id,
    required this.name,
    required this.aliases,
    required this.arohana,
    required this.avarohana,
    required this.melakarta,
    required this.isMelakarta,
  }) {
    arohanaMask = ScalePositions.mask(arohana.map((s) => s.token).toList(), ascending: true);
    avarohanaMask = ScalePositions.mask(avarohana.map((s) => s.token).toList(), ascending: false);
    final pcs = <int>{};
    for (final s in [...arohana, ...avarohana]) {
      pcs.add(s.pitchClass);
    }
    swaras = (pcs.toList()..sort());
    scaleMask = List<bool>.generate(12, (i) => pcs.contains(i));
  }

  final String id;
  final String name;
  final List<String> aliases;
  final List<Swara> arohana;
  final List<Swara> avarohana;
  final int? melakarta;
  final bool isMelakarta;

  /// Sorted pitch classes (semitones from Sa) used by the raga.
  late final List<int> swaras;

  /// 13-column usage masks for the AI screen.
  late final List<bool> arohanaMask;
  late final List<bool> avarohanaMask;
  late final List<bool> scaleMask;

  /// Distinct swarasthanas in the raga's scale, as offsets from Sa, in order.
  List<int> get swaraOffsets => [for (var i = 0; i < 12; i++) if (scaleMask[i]) i];

  /// The raga's scale as absolute pitch classes when Sa is [keyPc].
  Set<int> scalePitchClasses(int keyPc) => {for (final off in swaraOffsets) (keyPc + off) % 12};

  String get arohanaText => arohana.map((s) => s.token).join(' ');
  String get avarohanaText => avarohana.map((s) => s.token).join(' ');

  /// "Melakarta 28" or "Janya raga".
  String get typeLabel => isMelakarta && melakarta != null ? 'Melakarta $melakarta' : 'Janya raga';

  /// Sorted notes of the scale in a key: (semitone offset, note name).
  List<({int offset, String note})> scaleNotes(int keyPitchClass) {
    return [for (final off in swaraOffsets) (offset: off, note: noteName(keyPitchClass + off))];
  }

  factory Raga.fromJson(Map<String, dynamic> json) {
    List<Swara> parseLine(dynamic raw) =>
        (raw as List<dynamic>).map((t) => Swara.parse(t as String)).toList(growable: false);
    return Raga(
      id: json['id'] as String,
      name: json['name'] as String,
      aliases: ((json['aliases'] as List<dynamic>?) ?? const []).map((e) => e as String).toList(growable: false),
      arohana: parseLine(json['arohana']),
      avarohana: parseLine(json['avarohana']),
      melakarta: json['melakarta'] as int?,
      isMelakarta: json['isMelakarta'] as bool? ?? false,
    );
  }
}
