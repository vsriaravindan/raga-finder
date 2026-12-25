import 'music.dart';

/// An instrument tuning: the open-string pitches, lowest string first.
class InstrumentTuning {
  const InstrumentTuning({required this.id, required this.name, required this.openMidi});

  final String id;
  final String name;
  final List<int> openMidi;

  int get stringCount => openMidi.length;

  /// "E A D G B E"
  String get stringNames => openMidi.map((m) => noteName(m % 12)).join(' ');

  String get fullLabel => '$name · $stringNames';

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'openMidi': openMidi};
}

/// Built-in tunings, from the common guitar shapes to extended-range and
/// other string instruments.
const List<InstrumentTuning> tuningPresets = [
  InstrumentTuning(id: 'guitar', name: 'Guitar', openMidi: [40, 45, 50, 55, 59, 64]),
  InstrumentTuning(id: 'drop_d', name: 'Drop D', openMidi: [38, 45, 50, 55, 59, 64]),
  InstrumentTuning(id: 'half_down', name: 'Half-step down', openMidi: [39, 44, 49, 54, 58, 63]),
  InstrumentTuning(id: 'dadgad', name: 'DADGAD', openMidi: [38, 45, 50, 55, 57, 62]),
  InstrumentTuning(id: 'open_g', name: 'Open G', openMidi: [38, 43, 50, 55, 59, 67]),
  InstrumentTuning(id: 'seven', name: '7-string', openMidi: [35, 40, 45, 50, 55, 59, 64]),
  InstrumentTuning(id: 'eight', name: '8-string', openMidi: [30, 35, 40, 45, 50, 55, 59, 64]),
  InstrumentTuning(id: 'bass', name: 'Bass', openMidi: [28, 33, 38, 43]),
  InstrumentTuning(id: 'ukulele', name: 'Ukulele', openMidi: [67, 60, 64, 69]),
];

InstrumentTuning customTuning(List<int> openMidi) =>
    InstrumentTuning(id: 'custom', name: 'Custom tuning', openMidi: List.unmodifiable(openMidi));

/// Match a saved tuning (id + strings) to a preset, otherwise make a custom one.
InstrumentTuning resolveTuning(String id, List<int>? openMidi) {
  for (final t in tuningPresets) {
    if (t.id == id) return t;
  }
  if (openMidi != null && openMidi.length >= 3 && openMidi.length <= 8) {
    return customTuning(openMidi);
  }
  return tuningPresets.first;
}

const int minStrings = 3;
const int maxStrings = 8;
const int minStringMidi = 21; // A0
const int maxStringMidi = 84; // C6
