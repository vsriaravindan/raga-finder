import 'chord.dart';

/// One playable chord shape on a fretted instrument.
class GuitarVoicing {
  GuitarVoicing({
    required this.frets,
    required this.label,
    required this.score,
    required this.rootPc,
  });

  /// One entry per string, lowest string first. `null` means the string is muted.
  final List<int?> frets;

  /// "OPEN", "PATTERN 1", ...
  final String label;
  final int score;
  final int rootPc;

  int get playedCount => frets.where((f) => f != null).length;

  bool get hasOpenString => frets.any((f) => f == 0);

  int get minPositiveFret {
    var m = 99;
    for (final f in frets) {
      if (f != null && f > 0 && f < m) m = f;
    }
    return m;
  }

  int get maxPositiveFret {
    var m = 0;
    for (final f in frets) {
      if (f != null && f > m) m = f;
    }
    return m;
  }

  /// Nut position (0) for open shapes, otherwise the lowest fret drawn.
  int get baseFret => hasOpenString || minPositiveFret == 99 ? 0 : minPositiveFret;

  int get rowCount {
    if (baseFret == 0) {
      final m = maxPositiveFret;
      return m <= 4 ? 4 : 5;
    }
    final span = maxPositiveFret - minPositiveFret + 1;
    return span < 3 ? 3 : (span > 5 ? 5 : span);
  }

  int? midiFor(int stringIndex, List<int> openMidi) {
    final f = frets[stringIndex];
    return f == null ? null : openMidi[stringIndex] + f;
  }

  /// The played notes from lowest string to highest.
  List<int> midis(List<int> openMidi) => [
        for (var i = 0; i < frets.length; i++)
          if (frets[i] != null) openMidi[i] + frets[i]!,
      ];
}

class _Candidate {
  _Candidate(this.frets, this.score);
  final List<int?> frets;
  final int score;
}

int _popcount(int v) {
  var c = 0;
  var x = v;
  while (x != 0) {
    x &= x - 1;
    c++;
  }
  return c;
}

/// Finds playable voicings for [chord] on an instrument with the given open
/// strings. Only chord tones are played, the root is in the bass, the hand
/// stays within [maxSpan] frets and at most [maxFrettedPositions] frets are
/// pressed. Results: an "OPEN" shape (when one exists) followed by the best
/// distinct positions.
List<GuitarVoicing> guitarVoicings({
  required Chord chord,
  required List<int> openMidi,
  int maxFret = 15,
  int maxPatterns = 6,
  int maxSpan = 4,
  int maxFrettedPositions = 4,
}) {
  final n = openMidi.length;
  if (n < 3) return const [];
  final chordPcs = chord.pitchClasses;
  final rootPc = chord.rootPc;
  final fifthPc = (rootPc + 7) % 12;
  final targetDistinct = chordPcs.length <= 4 ? chordPcs.length : 4;

  List<_Candidate> search({required int distinct, required bool rootBassOnly, required bool allowFifthBass, int? minPlayedOverride}) {
    final perString = List.generate(n, (i) {
      final list = <int?>[null];
      final open = openMidi[i];
      for (var f = 0; f <= maxFret; f++) {
        if (chordPcs.contains((open + f) % 12)) list.add(f);
      }
      return list;
    });
    final minPlayed = minPlayedOverride ?? (n >= 4 ? 4 : n);
    final rootBit = 1 << rootPc;
    final chosen = List<int?>.filled(n, null);
    final out = <_Candidate>[];

    void dfs(int i, bool started, bool closed, int mask, int fretMask, int played, int openCount, int minPos,
        int maxPos, int? bassPc) {
      if (played + (n - i) < minPlayed) return;
      if (i == n) {
        if (played < minPlayed) return;
        if ((mask & rootBit) == 0) return;
        final distinctCount = _popcount(mask);
        if (distinctCount < distinct) return;
        if (rootBassOnly && bassPc != rootPc) return;
        if (!rootBassOnly && allowFifthBass && bassPc != rootPc && bassPc != fifthPc) return;

        var score = distinctCount * 12 + played * 3 + openCount * 4;
        score -= ((maxPos - minPos) * 2.5).round();
        score -= _popcount(fretMask) * 2;
        score -= minPos == 99 ? 0 : minPos;
        if (bassPc == rootPc) score += 6;
        // comfortable fingers: adjacent played strings should not stretch too far
        var prevFret = -100;
        for (var s = 0; s < n; s++) {
          final f = chosen[s];
          if (f == null) continue;
          if (prevFret != -100 && (f - prevFret).abs() > 2) score -= 5 * ((f - prevFret).abs() - 2);
          prevFret = f;
        }
        // the top note being the root or the third sounds complete
        for (var s = n - 1; s >= 0; s--) {
          final f = chosen[s];
          if (f != null) {
            final pc = (openMidi[s] + f) % 12;
            if (pc == rootPc) score += 2;
            break;
          }
        }
        out.add(_Candidate(List<int?>.from(chosen), score));
        return;
      }
      for (final f in perString[i]) {
        if (f == null) {
          if (closed) continue;
          chosen[i] = null;
          dfs(i + 1, started, started, mask, fretMask, played, openCount, minPos, maxPos, bassPc);
          continue;
        }
        if (closed) continue;
        var newMin = minPos;
        var newMax = maxPos;
        var newFretMask = fretMask;
        if (f > 0) {
          if (f < newMin) newMin = f;
          if (f > newMax) newMax = f;
          if (newMax - newMin > maxSpan) continue;
          final bit = 1 << f;
          if (newFretMask & bit == 0) {
            if (_popcount(newFretMask) + 1 > maxFrettedPositions) continue;
            newFretMask |= bit;
          }
          // once the first positive fret is chosen, ignore frets far outside the hand window
          if (f > newMin + maxSpan) continue;
        }
        chosen[i] = f;
        final pc = (openMidi[i] + f) % 12;
        dfs(i + 1, true, false, mask | (1 << pc), newFretMask, played + 1, openCount + (f == 0 ? 1 : 0), newMin,
            newMax, bassPc ?? pc);
      }
    }

    dfs(0, false, false, 0, 0, 0, 0, 99, 0, null);
    return out;
  }

  // 1. the idiomatic search: all essential chord tones, root in the bass
  var raw = search(distinct: targetDistinct, rootBassOnly: true, allowFifthBass: false);
  // 2. fall back to fifth-in-bass shapes when the root cannot sit in the bass
  if (raw.length < 2) {
    raw = [...raw, ...search(distinct: targetDistinct, rootBassOnly: false, allowFifthBass: true)];
  }
  // 3. last resort for big chords or short instruments: fewer played strings/tones
  final distinctUsed = targetDistinct;
  if (raw.length < 2 && (distinctUsed > 3 || n <= 4)) {
    raw = [...raw, ...search(distinct: distinctUsed > 3 ? targetDistinct - 1 : targetDistinct, rootBassOnly: false, allowFifthBass: true, minPlayedOverride: n >= 4 ? 3 : n)];
    if (raw.isEmpty) raw = search(distinct: 3, rootBassOnly: false, allowFifthBass: true, minPlayedOverride: n >= 4 ? 3 : n);
  }
  if (raw.isEmpty) return const [];

  // best shape per fret pattern
  final best = <String, _Candidate>{};
  for (final c in raw) {
    final key = c.frets.map((f) => f ?? -1).join(',');
    final prev = best[key];
    if (prev == null || c.score > prev.score) best[key] = c;
  }
  final sorted = best.values.toList()..sort((a, b) => b.score.compareTo(a.score));

  String pitchKey(List<int?> frets) {
    final pcs = <int>[];
    for (var i = 0; i < frets.length; i++) {
      final f = frets[i];
      if (f != null) pcs.add((openMidi[i] + f) % 12);
    }
    return pcs.join(',');
  }

  final selected = <_Candidate>[];
  final usedPitchKeys = <String>{};
  // OPEN: the best shape that uses at least one open string
  for (final c in sorted) {
    if (c.frets.any((f) => f == 0)) {
      selected.add(c);
      usedPitchKeys.add(pitchKey(c.frets));
      break;
    }
  }
  int minPosOf(List<int?> frets) {
    var m = 99;
    for (final f in frets) {
      if (f != null && f > 0 && f < m) m = f;
    }
    return m;
  }

  // PATTERNS: different hand positions first
  for (final c in sorted) {
    if (selected.length >= maxPatterns) break;
    if (selected.contains(c)) continue;
    final pk = pitchKey(c.frets);
    if (usedPitchKeys.contains(pk)) continue;
    final pos = minPosOf(c.frets);
    final farEnough = selected.every((s) => (minPosOf(s.frets) - pos).abs() >= 2 || (pos == 99 && minPosOf(s.frets) == 99));
    if (!farEnough) continue;
    selected.add(c);
    usedPitchKeys.add(pk);
  }
  // then other high-scoring shapes that sound noticeably different
  for (final c in sorted) {
    if (selected.length >= maxPatterns) break;
    if (selected.contains(c)) continue;
    final pk = pitchKey(c.frets);
    if (usedPitchKeys.contains(pk)) continue;
    selected.add(c);
    usedPitchKeys.add(pk);
  }

  final result = <GuitarVoicing>[];
  var pattern = 0;
  for (final c in selected) {
    final isOpen = c.frets.any((f) => f == 0);
    final label = isOpen && result.every((v) => !v.hasOpenString) ? 'OPEN' : 'PATTERN ${++pattern}';
    result.add(GuitarVoicing(frets: c.frets, label: label, score: c.score, rootPc: rootPc));
  }
  return result;
}
