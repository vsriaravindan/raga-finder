import 'dart:math' as math;
import 'dart:typed_data';

import 'pitch.dart';
import 'raga_detector.dart';

/// Incremental listening session: feed it 16 kHz mono PCM16 chunks and it
/// keeps the pitch track, waveform envelope, timeline and latest detection.
class RagaSession {
  RagaSession({
    required this.detector,
    this.sampleRate = 16000,
    this.maxSeconds = 30,
    this.timelineIntervalSec = 1.6,
  })  : _tracker = YinPitchTracker(sampleRate: sampleRate, frameLength: 1024, hop: 256),
        _waveBinSamples = sampleRate ~/ 24,
        _pcm = Int16List(maxSeconds * sampleRate);

  final RagaDetector detector;
  final int sampleRate;
  final int maxSeconds;
  final double timelineIntervalSec;
  final YinPitchTracker _tracker;
  final int _waveBinSamples;

  final List<double> _buf = <double>[];
  final Int16List _pcm;
  int _totalSamples = 0;
  int _bufStart = 0; // absolute sample index of _buf[0]
  int _nextFrameStart = 0;

  double _waveSumSq = 0;
  int _waveCount = 0;
  int _waveBinCount = 0;

  double _nextTimelineAt = 1.6;
  RagaDetection? _lastDetection;

  /// Pitch frames analysed so far, in time order.
  final List<PitchFrame> frames = <PitchFrame>[];

  /// RMS envelope, 24 values per second.
  final List<double> waveform = <double>[];

  /// "Raga heard so far" at each timeline marker.
  final List<TimelinePoint> timeline = <TimelinePoint>[];

  double get durationSec => _totalSamples / sampleRate;
  bool get isFull => _totalSamples >= maxSeconds * sampleRate;
  int get sampleCount => _totalSamples;
  RagaDetection? get lastDetection => _lastDetection;

  /// A copy of everything heard so far (16 kHz mono PCM16).
  Int16List get pcm16Copy => Int16List.sublistView(_pcm, 0, _totalSamples).sublist(0);

  void reset() {
    _buf.clear();
    _totalSamples = 0;
    _bufStart = 0;
    _nextFrameStart = 0;
    _waveSumSq = 0;
    _waveCount = 0;
    _waveBinCount = 0;
    _nextTimelineAt = timelineIntervalSec;
    _lastDetection = null;
    frames.clear();
    waveform.clear();
    timeline.clear();
  }

  /// Feed a chunk of PCM16 samples (mono, [sampleRate]). Returns true when
  /// the session has reached its recording limit.
  bool addPcm16(Int16List chunk) {
    final remaining = maxSeconds * sampleRate - _totalSamples;
    if (remaining <= 0) return true;
    final n = chunk.length < remaining ? chunk.length : remaining;
    for (var i = 0; i < n; i++) {
      final raw = chunk[i];
      _pcm[_totalSamples + i] = raw;
      final v = raw / 32768.0;
      _buf.add(v);
      _waveSumSq += v * v;
      _waveCount++;
      _waveBinCount++;
      if (_waveBinCount >= _waveBinSamples) {
        waveform.add(math.sqrt(_waveSumSq / _waveCount));
        _waveSumSq = 0;
        _waveCount = 0;
        _waveBinCount = 0;
      }
    }
    _totalSamples += n;

    const frameLen = 1024;
    const hop = 256;
    while (_nextFrameStart + frameLen <= _bufStart + _buf.length) {
      final off = _nextFrameStart - _bufStart;
      final frame = Float64List(frameLen);
      for (var i = 0; i < frameLen; i++) {
        frame[i] = _buf[off + i];
      }
      frames.add(_tracker.analyse(frame, _nextFrameStart / sampleRate));
      _nextFrameStart += hop;
    }
    final drop = _nextFrameStart - _bufStart;
    if (drop > 0) {
      final d = drop > _buf.length ? _buf.length : drop;
      _buf.removeRange(0, d);
      _bufStart += d;
    }

    // Record "raga heard so far" markers as the recording grows.
    while (durationSec >= _nextTimelineAt && frames.length > 12) {
      final det = detectNow();
      if (det?.best != null) {
        timeline.add(TimelinePoint(timeSec: math.min(_nextTimelineAt, durationSec), ragaId: det!.best!.raga.id));
      }
      _nextTimelineAt += timelineIntervalSec;
    }
    return isFull;
  }

  /// Run the detector over every frame heard so far.
  RagaDetection? detectNow() {
    _lastDetection = detector.detect(frames);
    return _lastDetection;
  }
}
