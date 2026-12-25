import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/music.dart';
import '../domain/raga.dart';
import '../domain/swara.dart';

/// Renders a short monophonic phrase in a raga: a flute-like voice sings the
/// arohana, the avarohana, then a second pass. Used by "Try a demo" and tests.
class RagaDemoSynth {
  const RagaDemoSynth._();

  /// Semitone offsets (0 = Sa, 12 = upper Sa) of a line, in singing direction.
  static List<int> lineOffsets(List<Swara> line, {required bool ascending}) {
    final out = <int>[];
    for (var i = 0; i < line.length; i++) {
      final s = line[i];
      if (s == Swara.sUpper) {
        out.add(12);
      } else if (s == Swara.s) {
        out.add(ascending ? (i == 0 ? 0 : 12) : (i == 0 ? 12 : 0));
      } else {
        out.add(s.semitone);
      }
    }
    return out;
  }

  /// MIDI notes for a line in the given key, e.g. for playing arohana/avarohana.
  static List<int> lineMidis(List<Swara> line, int tonicPc, {required bool ascending}) {
    final base = 60 + tonicPc;
    final offs = lineOffsets(line, ascending: ascending);
    return [for (final o in offs) base + o];
  }

  /// A performance-like note plan: (semitone offset, duration in seconds).
  static List<(int, double)> phrasePlan(Raga raga, {double speed = 1.0}) {
    final aro = lineOffsets(raga.arohana, ascending: true);
    final ava = lineOffsets(raga.avarohana, ascending: false);
    final plan = <(int, double)>[];
    void addLine(List<int> line, {double dur = 0.30, bool skipEveryThird = false}) {
      var kept = 0;
      for (var i = 0; i < line.length; i++) {
        if (skipEveryThird && i > 0 && i < line.length - 1 && i % 3 == 0) continue;
        // longer notes on Sa, Panchamam and the phrase end
        final isAnchor = line[i] == 0 || line[i] == 12 || line[i] == 7;
        final d = (isAnchor ? dur * 1.35 : dur) / speed;
        plan.add((line[i], d));
        kept++;
      }
      if (kept == 0) return;
    }

    addLine(aro);
    addLine(ava);
    addLine(aro, dur: 0.26, skipEveryThird: true);
    addLine(ava, dur: 0.26, skipEveryThird: true);
    return plan;
  }

  /// Synthesises a 16 kHz mono PCM16 phrase for [raga] in the key [tonicPc].
  static Int16List synthesizePcm16(
    Raga raga,
    int tonicPc, {
    int sampleRate = 16000,
    double speed = 1.0,
    int seed = 11,
    bool withVibrato = true,
  }) {
    final plan = phrasePlan(raga, speed: speed);
    final base = 60 + tonicPc;
    final rnd = math.Random(seed);
    final out = <double>[];
    const harmonics = [1.0, 0.48, 0.22, 0.10, 0.05];
    const amp = 0.52;
    var phase = 0.0;
    var prevFreq = midiToHz(base + plan.first.$1);
    final gap = (0.025 / speed * sampleRate).round();

    for (final (offset, dur) in plan) {
      final target = midiToHz(base + offset);
      final n = (dur * sampleRate).round();
      final glideN = (0.05 * sampleRate).round();
      final attackN = (0.028 * sampleRate).round();
      final releaseN = (0.055 * sampleRate).round();
      final vibRampN = (0.14 * sampleRate).round();
      for (var i = 0; i < n; i++) {
        final t = i / sampleRate;
        // portamento glide in log-frequency
        var g = i >= glideN ? 1.0 : i / glideN;
        g = g * g * (3 - 2 * g);
        final baseFreq = prevFreq * math.pow(target / prevFreq, g).toDouble();
        // gentle gamaka-like vibrato, fading in after the attack
        var vib = 0.0;
        if (withVibrato) {
          final ramp = i >= vibRampN ? 1.0 : i / vibRampN;
          vib = 0.16 * ramp * math.sin(2 * math.pi * 5.4 * t + rnd.nextDouble() * 0.01);
        }
        final f = baseFreq * math.pow(2, vib / 12).toDouble();
        phase += 2 * math.pi * f / sampleRate;
        var env = 1.0;
        if (i < attackN) {
          env = i / attackN;
        } else if (i < attackN + (0.08 * sampleRate)) {
          final k = (i - attackN) / (0.08 * sampleRate);
          env = 1.0 - 0.18 * k;
        }
        if (i > n - releaseN) {
          env *= (n - i) / releaseN;
        }
        var v = 0.0;
        for (var h = 0; h < harmonics.length; h++) {
          v += harmonics[h] * math.sin((h + 1) * phase);
        }
        // tiny breath noise
        v += (rnd.nextDouble() * 2 - 1) * 0.006;
        out.add(v * env * amp * 0.6);
      }
      // keep phase continuous but reset to the nominal fundamental to avoid drift
      phase = phase % (2 * math.pi);
      prevFreq = target;
      for (var i = 0; i < gap; i++) {
        out.add(0);
      }
    }
    // normalise to a comfortable level
    var peak = 0.0;
    for (final v in out) {
      if (v.abs() > peak) peak = v.abs();
    }
    final gain = peak > 0 ? 0.85 / peak : 1.0;
    final pcm = Int16List(out.length);
    for (var i = 0; i < out.length; i++) {
      var v = out[i] * gain;
      if (v > 0.98) v = 0.98;
      if (v < -0.98) v = -0.98;
      pcm[i] = (v * 32767).round();
    }
    return pcm;
  }
}
