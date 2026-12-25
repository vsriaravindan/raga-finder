import 'music.dart';

/// The chord families shown as filter chips under "Diatonic chords".
enum ChordCategory {
  triad('Triad'),
  suspended('Suspended'),
  add('Add'),
  sixth('Sixth'),
  seventh('Seventh'),
  ninth('Ninth'),
  eleventh('Eleventh'),
  thirteenth('Thirteenth');

  const ChordCategory(this.label);
  final String label;
}

class ChordToneSpec {
  const ChordToneSpec(this.semitones, this.degree);

  /// Semitones above the chord root, in the chord's natural closed voicing
  /// (9ths, 11ths and 13ths sit above the octave: 14, 17, 21).
  final int semitones;

  /// Interval name relative to the root: R, 2, b3, 3, 4, b5, 5, #5, bb7, 6,
  /// b7, 7, 9, 11, 13.
  final String degree;
}

class ChordTemplate {
  const ChordTemplate(this.suffix, this.category, this.tones);
  final String suffix;
  final ChordCategory category;
  final List<ChordToneSpec> tones;
}

/// Every chord shape RagaLens can build, in display order. A chord is offered
/// for a root only when every one of its tones belongs to the raga's scale.
class ChordCatalog {
  const ChordCatalog._();

  static const List<ChordTemplate> templates = [
    // Triad
    ChordTemplate('', ChordCategory.triad, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5')]),
    ChordTemplate('m', ChordCategory.triad, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5')]),
    ChordTemplate('dim', ChordCategory.triad, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(6, 'b5')]),
    ChordTemplate('aug', ChordCategory.triad, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(8, '#5')]),
    // Suspended
    ChordTemplate('sus2', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(2, '2'), ChordToneSpec(7, '5')]),
    ChordTemplate('sus4', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5')]),
    ChordTemplate('7sus2', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(2, '2'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7')]),
    ChordTemplate('7sus4', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7')]),
    ChordTemplate('maj7sus2', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(2, '2'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7')]),
    ChordTemplate('maj7sus4', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7')]),
    ChordTemplate('9sus4', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9')]),
    ChordTemplate('maj9sus4', ChordCategory.suspended, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7'), ChordToneSpec(14, '9')]),
    // Add
    ChordTemplate('(add9)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(14, '9')]),
    ChordTemplate('m(add9)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(14, '9')]),
    ChordTemplate('sus4(add9)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(5, '4'), ChordToneSpec(7, '5'), ChordToneSpec(14, '9')]),
    ChordTemplate('sus2(add11)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(2, '2'), ChordToneSpec(7, '5'), ChordToneSpec(17, '11')]),
    ChordTemplate('m(add11)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(17, '11')]),
    ChordTemplate('maj7(add11)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7'), ChordToneSpec(17, '11')]),
    ChordTemplate('7(add11)', ChordCategory.add, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(17, '11')]),
    // Sixth
    ChordTemplate('6', ChordCategory.sixth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(9, '6')]),
    ChordTemplate('m6', ChordCategory.sixth, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(9, '6')]),
    ChordTemplate('6/9', ChordCategory.sixth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(9, '6'), ChordToneSpec(14, '9')]),
    ChordTemplate('m6/9', ChordCategory.sixth, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(9, '6'), ChordToneSpec(14, '9')]),
    // Seventh
    ChordTemplate('maj7', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7')]),
    ChordTemplate('m7', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7')]),
    ChordTemplate('7', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7')]),
    ChordTemplate('m7b5', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(6, 'b5'), ChordToneSpec(10, 'b7')]),
    ChordTemplate('dim7', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(6, 'b5'), ChordToneSpec(9, 'bb7')]),
    ChordTemplate('mMaj7', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7')]),
    ChordTemplate('7#5', ChordCategory.seventh, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(8, '#5'), ChordToneSpec(10, 'b7')]),
    // Ninth
    ChordTemplate('maj9', ChordCategory.ninth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7'), ChordToneSpec(14, '9')]),
    ChordTemplate('m9', ChordCategory.ninth, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9')]),
    ChordTemplate('9', ChordCategory.ninth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9')]),
    // Eleventh
    ChordTemplate('maj11', ChordCategory.eleventh, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7'), ChordToneSpec(14, '9'), ChordToneSpec(17, '11')]),
    ChordTemplate('m11', ChordCategory.eleventh, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9'), ChordToneSpec(17, '11')]),
    ChordTemplate('11', ChordCategory.eleventh, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9'), ChordToneSpec(17, '11')]),
    // Thirteenth
    ChordTemplate('maj13', ChordCategory.thirteenth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(11, '7'), ChordToneSpec(14, '9'), ChordToneSpec(21, '13')]),
    ChordTemplate('m13', ChordCategory.thirteenth, [ChordToneSpec(0, 'R'), ChordToneSpec(3, 'b3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9'), ChordToneSpec(21, '13')]),
    ChordTemplate('13', ChordCategory.thirteenth, [ChordToneSpec(0, 'R'), ChordToneSpec(4, '3'), ChordToneSpec(7, '5'), ChordToneSpec(10, 'b7'), ChordToneSpec(14, '9'), ChordToneSpec(21, '13')]),
  ];

  /// Every chord whose notes all belong to [scalePcs], for one root.
  /// The root itself must be in the scale.
  static List<Chord> forRoot({required int rootPc, required Set<int> scalePcs}) {
    if (!scalePcs.contains(rootPc % 12)) return const [];
    return [
      for (final t in templates)
        if (t.tones.every((tone) => scalePcs.contains((rootPc + tone.semitones) % 12)))
          Chord(rootPc: rootPc, template: t),
    ];
  }
}

class ChordTone {
  const ChordTone({required this.pitchClass, required this.degree, required this.semitones});
  final int pitchClass;
  final String degree;
  final int semitones;
  String get noteName => musicNoteName(pitchClass);
}

String musicNoteName(int pc) => noteName(pc);

/// A concrete chord: a root note plus a template, with all of its tones.
class Chord {
  Chord({required this.rootPc, required this.template})
      : tones = List<ChordTone>.unmodifiable([
          for (final s in template.tones)
            ChordTone(pitchClass: (rootPc + s.semitones) % 12, degree: s.degree, semitones: s.semitones),
        ]);

  final int rootPc;
  final ChordTemplate template;
  final List<ChordTone> tones;

  String get name => '${noteName(rootPc)}${template.suffix}';
  ChordCategory get category => template.category;
  Set<int> get pitchClasses => {for (final t in tones) t.pitchClass};

  /// Interval labels in tonal order, e.g. R, 4, 5, b7.
  String get degreesLabel => tones.map((t) => t.degree).join(' ');

  /// "D – G – A – C"
  String get notesLine => tones.map((t) => t.noteName).join(' – ');

  /// Sorted pitch classes in the chord.
  List<int> get sortedPitchClasses => pitchClasses.toList()..sort();

  /// The degree label for a pitch class, or null when the note is not a chord tone.
  String? degreeForPitchClass(int pc) {
    for (final t in tones) {
      if (t.pitchClass == pc % 12) return t.degree;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is Chord && other.rootPc == rootPc && other.template.suffix == template.suffix;

  @override
  int get hashCode => Object.hash(rootPc, template.suffix);
}
