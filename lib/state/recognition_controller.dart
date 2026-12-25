import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../domain/raga.dart';
import '../domain/raga_repository.dart';
import '../engine/demo_synth.dart';
import '../engine/raga_detector.dart';
import '../engine/raga_session.dart';
import '../services/mic_source.dart';

enum RecognitionPhase { idle, listening, analyzing, done, error }

/// A stretch of the recording that sounds like one raga.
class RagaSegment {
  const RagaSegment({required this.fromSec, required this.toSec, required this.raga});
  final double fromSec;
  final double toSec;
  final Raga raga;
}

/// Everything the analysis screen needs after a listening pass.
class RecognitionOutcome {
  RecognitionOutcome({
    required this.detection,
    required this.pcm,
    required this.timeline,
    required this.waveform,
    required this.durationSec,
    required this.sampleRate,
  });

  final RagaDetection detection;
  final Int16List pcm;
  final List<TimelinePoint> timeline;

  /// RMS envelope, 24 values per second.
  final List<double> waveform;
  final double durationSec;
  final int sampleRate;

  Raga get raga => detection.best!.raga;

  /// "Raga heard so far" windows for colouring the waveform.
  List<RagaSegment> segments(RagaRepository repo) {
    final finalRaga = raga;
    final marks = <TimelinePoint>[...timeline];
    if (marks.isEmpty || durationSec - marks.last.timeSec > 0.4) {
      marks.add(TimelinePoint(timeSec: durationSec, ragaId: finalRaga.id));
    } else {
      marks[marks.length - 1] = TimelinePoint(timeSec: marks.last.timeSec, ragaId: finalRaga.id);
    }
    final out = <RagaSegment>[];
    var prev = 0.0;
    for (final m in marks) {
      final r = repo.byId(m.ragaId) ?? finalRaga;
      final to = m.timeSec.clamp(0.0, durationSec).toDouble();
      if (to > prev + 0.01) {
        if (out.isNotEmpty && out.last.raga.id == r.id) {
          out[out.length - 1] = RagaSegment(fromSec: out.last.fromSec, toSec: to, raga: r);
        } else {
          out.add(RagaSegment(fromSec: prev, toSec: to, raga: r));
        }
        prev = to;
      }
    }
    if (prev < durationSec - 0.01) {
      if (out.isNotEmpty && out.last.raga.id == finalRaga.id) {
        out[out.length - 1] = RagaSegment(fromSec: out.last.fromSec, toSec: durationSec, raga: finalRaga);
      } else {
        out.add(RagaSegment(fromSec: prev, toSec: durationSec, raga: finalRaga));
      }
    }
    return out;
  }
}

/// Drives the Listen screen: microphone capture or the demo phrase, live
/// snapshots while listening, and the final analysis.
class RecognitionController extends ChangeNotifier {
  RecognitionController({required this.detector, this.mic});

  final RagaDetector detector;
  final MicSource? mic;

  static const String demoRagaId = 'kalyani';
  static const int demoKeyPc = 2; // D

  RecognitionPhase phase = RecognitionPhase.idle;
  String? errorMessage;
  RagaDetection? live;
  double liveDurationSec = 0;
  RecognitionOutcome? outcome;

  RagaSession? _session;
  StreamSubscription<Int16List>? _sub;
  double _lastLiveAt = 0;
  int _tick = 0;

  bool get isListening => phase == RecognitionPhase.listening;

  RagaSession _newSession() => RagaSession(detector: detector, sampleRate: 16000, maxSeconds: 30);

  Future<void> startListening() async {
    final tick = ++_tick;
    await _stopMic();
    if (tick != _tick) return;
    final m = mic;
    if (m == null) {
      _fail('No microphone is available on this device.');
      return;
    }
    phase = RecognitionPhase.listening;
    errorMessage = null;
    live = null;
    outcome = null;
    liveDurationSec = 0;
    _startSession();
    notifyListeners();

    final granted = await m.hasPermission();
    if (tick != _tick || phase != RecognitionPhase.listening) return;
    if (!granted) {
      phase = RecognitionPhase.error;
      errorMessage = 'Microphone access is off. Allow it in Settings, or try a demo.';
      notifyListeners();
      return;
    }
    try {
      final stream = await m.start();
      if (tick != _tick || phase != RecognitionPhase.listening) return;
      _sub = stream.listen(_onChunk, onError: (Object e) {
        if (phase == RecognitionPhase.listening) {
          _fail('The microphone stopped unexpectedly. Try again.');
        }
      }, cancelOnError: true);
    } catch (_) {
      if (phase == RecognitionPhase.listening) {
        _fail('Could not start listening. Close other audio apps and try again.');
      }
    }
  }

  void _startSession() {
    _session = _newSession();
    _lastLiveAt = 0;
  }

  void _onChunk(Int16List chunk) {
    final s = _session;
    if (s == null || phase != RecognitionPhase.listening) return;
    final full = s.addPcm16(chunk);
    liveDurationSec = s.durationSec;
    if (s.durationSec - _lastLiveAt >= 0.45) {
      _lastLiveAt = s.durationSec;
      live = s.detectNow();
      notifyListeners();
    }
    if (full) {
      unawaited(stopAndAnalyze());
    }
  }

  /// Stops the microphone and turns what was heard into the analysis result.
  Future<void> stopAndAnalyze() async {
    if (phase != RecognitionPhase.listening) return;
    await _stopMic();
    phase = RecognitionPhase.analyzing;
    notifyListeners();
    await _finish();
  }

  /// Runs the built-in phrase (Kalyani in D by default) through the real
  /// recognition pipeline — no microphone needed.
  Future<void> runDemo({Raga? raga, int? keyPc}) async {
    unawaited(_stopMic());
    final tick = ++_tick;
    final target = raga ?? detector.catalog.byId(demoRagaId) ?? detector.catalog.all.first;
    final pc = keyPc ?? demoKeyPc;
    phase = RecognitionPhase.analyzing;
    errorMessage = null;
    live = null;
    outcome = null;
    notifyListeners();
    _startSession();
    final pcm = RagaDemoSynth.synthesizePcm16(target, pc);
    const chunk = 3200;
    for (var off = 0; off < pcm.length; off += chunk) {
      if (tick != _tick) return;
      final end = off + chunk > pcm.length ? pcm.length : off + chunk;
      _session!.addPcm16(Int16List.sublistView(pcm, off, end));
    }
    liveDurationSec = _session!.durationSec;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    if (tick != _tick) return;
    await _finish();
  }

  Future<void> _finish() async {
    final s = _session;
    if (s == null) return;
    final det = s.detectNow();
    if (det == null || det.best == null) {
      phase = RecognitionPhase.error;
      errorMessage = 'I could not hear a clear melody. Play or sing a little longer, or try the demo.';
      notifyListeners();
      return;
    }
    live = det;
    liveDurationSec = s.durationSec;
    outcome = RecognitionOutcome(
      detection: det,
      pcm: s.pcm16Copy,
      timeline: List<TimelinePoint>.of(s.timeline),
      waveform: List<double>.of(s.waveform),
      durationSec: s.durationSec,
      sampleRate: s.sampleRate,
    );
    phase = RecognitionPhase.done;
    notifyListeners();
  }

  /// Leaves the result and returns to the idle listening screen.
  void reset() {
    ++_tick;
    unawaited(_stopMic());
    _session = null;
    live = null;
    outcome = null;
    liveDurationSec = 0;
    errorMessage = null;
    phase = RecognitionPhase.idle;
    notifyListeners();
  }

  /// Cancels an in-flight listen and returns to idle.
  void cancel() => reset();

  void _fail(String message) {
    phase = RecognitionPhase.error;
    errorMessage = message;
    notifyListeners();
  }

  Future<void> _stopMic() async {
    final sub = _sub;
    _sub = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    try {
      await mic?.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    ++_tick;
    unawaited(_stopMic());
    super.dispose();
  }
}
