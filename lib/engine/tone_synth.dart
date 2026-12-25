import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/music.dart';
import 'wav.dart';

/// Small synthesiser for playing back arohana/avarohana lines and chords
/// inside the app (no audio assets needed).
class ToneSynth {
  const ToneSynth._();

  static const int _sr = 22050;

  /// A soft sung line. Each MIDI note lasts [noteSec] seconds.
  static Uint8List sequenceWav(List<int> midis, {double noteSec = 0.40}) {
    if (midis.isEmpty) return wavFromPcm16(Int16List(0), _sr);
    final perNote = (noteSec * _sr).round();
    final gap = (0.02 * _sr).round();
    final out = Float64List(midis.length * (perNote + gap));
    // Note k is written at k * (perNote + gap).
    for (var k = 0; k < midis.length; k++) {
      final f = midiToHz(midis[k]);
      final start = k * (perNote + gap);
      final attack = (0.02 * _sr).round();
      final release = (0.05 * _sr).round();
      for (var i = 0; i < perNote; i++) {
        final t = i / _sr;
        final vib = 0.10 * math.sin(2 * math.pi * 5.2 * t);
        final ff = f * math.pow(2, vib / 12).toDouble();
        final ph = 2 * math.pi * ff * t;
        var env = 1.0;
        if (i < attack) env = i / attack;
        if (i > perNote - release) env *= (perNote - i) / release;
        env *= 0.75 + 0.25 * math.exp(-t * 2.2);
        final v = math.sin(ph) + 0.35 * math.sin(2 * ph) + 0.16 * math.sin(3 * ph) + 0.07 * math.sin(4 * ph);
        out[start + i] = v * env * 0.22;
      }
    }
    return wavFromPcm16(pcm16FromFloat(out), _sr);
  }

  /// A plucked, strummed chord. Low notes first.
  static Uint8List chordWav(List<int> midis, {double seconds = 1.9}) {
    if (midis.isEmpty) return wavFromPcm16(Int16List(0), _sr);
    final sorted = [...midis]..sort();
    final n = (seconds * _sr).round();
    final out = Float64List(n);
    const strumSec = 0.045;
    const harmonics = [1.0, 0.55, 0.32, 0.2, 0.12, 0.07];
    for (var k = 0; k < sorted.length; k++) {
      final f = midiToHz(sorted[k]).toDouble();
      final start = (k * strumSec * _sr).round();
      final pan = 0.9 - 0.03 * k;
      for (var i = start; i < n; i++) {
        final t = (i - start) / _sr;
        final decay = math.exp(-t * (1.5 + 0.22 * k));
        var v = 0.0;
        for (var h = 0; h < harmonics.length; h++) {
          final ff = f * (h + 1);
          if (ff > 6000) break;
          v += harmonics[h] * math.sin(2 * math.pi * ff * t) * math.exp(-t * (0.8 + 1.1 * h));
        }
        out[i] += v * decay * 0.085 * pan;
      }
    }
    final fade = (0.08 * _sr).round();
    for (var i = n - fade; i < n; i++) {
      out[i] *= (n - i) / fade;
    }
    var peak = 0.0;
    for (final v in out) {
      if (v.abs() > peak) peak = v.abs();
    }
    final gain = peak > 0.9 ? 0.9 / peak : 1.0;
    return wavFromPcm16(pcm16FromFloat(out, gain: gain), _sr);
  }
}
