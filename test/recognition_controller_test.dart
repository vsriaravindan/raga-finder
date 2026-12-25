import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:raga_lens/engine/demo_synth.dart';
import 'package:raga_lens/services/mic_source.dart';
import 'package:raga_lens/state/recognition_controller.dart';

import 'helpers.dart';

class FakeMicSource implements MicSource {
  FakeMicSource({this.granted = true});

  bool granted;
  final StreamController<Int16List> _controller = StreamController<Int16List>(sync: true);
  int stopCount = 0;
  int startCount = 0;

  void emit(Int16List chunk) => _controller.add(chunk);

  void failStream(Object error) => _controller.addError(error);

  @override
  Future<bool> hasPermission() async => granted;

  @override
  Future<Stream<Int16List>> start() async {
    startCount++;
    return _controller.stream;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    // A single-subscription StreamController's close() future only completes
    // once a listener consumes the done event, so only await it if needed.
    if (_controller.hasListener) {
      await _controller.close();
    } else {
      unawaited(_controller.close());
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeMicSource mic;
  late RecognitionController controller;

  setUp(() {
    mic = FakeMicSource();
    controller = RecognitionController(detector: testDetector(), mic: mic);
  });

  tearDown(() async {
    controller.dispose();
    await mic.dispose();
  });

  void feedKalyani({int keyPc = 2}) {
    final repo = testRepository();
    final pcm = RagaDemoSynth.synthesizePcm16(repo.byId('kalyani')!, keyPc);
    const chunk = 3200;
    for (var off = 0; off < pcm.length; off += chunk) {
      final end = off + chunk > pcm.length ? pcm.length : off + chunk;
      mic.emit(Int16List.sublistView(pcm, off, end));
    }
    return;
  }

  group('RecognitionController', () {
    test('should start idle with no result', () {
      expect(controller.phase, RecognitionPhase.idle);
      expect(controller.live, isNull);
      expect(controller.outcome, isNull);
      expect(controller.errorMessage, isNull);
    });

    test('should analyse the demo phrase end to end', () async {
      final phases = <RecognitionPhase>[];
      controller.addListener(() => phases.add(controller.phase));
      await controller.runDemo();
      expect(controller.phase, RecognitionPhase.done);
      expect(phases.first, RecognitionPhase.analyzing);
      final out = controller.outcome!;
      expect(out.raga.id, 'kalyani');
      expect(out.detection.tonicPc, 2);
      expect(out.durationSec, greaterThan(6));
      expect(out.sampleRate, 16000);
      expect(out.pcm.length, (out.durationSec * 16000).round());
      expect(out.waveform.length, greaterThan(100));
      expect(out.timeline.length, greaterThanOrEqualTo(3));
      expect(out.detection.top.length, 5);
      expect(out.detection.ascDisplay.length, 13);
      expect(out.detection.descDisplay.length, 13);
      expect(controller.live, isNotNull);

      final segs = out.segments(testRepository());
      expect(segs, isNotEmpty);
      expect(segs.first.fromSec, 0);
      expect(segs.last.toSec, closeTo(out.durationSec, 0.001));
      for (var i = 0; i < segs.length; i++) {
        expect(segs[i].toSec, greaterThan(segs[i].fromSec));
        if (i > 0) {
          expect(segs[i].fromSec, closeTo(segs[i - 1].toSec, 0.001));
          expect(segs[i].raga.id, isNot(segs[i - 1].raga.id), reason: 'adjacent segments are merged');
        }
      }
    });

    test('should run the demo in another raga and key when asked', () async {
      final repo = testRepository();
      await controller.runDemo(raga: repo.byId('mohanam')!, keyPc: 7);
      expect(controller.phase, RecognitionPhase.done);
      expect(controller.outcome!.raga.id, 'mohanam');
      expect(controller.outcome!.detection.tonicPc, 7);
    });

    test('should listen to microphone chunks, update live, then analyse', () async {
      await controller.startListening();
      expect(controller.phase, RecognitionPhase.listening);
      expect(mic.startCount, 1);
      feedKalyani();
      expect(controller.phase, RecognitionPhase.listening);
      expect(controller.live, isNotNull, reason: 'live snapshots update while listening');
      expect(controller.live!.top.first.raga.id, 'kalyani');
      expect(controller.liveDurationSec, greaterThan(0.45));
      await controller.stopAndAnalyze();
      expect(controller.phase, RecognitionPhase.done);
      expect(mic.stopCount, greaterThanOrEqualTo(1));
      expect(controller.outcome!.raga.id, 'kalyani');
      expect(controller.outcome!.detection.tonicPc, 2);
    });

    test('should auto-analyse once the demo-length stream fills the session', () async {
      await controller.startListening();
      // Feed 30+ seconds of the phrase: the session caps at 30 s and stops itself.
      final repo = testRepository();
      final pcm = RagaDemoSynth.synthesizePcm16(repo.byId('kalyani')!, 2);
      for (var rep = 0; rep < 4; rep++) {
        for (var off = 0; off < pcm.length; off += 3200) {
          final end = off + 3200 > pcm.length ? pcm.length : off + 3200;
          mic.emit(Int16List.sublistView(pcm, off, end));
          if (controller.phase != RecognitionPhase.listening) break;
        }
        if (controller.phase != RecognitionPhase.listening) break;
      }
      // finalisation is async (stop + finish)
      for (var i = 0; i < 20 && controller.phase != RecognitionPhase.done; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(controller.phase, RecognitionPhase.done);
      expect(controller.outcome!.durationSec, closeTo(30, 0.2));
      expect(controller.outcome!.raga.id, 'kalyani');
    });

    test('should explain a refused microphone permission and stay usable', () async {
      mic.granted = false;
      await controller.startListening();
      expect(controller.phase, RecognitionPhase.error);
      expect(controller.errorMessage, contains('Microphone access is off'));
      expect(mic.startCount, 0);
      // the demo still works afterwards
      await controller.runDemo();
      expect(controller.phase, RecognitionPhase.done);
    });

    test('should report an error when no microphone exists', () async {
      final c = RecognitionController(detector: testDetector());
      addTearDown(c.dispose);
      await c.startListening();
      expect(c.phase, RecognitionPhase.error);
      expect(c.errorMessage, contains('No microphone'));
    });

    test('should report an error when the microphone stream fails', () async {
      await controller.startListening();
      mic.failStream(StateError('boom'));
      await Future<void>.delayed(Duration.zero);
      expect(controller.phase, RecognitionPhase.error);
      expect(controller.errorMessage, contains('microphone stopped'));
    });

    test('should report a friendly error when nothing melodic was heard', () async {
      await controller.startListening();
      mic.emit(Int16List(16000)); // one second of silence
      await controller.stopAndAnalyze();
      expect(controller.phase, RecognitionPhase.error);
      expect(controller.errorMessage, contains('could not hear a clear melody'));
      expect(controller.outcome, isNull);
    });

    test('should reset back to idle from a result and cancel a live listen', () async {
      await controller.runDemo();
      expect(controller.phase, RecognitionPhase.done);
      controller.reset();
      expect(controller.phase, RecognitionPhase.idle);
      expect(controller.outcome, isNull);
      expect(controller.live, isNull);
      expect(controller.liveDurationSec, 0);

      await controller.startListening();
      expect(controller.phase, RecognitionPhase.listening);
      controller.cancel();
      expect(controller.phase, RecognitionPhase.idle);
      expect(mic.stopCount, greaterThanOrEqualTo(1));
    });

    test('should ignore chunks that arrive after cancellation', () async {
      await controller.startListening();
      controller.cancel();
      mic.emit(Int16List.fromList(List.generate(3200, (i) => (i % 200) - 100)));
      expect(controller.phase, RecognitionPhase.idle);
      expect(controller.live, isNull);
    });
  });
}
