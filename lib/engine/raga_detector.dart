import 'dart:math' as math;

import '../domain/music.dart';
import '../domain/raga.dart';
import '../domain/raga_repository.dart';
import 'pitch.dart';
import 'raga_model.dart';

/// Raw tonic-relative usage histograms (weighted by pitch-tracker confidence).
class RagaFeatures {
  RagaFeatures({
    required this.asc,
    required this.desc,
    required this.scale,
    required this.totalWeight,
    required this.voicedFrames,
    required this.tonicPc,
  });

  final List<double> asc; // 13
  final List<double> desc; // 13
  final List<double> scale; // 12
  final double totalWeight;
  final int voicedFrames;
  final int tonicPc;

  /// The 76 numbers the on-device model reads: L1-normalised distributions
  /// followed by peak-normalised "how clearly present" views of each.
  List<double> get modelInput {
    final out = <double>[];
    for (final v in [asc, desc, scale]) {
      final sum = v.fold<double>(0, (a, b) => a + b);
      out.addAll(sum > 0 ? v.map((x) => x / sum) : List<double>.filled(v.length, 1 / v.length));
    }
    final peaks = <List<double>>[];
    for (final v in [asc, desc, scale]) {
      final peak = v.fold<double>(0, math.max);
      final p = peak > 0 ? [for (final x in v) x / peak] : List<double>.filled(v.length, 0);
      peaks.add(p);
      out.addAll(p);
    }
    // Two binarised presence views (thresholds 0.30 and 0.60).
    for (final th in const [0.30, 0.60]) {
      for (final p in peaks) {
        out.addAll([for (final x in p) x >= th ? 1.0 : 0.0]);
      }
    }
    return out;
  }

  List<double> get ascDisplay => _peakNorm(asc);
  List<double> get descDisplay => _peakNorm(desc);

  static List<double> _peakNorm(List<double> v) {
    final peak = v.fold<double>(0, math.max);
    return peak > 0 ? [for (final x in v) x / peak] : List<double>.filled(v.length, 0);
  }
}

class RagaScore {
  const RagaScore({required this.raga, required this.probability});
  final Raga raga;
  final double probability;
}

/// Result of a detection pass over the frames heard so far.
class RagaDetection {
  RagaDetection({
    required this.top,
    required this.tonicPc,
    required this.ascDisplay,
    required this.descDisplay,
    required this.features,
  });

  /// Up to five candidates, highest probability first.
  final List<RagaScore> top;

  /// Detected Sa as a pitch class 0..11.
  final int tonicPc;
  final List<double> ascDisplay;
  final List<double> descDisplay;
  final RagaFeatures features;

  RagaScore? get best => top.isEmpty ? null : top.first;
  bool get hasEnoughAudio => top.isNotEmpty;
}

/// Turns pitch frames into raga probabilities on the device.
class RagaDetector {
  RagaDetector({required this.model, required this.catalog});

  final RagaModel model;
  final RagaRepository catalog;

  /// Minimum voiced frames / total weight before a detection is trusted.
  static const int minVoicedFrames = 6;
  static const double minTotalWeight = 0.8;

  static double _cents(double hz) => 1200 * (math.log(hz / 440.0) / math.ln2) + 6900; // MIDI 69 = A4

  RagaFeatures featuresFor(List<PitchFrame> frames, int tonicPc) {
    final asc = List<double>.filled(13, 0);
    final desc = List<double>.filled(13, 0);
    final scale = List<double>.filled(12, 0);
    final tonicCents = 6900.0 + (60 + tonicPc - 69) * 100.0;
    var total = 0.0;
    var voiced = 0;
    var lastDir = 1;
    var lastVoicedTime = -10.0;

    // Pre-compute voiced pitches in cents for slope estimation.
    final n = frames.length;
    final cents = List<double?>.filled(n, null);
    for (var i = 0; i < n; i++) {
      final f = frames[i];
      if (f.hz != null) cents[i] = _cents(f.hz!);
    }

    for (var i = 0; i < n; i++) {
      final f = frames[i];
      final c = cents[i];
      if (c == null) continue;
      voiced++;
      if (f.timeSec - lastVoicedTime > 0.35) lastDir = 1;
      lastVoicedTime = f.timeSec;

      var dir = 0;
      // Local slope across +/- 2 frames (about 80 ms) when the track is continuous.
      if (i >= 2 && i + 2 < n && cents[i - 2] != null && cents[i + 2] != null) {
        final gapA = f.timeSec - frames[i - 2].timeSec;
        final gapB = frames[i + 2].timeSec - f.timeSec;
        if (gapA <= 0.09 && gapB <= 0.09) {
          final d = cents[i + 2]! - cents[i - 2]!;
          if (d > 15) {
            dir = 1;
          } else if (d < -15) {
            dir = -1;
          }
        }
      }
      if (dir == 0) dir = lastDir;
      lastDir = dir;

      final rel = ((c - tonicCents) % 1200 + 1200) % 1200;
      final p = rel / 100.0;
      final pos = p >= 11.5 ? 12 : p.round() % 12;
      final pc = p.round() % 12;
      final w = f.confidence * (0.4 + 0.6 * math.min(1.0, f.rms / 0.05));
      if (dir > 0) {
        asc[pos] += w;
      } else {
        desc[pos] += w;
      }
      scale[pc] += w;
      total += w;
    }
    return RagaFeatures(
      asc: asc,
      desc: desc,
      scale: scale,
      totalWeight: total,
      voicedFrames: voiced,
      tonicPc: tonicPc,
    );
  }

  /// Heuristic tonic (Sa) finder: Sa is usually the most-used swara, phrases
  /// start and end on it, and it is the lowest steady note of the melody.
  TonicEstimate? estimateTonic(List<PitchFrame> frames) {
    double? firstCents;
    double? lastCents;
    double? lowestCents;
    var voiced = 0;
    for (final f in frames) {
      if (f.hz == null) continue;
      voiced++;
      final c = _cents(f.hz!);
      firstCents ??= c;
      lastCents = c;
      if (lowestCents == null || c < lowestCents) lowestCents = c;
    }
    if (firstCents == null || lastCents == null || lowestCents == null || voiced < minVoicedFrames) {
      return null;
    }
    double posOf(double cents, int tonicPc) {
      final rel = cents - (6900.0 + (60 + tonicPc - 69) * 100.0);
      final p = (((rel % 1200) + 1200) % 1200) / 100.0;
      return (p >= 11.5 ? 12 : p.round() % 12).toDouble();
    }

    TonicEstimate? best;
    for (var t = 0; t < 12; t++) {
      final feat = featuresFor(frames, t);
      if (feat.voicedFrames < minVoicedFrames || feat.totalWeight < minTotalWeight) continue;
      double sum(List<double> v) => v.fold<double>(0, (a, b) => a + b);
      final sumA = sum(feat.asc);
      final sumD = sum(feat.desc);
      final sumS = sum(feat.scale);
      if (sumA <= 0 || sumD <= 0 || sumS <= 0) continue;
      final saShare = feat.scale[0] / sumS;
      final edge = (feat.asc[0] / sumA + feat.asc[12] / sumA + feat.desc[0] / sumD + feat.desc[12] / sumD) / 4;
      final firstPos = posOf(firstCents, t);
      final lastPos = posOf(lastCents, t);
      final lowPos = posOf(lowestCents, t);
      var score = 2.6 * saShare + 1.4 * edge;
      if (firstPos == 0 || firstPos == 12) score += 0.5;
      if (lastPos == 0 || lastPos == 12) score += 0.6;
      if (lowPos == 0) score += 0.6;
      if (best == null || score > best.score) {
        best = TonicEstimate(pitchClass: t, score: score);
      }
    }
    return best;
  }

  /// Picks the tonic with [estimateTonic], then runs the on-device model for it.
  RagaDetection? detect(List<PitchFrame> frames) {
    final tonic = estimateTonic(frames);
    if (tonic == null) return null;
    final feat = featuresFor(frames, tonic.pitchClass);
    if (feat.voicedFrames < minVoicedFrames || feat.totalWeight < minTotalWeight) return null;
    final probs = model.predict(feat.modelInput);
    final order = List<int>.generate(probs.length, (i) => i)..sort((a, b) => probs[b].compareTo(probs[a]));
    final top = <RagaScore>[];
    for (final idx in order) {
      final raga = catalog.byId(model.classes[idx]);
      if (raga == null) continue;
      top.add(RagaScore(raga: raga, probability: probs[idx]));
      if (top.length == 5) break;
    }
    if (top.isEmpty) return null;
    return RagaDetection(
      top: top,
      tonicPc: tonic.pitchClass,
      ascDisplay: feat.ascDisplay,
      descDisplay: feat.descDisplay,
      features: feat,
    );
  }
}

class TonicEstimate {
  const TonicEstimate({required this.pitchClass, required this.score});
  final int pitchClass;
  final double score;
}

/// One "raga heard so far" marker for the waveform's colour segments.
class TimelinePoint {
  const TimelinePoint({required this.timeSec, required this.ragaId});
  final double timeSec;
  final String ragaId;
}

/// Note helper used by UI screens that show the detected tonic.
String tonicNoteName(int tonicPc) => noteName(tonicPc);
