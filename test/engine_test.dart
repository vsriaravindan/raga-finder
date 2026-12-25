import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:raga_lens/domain/music.dart';
import 'package:raga_lens/engine/demo_synth.dart';
import 'package:raga_lens/engine/fft.dart';
import 'package:raga_lens/engine/pitch.dart';
import 'package:raga_lens/engine/raga_detector.dart';
import 'package:raga_lens/engine/raga_session.dart';
import 'package:raga_lens/engine/tone_synth.dart';
import 'package:raga_lens/engine/wav.dart';

import 'helpers.dart';

Float64List _tone(double hz, int n, {double sampleRate = 16000, double amp = 0.5}) {
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    out[i] = amp * (math.sin(2 * math.pi * hz * i / sampleRate) + 0.4 * math.sin(4 * math.pi * hz * i / sampleRate));
  }
  return out;
}

({RagaSession session, RagaDetection? detection}) _runSession(Int16List pcm, {int chunk = 3200}) {
  final repo = testRepository();
  final model = testModel();
  final detector = testDetector(repo, model);
  final session = RagaSession(detector: detector);
  for (var off = 0; off < pcm.length; off += chunk) {
    final end = off + chunk > pcm.length ? pcm.length : off + chunk;
    session.addPcm16(Int16List.sublistView(pcm, off, end));
  }
  final det = session.detectNow();
  return (session: session, detection: det);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FFT', () {
    test('should find the frequency of a pure sine in the spectrum', () {
      const n = 1024;
      const sr = 16000.0;
      const hz = 440.0;
      final re = Float64List(n);
      final im = Float64List(n);
      for (var i = 0; i < n; i++) {
        re[i] = math.sin(2 * math.pi * hz * i / sr);
      }
      fft(re, im, inverse: false);
      var peak = 0;
      var peakMag = 0.0;
      for (var i = 0; i < n ~/ 2; i++) {
        final mag = re[i] * re[i] + im[i] * im[i];
        if (mag > peakMag) {
          peakMag = mag;
          peak = i;
        }
      }
      expect(peak * sr / n, closeTo(hz, sr / n));
      // inverse round trip returns the input
      fft(re, im, inverse: true);
      expect(re[17], closeTo(math.sin(2 * math.pi * hz * 17 / sr), 1e-6));
    });

    test('should autocorrelate a periodic signal at its period', () {
      const sr = 16000.0;
      const hz = 200.0;
      final x = Float64List(400);
      for (var i = 0; i < x.length; i++) {
        x[i] = math.sin(2 * math.pi * hz * i / sr);
      }
      final r = autocorrelation(x, 140);
      expect(r[0], greaterThan(0));
      final lag = (sr / hz).round(); // 80 samples
      expect(r[lag], greaterThan(r[lag - 10]));
      expect(r[lag], greaterThan(r[lag + 10]));
      expect(r[lag] / r[0], greaterThan(0.6));
    });
  });

  group('YinPitchTracker', () {
    final tracker = YinPitchTracker();

    test('should track pure tones from 80 Hz to 900 Hz within 1 percent', () {
      for (final hz in [82.4, 110.0, 196.0, 293.66, 440.0, 659.25, 880.0]) {
        final frame = _tone(hz, 1024);
        final f = tracker.analyse(frame, 0);
        expect(f.voiced, isTrue, reason: '$hz Hz');
        expect(f.hz!, closeTo(hz, hz * 0.01), reason: '$hz Hz');
        expect(f.confidence, greaterThan(0.5));
        expect(f.rms, greaterThan(0.01));
      }
    });

    test('should reject silence and very quiet frames', () {
      final silent = tracker.analyse(Float64List(1024), 0);
      expect(silent.voiced, isFalse);
      expect(silent.rms, 0);
      final quiet = _tone(300, 1024, amp: 0.002);
      expect(tracker.analyse(quiet, 0).voiced, isFalse);
    });

    test('should ignore DC offset and track a sawtooth-like harmonic tone', () {
      final frame = Float64List(1024);
      for (var i = 0; i < 1024; i++) {
        var v = 0.4;
        for (var h = 1; h <= 6; h++) {
          v += 0.25 / h * math.sin(2 * math.pi * 220 * h * i / 16000);
        }
        frame[i] = v;
      }
      final f = tracker.analyse(frame, 0);
      expect(f.hz!, closeTo(220, 2.5));
    });
  });

  group('RagaDemoSynth', () {
    final repo = testRepository();

    test('should plan arohana, avarohana and two more passes', () {
      final kalyani = repo.byId('kalyani')!;
      final plan = RagaDemoSynth.phrasePlan(kalyani);
      expect(plan.length, greaterThan(20));
      expect(plan.first.$1, 0);
      expect(plan.map((e) => e.$1).toSet(), containsAll([0, 2, 4, 6, 7, 9, 11, 12]));
      expect(plan.any((e) => e.$2 > 0.35), isTrue, reason: 'anchors like Sa and Pa are held longer');
      final pcm = RagaDemoSynth.synthesizePcm16(kalyani, 2);
      expect(pcm.length, greaterThan(16000 * 6));
      expect(pcm.any((v) => v.abs() > 8000), isTrue);
    });

    test('should map lines to MIDI notes in the chosen key', () {
      final kalyani = repo.byId('kalyani')!;
      expect(RagaDemoSynth.lineMidis(kalyani.arohana, 2, ascending: true), [62, 64, 66, 68, 69, 71, 73, 74]);
      expect(RagaDemoSynth.lineMidis(kalyani.avarohana, 0, ascending: false), [72, 71, 69, 67, 66, 64, 62, 60]);
    });
  });

  group('RagaDetector & RagaSession', () {
    final repo = testRepository();
    final model = testModel();

    test('should load the 200-class model with all classes present in the catalogue', () {
      expect(model.classes.length, 200);
      expect(model.classNames.length, 200);
      expect(model.inputDim, 152);
      expect(model.classes.toSet().length, 200);
      for (final id in model.classes) {
        expect(repo.byId(id), isNotNull, reason: id);
      }
      expect(repo.recognizableFrom(model.classes).length, 200);
      final out = model.predict(List<double>.filled(152, 0.0));
      expect(out.length, 200);
      expect(out.fold<double>(0, (a, b) => a + b), closeTo(1.0, 1e-6));
    });

    test('should recognise Kalyani in D from a synthesised phrase', () {
      final kalyani = repo.byId('kalyani')!;
      final pcm = RagaDemoSynth.synthesizePcm16(kalyani, 2);
      final r = _runSession(pcm);
      final det = r.detection!;
      expect(det, isNotNull);
      expect(det.top.first.raga.id, 'kalyani');
      expect(det.tonicPc, 2);
      expect(det.top.first.probability, greaterThan(0.5));
      expect(det.top.length, 5);
      expect(det.ascDisplay.length, 13);
      expect(det.descDisplay.length, 13);
      // The upper Sa column should be strongly used while ascending.
      expect(det.ascDisplay[12], greaterThan(0.25));
      // No transcription of the model's confidence beyond 1.0.
      expect(det.top.map((s) => s.probability).reduce(math.max), lessThanOrEqualTo(1.0));
      // The session keeps the waveform envelope, timeline markers and PCM.
      expect(r.session.waveform.length, greaterThan(100));
      expect(r.session.timeline.length, greaterThanOrEqualTo(3));
      expect(r.session.pcm16Copy.length, pcm.length);
      expect(r.session.durationSec, closeTo(pcm.length / 16000, 0.01));
    });

    test('should recognise the same raga in other keys and identify Sa', () {
      final kalyani = repo.byId('kalyani')!;
      for (final keyPc in [0, 5, 7, 10]) {
        final pcm = RagaDemoSynth.synthesizePcm16(kalyani, keyPc, seed: 30 + keyPc);
        final det = _runSession(pcm).detection;
        expect(det, isNotNull, reason: 'key $keyPc');
        expect(det!.top.first.raga.id, 'kalyani', reason: 'key $keyPc');
        expect(det.tonicPc, keyPc, reason: 'key $keyPc');
      }
    });

    test('should recognise other clean ragas too', () {
      for (final id in ['nalinakanthi', 'hamsanadam', 'mohanam', 'todi', 'bhairavi']) {
        final raga = repo.byId(id)!;
        final pcm = RagaDemoSynth.synthesizePcm16(raga, 4, seed: 5);
        final det = _runSession(pcm).detection;
        expect(det, isNotNull, reason: id);
        expect(det!.top.first.raga.id, id, reason: '$id -> ${det.top.first.raga.id}');
      }
    });

    test('should return no detection for silence or a single short blip', () {
      final detector = testDetector(repo, model);
      final session = RagaSession(detector: detector);
      session.addPcm16(Int16List(16000)); // 1 s of silence
      expect(session.detectNow(), isNull);
      final blip = Int16List(800); // 50 ms tone, fewer than the required voiced frames
      final tone = _tone(293.66, 800);
      for (var i = 0; i < blip.length; i++) {
        blip[i] = (tone[i] * 20000).round();
      }
      session.addPcm16(blip);
      expect(session.detectNow(), isNull);
    });

    test('should stop accepting audio at the recording limit', () {
      final detector = testDetector(repo, model);
      final session = RagaSession(detector: detector, maxSeconds: 2);
      final chunk = Int16List(1600);
      var full = false;
      for (var i = 0; i < 30 && !full; i++) {
        full = session.addPcm16(chunk);
      }
      expect(full, isTrue);
      expect(session.isFull, isTrue);
      expect(session.durationSec, closeTo(2.0, 0.001));
      expect(session.pcm16Copy.length, 32000);
      session.reset();
      expect(session.durationSec, 0);
      expect(session.frames, isEmpty);
      expect(session.timeline, isEmpty);
    });

    test('should build 13-column directional usage and 12 pitch-class weights', () {
      final detector = testDetector(repo, model);
      final kalyani = repo.byId('kalyani')!;
      final pcm = RagaDemoSynth.synthesizePcm16(kalyani, 2, speed: 1.6);
      final tracker = YinPitchTracker();
      final frames = <PitchFrame>[];
      for (var off = 0; off + 1024 <= pcm.length; off += 256) {
        final fr = Float64List(1024);
        for (var k = 0; k < 1024; k++) {
          fr[k] = pcm[off + k] / 32768.0;
        }
        frames.add(tracker.analyse(fr, off / 16000));
      }
      final feat = detector.featuresFor(frames, 2);
      expect(feat.asc.length, 13);
      expect(feat.desc.length, 13);
      expect(feat.scale.length, 12);
      expect(feat.totalWeight, greaterThan(10));
      // Kalyani ascends through R2(2), G3(4), M2(6), P(7), D2(9), N3(11)
      final asc = feat.ascDisplay;
      for (final i in [0, 2, 4, 6, 7, 9, 11, 12]) {
        expect(asc[i], greaterThan(0.08), reason: 'asc column $i = ${asc[i]}');
      }
      // Wrong tonic: the strongest bins no longer sit on the swarasthanas of Kalyani.
      final wrong = detector.featuresFor(frames, 3).ascDisplay;
      expect(wrong[4], lessThan(asc[4]));
      // Input vector layout
      final input = feat.modelInput;
      expect(input.length, 152);
      expect(input.sublist(0, 13).fold<double>(0, (a, b) => a + b), closeTo(1.0, 1e-6));
      expect(input.sublist(13, 26).fold<double>(0, (a, b) => a + b), closeTo(1.0, 1e-6));
      expect(input.sublist(26, 38).fold<double>(0, (a, b) => a + b), closeTo(1.0, 1e-6));
      expect(input.sublist(76).every((v) => v == 0.0 || v == 1.0), isTrue);
    });

    test('should survive feeding audio in many small chunks', () {
      final kalyani = repo.byId('kalyani')!;
      final pcm = RagaDemoSynth.synthesizePcm16(kalyani, 2);
      final r = _runSession(pcm, chunk: 333);
      expect(r.detection, isNotNull);
      expect(r.detection!.top.first.raga.id, 'kalyani');
      expect(r.session.pcm16Copy.length, pcm.length);
    });
  });

  group('WAV & tone synth', () {
    test('should write a valid 16-bit mono RIFF header', () {
      final pcm = Int16List.fromList([0, 1000, -1000, 32767]);
      final wav = wavFromPcm16(pcm, 16000);
      expect(wav.length, 44 + 8);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wav.sublist(12, 16)), 'fmt ');
      expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
      final bd = ByteData.sublistView(wav);
      expect(bd.getUint16(20, Endian.little), 1); // PCM
      expect(bd.getUint16(22, Endian.little), 1); // mono
      expect(bd.getUint32(24, Endian.little), 16000);
      expect(bd.getUint16(34, Endian.little), 16);
      expect(bd.getUint32(40, Endian.little), 8);
      expect(bd.getInt16(44, Endian.little), 0);
      expect(bd.getInt16(46, Endian.little), 1000);
    });

    test('should synthesise playable swara lines and chords', () {
      final line = ToneSynth.sequenceWav([62, 64, 66, 68]);
      final chord = ToneSynth.chordWav([62, 67, 69, 72]);
      expect(line.length, greaterThan(44 + 16000));
      expect(chord.length, greaterThan(44 + 30000));
      // has non-silent PCM
      expect(line.sublist(44).any((b) => b != 0), isTrue);
      expect(chord.sublist(44).any((b) => b != 0), isTrue);
      expect(ToneSynth.sequenceWav(const []).length, 44);
      expect(ToneSynth.chordWav(const []).length, 44);
    });
  });

  group('Keyboard helpers', () {
    test('should compute MIDI names and note frequencies', () {
      expect(noteName(9), 'A');
      expect(midiToHz(60), closeTo(261.63, 0.01));
    });
  });
}
