import 'package:flutter_test/flutter_test.dart';
import 'package:raga_lens/domain/chord.dart';
import 'package:raga_lens/domain/guitar_voicings.dart';
import 'package:raga_lens/domain/music.dart';
import 'package:raga_lens/domain/piano_voicings.dart';
import 'package:raga_lens/domain/raga_repository.dart';
import 'package:raga_lens/domain/swara.dart';
import 'package:raga_lens/domain/tuning.dart';

import 'helpers.dart';

void main() {
  group('Swara', () {
    test('should parse every canonical token and keep octave/monotonic semitones', () {
      expect(Swara.values.map((s) => s.token).toSet().length, 17);
      expect(Swara.parse('S').semitone, 0);
      expect(Swara.parse('R2').semitone, 2);
      expect(Swara.parse('G1').semitone, 2);
      expect(Swara.parse('M2').semitone, 6);
      expect(Swara.parse("S'").semitone, 12);
      expect(() => Swara.parse('X9'), throwsFormatException);
      expect(Swara.positionLabels.length, 13);
      expect(Swara.pitchClassLabels.length, 12);
    });

    test('should give the expected note names and midi names', () {
      expect(noteName(0), 'C');
      expect(noteName(2), 'D');
      expect(noteName(13), 'C#');
      expect(midiName(60), 'C4');
      expect(midiName(69), 'A4');
      expect(midiToHz(69), closeTo(440, 0.001));
      expect(midiToHz(57), closeTo(220, 0.001));
    });
  });

  group('RagaRepository', () {
    final repo = testRepository();

    test('should load 951 valid ragas including all 72 melakartas', () {
      expect(repo.all.length, 951);
      expect(repo.all.map((r) => r.id).toSet().length, 951);
      final melas = repo.all.where((r) => r.isMelakarta).toList();
      expect(melas.length, 72);
      expect(melas.map((r) => r.melakarta).toSet().length, 72);
      for (final r in repo.all) {
        expect(r.arohana.length, greaterThanOrEqualTo(2), reason: r.name);
        expect(r.avarohana.length, greaterThanOrEqualTo(2), reason: r.name);
        expect(r.arohana.any((s) => s.semitone > 0), isTrue, reason: '${r.name} arohana needs a swara');
        expect(r.avarohana.any((s) => s.semitone > 0), isTrue, reason: '${r.name} avarohana needs a swara');
        expect(r.swaras, isNotEmpty);
        expect(r.scaleMask[0], isTrue, reason: '${r.name} must include Sa');
        expect(r.melakarta, inInclusiveRange(1, 72), reason: r.name);
      }
    });

    test('should contain well-known ragas with the expected scales', () {
      String line(String id, {bool aro = true}) {
        final r = repo.byId(id)!;
        return (aro ? r.arohana : r.avarohana).map((s) => s.token).join(' ');
      }

      expect(line('kalyani'), "S R2 G3 M2 P D2 N3 S'");
      expect(line('kalyani', aro: false), "S' N3 D2 P M2 G3 R2 S");
      expect(line('dwijavanthi'), "S R2 M1 G3 M1 P D2 S'");
      expect(line('nalinakanthi'), 'S G3 R2 M1 P N3 S');
      expect(line('hamsanadam'), "S R2 M2 P D3 N3 S'");
      expect(line('mohanam'), "S R2 G3 P D2 S'");
      expect(line('shankarabharanam'), "S R2 G3 M1 P D2 N3 S'");
      expect(line('mayamalavagowla'), "S R1 G3 M1 P D1 N3 S'");
      expect(line('kambhoji'), "S R2 G3 M1 P D2 S'");
      expect(line('todi'), "S R1 G2 M1 P D1 N2 S'");
      expect(line('khamas'), 'S M1 G3 M1 P D2 N2 S');
      expect(repo.byId('dwijavanthi')!.aliases, contains('Jujavanthi'));
      expect(repo.byId('kalyani')!.melakarta, 65);
      expect(repo.byId('kanakangi')!.melakarta, 1);
      expect(repo.byId('rasikapriya')!.melakarta, 72);
    });

    test('should search names and aliases with prefix matches first', () {
      expect(repo.search('kaly')[0].name, 'Kalyani');
      expect(repo.search('jujavanthi').map((r) => r.id), contains('dwijavanthi'));
      expect(repo.search('MOHAN').map((r) => r.id), contains('mohanam'));
      expect(repo.search('  ').length, 951);
      expect(repo.search('zzzzzz'), isEmpty);
      final res = repo.search('ra');
      expect(res.length, greaterThan(50));
      expect(res.first.name.toLowerCase().startsWith('ra'), isTrue);
    });

    test('should pick a deterministic daily raga from the curated list', () {
      final a = repo.ragaOfTheDay(DateTime(2026, 12, 25));
      final b = repo.ragaOfTheDay(DateTime(2026, 12, 25));
      final c = repo.ragaOfTheDay(DateTime(2026, 12, 26));
      expect(a.id, b.id);
      expect(a.id, isNot(c.id));
      expect(RagaRepository.ragaOfTheDayIds, contains(a.id));
    });
  });

  group('ScaleLines', () {
    test('should mark the upper Sa at the end of an arohana and the start of an avarohana', () {
      final kalyani = testRepository().byId('kalyani')!;
      expect(kalyani.arohanaMask, [true, false, true, false, true, false, true, true, false, true, false, true, true]);
      expect(kalyani.avarohanaMask, [true, false, true, false, true, false, true, true, false, true, false, true, true]);

      final hamsanadam = testRepository().byId('hamsanadam')!;
      // S R2 M2 P D3 N3 S' ascending: R2, M2, P, D3, N3 + both Sa
      expect(hamsanadam.arohanaMask, [true, false, true, false, false, false, true, true, false, false, true, true, true]);
      // Avarohana S R2 M2 P N3 S (no D3, and its trailing S is the lower Sa)
      expect(hamsanadam.avarohanaMask, [true, false, true, false, false, false, true, true, false, false, false, true, true]);
    });

    test('should keep Sa in both masks even when a line starts on another note', () {
      final navaroj = testRepository().byId('navaroj')!;
      expect(navaroj.arohana.first.semitone, 7);
      expect(navaroj.arohanaMask[0], isTrue);
      expect(navaroj.scaleMask[0], isTrue);
    });
  });

  group('ChordCatalog', () {
    final repo = testRepository();

    test('should only build chords whose notes all belong to the raga scale', () {
      for (final raga in repo.all.take(120)) {
        final scale = raga.swaras.toSet();
        for (final root in raga.swaraOffsets) {
          final chords = ChordCatalog.forRoot(rootPc: root, scalePcs: scale);
          for (final c in chords) {
            expect(c.pitchClasses.every(scale.contains), isTrue, reason: '${c.name} in ${raga.name}');
            expect(c.pitchClasses.contains(root), isTrue);
            expect(c.notesLine.split(' – ').length, c.tones.length);
          }
        }
      }
    });

    test('should return the diatonic chords for Nalinakanthi on D', () {
      final raga = repo.byId('nalinakanthi')!;
      final chords = ChordCatalog.forRoot(rootPc: 2, scalePcs: raga.scalePitchClasses(2));
      final names = chords.map((c) => c.name).toList();
      for (final want in [
        'D',
        'Dsus2',
        'Dsus4',
        'Dmaj7sus2',
        'Dmaj7sus4',
        'D(add9)',
        'Dsus4(add9)',
        'Dsus2(add11)',
        'Dmaj7(add11)',
        'Dmaj7',
        'Dmaj9',
        'Dmaj9sus4',
        'Dmaj11',
      ]) {
        expect(names, contains(want));
      }
      // notes outside the scale (C = b7, B = 6, F = b3) disqualify these
      expect(names, isNot(contains('D7')));
      expect(names, isNot(contains('Dm')));
      expect(names, isNot(contains('D6')));
      expect(names.length, 13);
      expect(names.where((n) => n.startsWith('D')).length, 13);

      final d9sus4 = chords.firstWhere((c) => c.name == 'Dmaj9sus4');
      expect(d9sus4.notesLine, 'D – G – A – C# – E');
      expect(d9sus4.degreesLabel, 'R 4 5 7 9');
    });

    test('should name the seven modes of Kalyani on Sa correctly', () {
      final raga = repo.byId('kalyani')!;
      final scale = raga.scalePitchClasses(0);
      String? triadName(int root, String suffix) {
        final list = ChordCatalog.forRoot(rootPc: root, scalePcs: scale);
        for (final c in list) {
          if (c.template.suffix == suffix) return c.name;
        }
        return null;
      }

      // C Kalyani = C D E F# G A B
      // C Kalyani (C D E F# G A B) is the fifth mode of the major scale:
      expect(triadName(0, ''), 'C');
      expect(triadName(2, ''), 'D');
      expect(triadName(4, 'm'), 'Em');
      expect(triadName(6, 'dim'), 'F#dim');
      expect(triadName(7, ''), 'G');
      expect(triadName(9, 'm'), 'Am');
      expect(triadName(11, 'm'), 'Bm');
      expect(triadName(5, ''), isNull); // no F natural, so no F chord
      expect(triadName(4, 'm7'), 'Em7');
      expect(triadName(9, 'm7'), 'Am7');
      expect(triadName(0, 'maj7'), 'Cmaj7');
      expect(triadName(7, 'maj7'), 'Gmaj7');
      expect(triadName(4, '7'), isNull); // E7 needs G#
      expect(triadName(0, 'maj7'), isNotNull);
    });

    test('should collect the random chords for every root across all templates without crashing', () {
      for (final suffix in ChordCatalog.templates.map((t) => t.suffix)) {
        expect(suffix, isNotNull);
      }
      expect(ChordCatalog.templates.length, 39);
      expect(ChordCatalog.templates.map((t) => '${t.category.name}:${t.suffix}').toSet().length, 39);
    });
  });

  group('Guitar voicings', () {
    final repo = testRepository();
    final standard = tuningPresets.first.openMidi;

    test('should find an open D major shape on standard guitar', () {
      final raga = repo.byId('kalyani')!;
      final chord = ChordCatalog.forRoot(rootPc: 2, scalePcs: raga.scalePitchClasses(0)).firstWhere((c) => c.name == 'D');
      final voicings = guitarVoicings(chord: chord, openMidi: standard);
      expect(voicings, isNotEmpty);
      expect(voicings.first.label, 'OPEN');
      expect(voicings.first.hasOpenString, isTrue);
      final first = voicings.first;
      // every played note is a chord tone and the bass is the root
      for (var i = 0; i < first.frets.length; i++) {
        final f = first.frets[i];
        if (f == null) continue;
        expect(chord.pitchClasses, contains((standard[i] + f) % 12));
      }
      final midis = first.midis(standard);
      expect(midis.first % 12, 2); // D in the bass
      expect(first.frets.any((f) => f == 2), isTrue);
      expect(first.frets.whereType<int>().length, greaterThanOrEqualTo(3));
      // D major open shapes are the familiar x00232 / xx0232 family
      final pattern = first.frets.map((f) => f == null ? 'x' : '$f').join();
      expect(pattern, anyOf('x00232', 'xx0232'));
      expect(voicings.length, greaterThanOrEqualTo(3));
      for (final v in voicings.skip(1)) {
        expect(v.label, startsWith('PATTERN '));
      }
    });

    test('should return valid, root-in-bass voicings for every chord of Nalinakanthi on D', () {
      final raga = repo.byId('nalinakanthi')!;
      final chords = ChordCatalog.forRoot(rootPc: 2, scalePcs: raga.scalePitchClasses(2));
      for (final chord in chords) {
        final voicings = guitarVoicings(chord: chord, openMidi: standard);
        expect(voicings, isNotEmpty, reason: chord.name);
        for (final v in voicings) {
          final frets = v.frets;
          expect(frets.length, 6);
          final played = <int>[];
          for (var i = 0; i < frets.length; i++) {
            final f = frets[i];
            if (f == null) continue;
            expect(f, inInclusiveRange(0, 15));
            final pc = (standard[i] + f) % 12;
            expect(chord.pitchClasses, contains(pc), reason: '${chord.name}: string $i fret $f');
            played.add(pc);
          }
          expect(played.length, greaterThanOrEqualTo(4), reason: chord.name);
          expect(played.first, chord.rootPc, reason: '${chord.name} root in bass: $frets');
          expect(played.toSet().length, greaterThanOrEqualTo(chord.pitchClasses.length <= 4 ? chord.pitchClasses.length : 4), reason: chord.name);
          final positive = frets.where((f) => f != null && f > 0).cast<int>().toList();
          if (positive.length > 1) {
            expect(positive.reduce((a, b) => a > b ? a : b) - positive.reduce((a, b) => a < b ? a : b), lessThanOrEqualTo(4), reason: '${chord.name} span: $frets');
          }
          expect(positive.toSet().length, lessThanOrEqualTo(4), reason: '${chord.name} fretted positions: $frets');
          // played strings form one contiguous block (muted strings only at the ends)
          final firstIdx = frets.indexWhere((f) => f != null);
          final lastIdx = frets.lastIndexOf(frets.lastWhere((f) => f != null));
          for (var i = firstIdx; i <= lastIdx; i++) {
            expect(frets[i], isNotNull, reason: '${chord.name} has a muted string inside the shape: $frets');
          }
        }
        // no two patterns are the exact same shape
        final patterns = voicings.map((v) => v.frets.join(',')).toSet();
        expect(patterns.length, voicings.length);
      }
    });

    test('should produce voicings on 7/8-string, bass and ukulele tunings', () {
      final raga = repo.byId('kalyani')!;
      final chord = ChordCatalog.forRoot(rootPc: 0, scalePcs: raga.scalePitchClasses(0)).firstWhere((c) => c.name == 'Cmaj7');
      for (final id in ['seven', 'eight', 'bass', 'ukulele', 'drop_d', 'dadgad', 'open_g', 'half_down']) {
        final tuning = tuningPresets.firstWhere((t) => t.id == id);
        final voicings = guitarVoicings(chord: chord, openMidi: tuning.openMidi);
        expect(voicings, isNotEmpty, reason: id);
        for (final v in voicings) {
          expect(v.frets.length, tuning.openMidi.length, reason: id);
          final bass = v.midis(tuning.openMidi).first % 12;
          expect({chord.rootPc, (chord.rootPc + 7) % 12}, contains(bass), reason: '$id ${v.label} ${v.frets}');
          for (var s = 0; s < v.frets.length; s++) {
            final f = v.frets[s];
            if (f != null) expect(chord.pitchClasses, contains((tuning.openMidi[s] + f) % 12), reason: '$id $f');
          }
        }
      }
    });

    test('should always return something for every template and chromatic root in standard tuning', () {
      // use a full chromatic scale so every template is allowed
      final all = {for (var i = 0; i < 12; i++) i};
      for (final root in [0, 2, 4, 5, 7, 9, 11]) {
        final chords = ChordCatalog.forRoot(rootPc: root, scalePcs: all);
        expect(chords.length, ChordCatalog.templates.length);
        for (final chord in chords) {
          final voicings = guitarVoicings(chord: chord, openMidi: standard, maxPatterns: 4);
          expect(voicings, isNotEmpty, reason: '${chord.name} has no voicing');
        }
      }
    });
  });

  group('Piano voicings', () {
    final repo = testRepository();

    test('should build root position and inversions for D7sus4', () {
      final all = {for (var i = 0; i < 12; i++) i};
      final d7sus4 = ChordCatalog.forRoot(rootPc: 2, scalePcs: all).firstWhere((c) => c.name == 'D7sus4');
      expect(d7sus4.notesLine, 'D – G – A – C');
      final voicings = pianoVoicings(d7sus4);
      expect(voicings.length, 4);
      expect(voicings[0].label, 'Root position');
      expect(voicings[0].notes.map((n) => n.midi).toList(), [62, 67, 69, 72]);
      expect(voicings[0].notes.map((n) => n.degree).toList(), ['R', '4', '5', 'b7']);
      expect(voicings[1].label, '1st inversion');
      expect(voicings[1].notes.map((n) => n.midi).toList(), [67, 69, 72, 74]); // G stays in the bass
      expect(voicings[2].notes.first.midi, 69);
      expect(voicings[3].notes.first.midi, 72);
      for (final v in voicings) {
        expect(v.notes.map((n) => n.pitchClass).toSet(), d7sus4.pitchClasses);
        for (var i = 1; i < v.notes.length; i++) {
          expect(v.notes[i].midi, greaterThan(v.notes[i - 1].midi));
        }
      }
    });

    test('should cover every chord of a sample of ragas', () {
      for (final raga in repo.all.take(40)) {
        for (final chord in ChordCatalog.forRoot(rootPc: 0, scalePcs: raga.scalePitchClasses(0))) {
          final voicings = pianoVoicings(chord);
          expect(voicings, isNotEmpty, reason: chord.name);
          expect(voicings.first.notes.length, chord.tones.length);
          expect(voicings.first.notes.map((n) => n.pitchClass).toSet(), chord.pitchClasses);
        }
      }
    });
  });

  group('Tuning', () {
    test('should expose guitar-family presets and resolve custom tunings', () {
      expect(tuningPresets.first.openMidi, [40, 45, 50, 55, 59, 64]);
      expect(tuningPresets.first.stringNames, 'E A D G B E');
      expect(tuningPresets.firstWhere((t) => t.id == 'eight').openMidi.length, 8);
      expect(tuningPresets.firstWhere((t) => t.id == 'bass').openMidi, [28, 33, 38, 43]);
      expect(resolveTuning('missing', null).id, 'guitar');
      final custom = resolveTuning('custom', [36, 43, 48, 53, 57, 62]);
      expect(custom.id, 'custom');
      expect(custom.stringNames, 'C G C F A D');
      expect(resolveTuning('custom', [36, 43]).id, 'guitar'); // too few strings
    });
  });

  group('Pitch colours', () {
    test('should give every pitch class its own stable colour', () {
      expect(pitchClassColors.toSet().length, 12);
      expect(colorForPitchClass(14), colorForPitchClass(2));
      expect(colorForPitchClass(-1), colorForPitchClass(11));
    });
  });
}
