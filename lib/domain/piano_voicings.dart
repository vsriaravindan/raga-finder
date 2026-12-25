import 'chord.dart';

class PianoNote {
  const PianoNote({required this.midi, required this.degree, required this.pitchClass});
  final int midi;
  final String degree;
  final int pitchClass;
}

class PianoVoicing {
  PianoVoicing({required this.label, required this.notes});
  final String label;
  final List<PianoNote> notes;

  int get lowMidi => notes.map((n) => n.midi).reduce((a, b) => a < b ? a : b);
  int get highMidi => notes.map((n) => n.midi).reduce((a, b) => a > b ? a : b);
  String get midiKey => notes.map((n) => n.midi).join(',');
}

const List<String> _ordinals = ['Root position', '1st inversion', '2nd inversion', '3rd inversion'];

/// Keyboard voicings for a chord: root position followed by inversions, each
/// moving the lowest note up an octave. Root sits in octave 4 (MIDI 60 + pc).
List<PianoVoicing> pianoVoicings(Chord chord, {int maxVoicings = 4}) {
  final base = 60 + chord.rootPc;
  final rootPos = <PianoNote>[
    for (final t in chord.tones)
      PianoNote(midi: base + t.semitones, degree: t.degree, pitchClass: t.pitchClass),
  ]..sort((a, b) => a.midi.compareTo(b.midi));
  final out = <PianoVoicing>[];
  final seen = <String>{};
  var current = rootPos;
  final count = maxVoicings.clamp(1, 4);
  for (var k = 0; k < count; k++) {
    final key = current.map((n) => n.midi).join(',');
    if (seen.add(key)) {
      out.add(PianoVoicing(label: _ordinals[k], notes: List.unmodifiable(current)));
    }
    if (k == count - 1) break;
    // move the lowest note up an octave for the next inversion
    final lowest = current.first;
    final moved = PianoNote(midi: lowest.midi + 12, degree: lowest.degree, pitchClass: lowest.pitchClass);
    current = [...current.skip(1), moved]..sort((a, b) => a.midi.compareTo(b.midi));
  }
  return out;
}
