import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:raga_lens/engine/demo_synth.dart';
import 'package:raga_lens/engine/raga_session.dart';

import 'helpers.dart';

/// End-to-end accuracy guard for the on-device recogniser: every one of the
/// 200 ragas the model knows is synthesised as a phrase in a varying key and
/// pushed through the real pipeline (PCM -> YIN pitch track -> tonic finder
/// -> 200-class model). If this regresses, the thresholds below fail.
void main() {
  test('should keep end-to-end accuracy on 200 synthesised ragas above the floor', () {
    final repo = testRepository();
    final model = testModel();
    final detector = testDetector(repo, model);
    final classes = repo.recognizableFrom(model.classes);
    expect(classes.length, 200);

    var top1 = 0;
    var top3 = 0;
    var tonicOk = 0;
    final misses = <String>[];
    for (var i = 0; i < classes.length; i++) {
      final raga = classes[i];
      final pc = (2 + i * 5) % 12;
      final pcm = RagaDemoSynth.synthesizePcm16(raga, pc, seed: 11 + i);
      final session = RagaSession(detector: detector);
      const chunk = 3200;
      for (var off = 0; off < pcm.length; off += chunk) {
        final end = (off + chunk) > pcm.length ? pcm.length : off + chunk;
        session.addPcm16(Int16List.sublistView(pcm, off, end));
      }
      final det = session.detectNow();
      if (det == null) {
        misses.add('${raga.name}: no detection');
        continue;
      }
      final rank = det.top.indexWhere((s) => s.raga.id == raga.id);
      if (rank == 0) top1++;
      if (rank >= 0 && rank < 3) top3++;
      if (det.tonicPc == pc) tonicOk++;
      if (rank != 0) misses.add('${raga.name} -> ${det.top.first.raga.name}');
    }
    // Measured 2026-12-25: 140/200 top-1, 186/200 top-3, 199/200 tonic.
    // ignore: avoid_print
    print('end-to-end recognition: top-1 $top1/200, top-3 $top3/200, tonic $tonicOk/200');
    expect(top1, greaterThanOrEqualTo(132), reason: 'top-1 regressed; misses: ${misses.take(12).join(', ')}');
    expect(top3, greaterThanOrEqualTo(178), reason: 'top-3 regressed');
    expect(tonicOk, greaterThanOrEqualTo(190), reason: 'tonic detection regressed');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
