import 'dart:math' as math;
import 'dart:typed_data';

import 'fft.dart';

/// One analysed audio frame.
class PitchFrame {
  const PitchFrame({required this.timeSec, required this.hz, required this.confidence, required this.rms});

  final double timeSec;

  /// Fundamental frequency in Hz, or null for an unvoiced / silent frame.
  final double? hz;

  /// YIN periodicity confidence (0..1); 0 for unvoiced frames.
  final double confidence;
  final double rms;

  bool get voiced => hz != null;
}

/// YIN pitch tracker tuned for a monophonic voice or melodic instrument.
class YinPitchTracker {
  YinPitchTracker({
    this.sampleRate = 16000,
    this.frameLength = 1024,
    this.hop = 256,
    this.fMin = 70.0,
    this.fMax = 1000.0,
    this.rmsThreshold = 0.006,
    this.yinThreshold = 0.15,
  })  : tauMin = (sampleRate / fMax).floor().clamp(2, frameLength ~/ 4).toInt(),
        tauMax = (sampleRate / fMin).ceil().clamp(4, frameLength ~/ 2).toInt(),
        window = frameLength - (sampleRate / fMin).ceil().clamp(4, frameLength ~/ 2).toInt();

  final int sampleRate;
  final int frameLength;
  final int hop;
  final double fMin;
  final double fMax;
  final double rmsThreshold;
  final double yinThreshold;
  final int tauMin;
  final int tauMax;
  final int window;

  /// Analyse one frame of [frameLength] samples (values in -1..1).
  PitchFrame analyse(Float64List frame, double timeSec) {
    var mean = 0.0;
    for (var i = 0; i < frameLength; i++) {
      mean += frame[i];
    }
    mean /= frameLength;
    final x = Float64List(frameLength);
    var energy = 0.0;
    for (var i = 0; i < frameLength; i++) {
      final v = frame[i] - mean;
      x[i] = v;
      energy += v * v;
    }
    final rms = math.sqrt(energy / frameLength);
    if (rms < rmsThreshold) {
      return PitchFrame(timeSec: timeSec, hz: null, confidence: 0, rms: rms);
    }

    // Prefix sums of squares for the sliding window energies.
    final prefix = Float64List(frameLength + 1);
    for (var i = 0; i < frameLength; i++) {
      prefix[i + 1] = prefix[i] + x[i] * x[i];
    }
    final r0 = prefix[window];
    // Autocorrelation of the whole frame, then subtract the tail terms so each
    // lag sums exactly the same `window` samples as the energy term.
    final r = autocorrelation(x, tauMax);

    final diff = Float64List(tauMax + 1);
    for (var tau = 1; tau <= tauMax; tau++) {
      var rTau = r[tau];
      for (var j = window; j + tau < frameLength; j++) {
        rTau -= x[j] * x[j + tau];
      }
      final eTau = prefix[tau + window] - prefix[tau];
      diff[tau] = r0 + eTau - 2 * rTau;
      if (diff[tau] < 0) diff[tau] = 0;
    }
    // Cumulative mean normalised difference.
    final cmnd = Float64List(tauMax + 1);
    cmnd[0] = 1;
    var running = 0.0;
    for (var tau = 1; tau <= tauMax; tau++) {
      running += diff[tau];
      cmnd[tau] = running <= 0 ? 1 : diff[tau] * tau / running;
    }

    int? bestTau;
    // First local minimum below the threshold (avoids picking a sub-octave).
    for (var tau = tauMin; tau <= tauMax; tau++) {
      final v = cmnd[tau];
      if (v < yinThreshold) {
        final prev = tau > 0 ? cmnd[tau - 1] : 1.0;
        final next = tau < tauMax ? cmnd[tau + 1] : 1.0;
        if (v <= prev && v <= next) {
          bestTau = tau;
          break;
        }
      }
    }
    // Otherwise the global minimum, if it is periodic enough.
    if (bestTau == null) {
      var minV = 1.0;
      var minTau = -1;
      for (var tau = tauMin; tau <= tauMax; tau++) {
        if (cmnd[tau] < minV) {
          minV = cmnd[tau];
          minTau = tau;
        }
      }
      if (minTau > 0 && minV < 0.32) bestTau = minTau;
    }
    if (bestTau == null) {
      return PitchFrame(timeSec: timeSec, hz: null, confidence: 0, rms: rms);
    }

    // Parabolic interpolation for sub-sample precision.
    var refined = bestTau.toDouble();
    if (bestTau > 1 && bestTau < tauMax) {
      final a = cmnd[bestTau - 1];
      final b = cmnd[bestTau];
      final c = cmnd[bestTau + 1];
      final denom = a - 2 * b + c;
      if (denom.abs() > 1e-12) {
        final delta = 0.5 * (a - c) / denom;
        if (delta.abs() <= 1) refined = bestTau + delta;
      }
    }
    final hz = sampleRate / refined;
    if (hz < fMin || hz > fMax) {
      return PitchFrame(timeSec: timeSec, hz: null, confidence: 0, rms: rms);
    }
    final conf = (1.0 - cmnd[bestTau]).clamp(0.0, 1.0);
    return PitchFrame(timeSec: timeSec, hz: hz, confidence: conf, rms: rms);
  }
}
