import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

/// Microphone boundary so the listening flow can be driven by a fake in tests.
abstract class MicSource {
  Future<bool> hasPermission();
  Future<Stream<Int16List>> start();
  Future<void> stop();
  Future<void> dispose();
}

/// Device microphone via the `record` plugin: 16 kHz mono PCM16 stream.
class DeviceMicSource implements MicSource {
  final AudioRecorder _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() async {
    try {
      return await _recorder.hasPermission();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Stream<Int16List>> start() async {
    final stream = await _recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      ),
    );
    return stream.map(pcm16FromBytes);
  }

  @override
  Future<void> stop() async {
    try {
      await _recorder.stop();
    } catch (_) {
      // Nothing was recording.
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    try {
      await _recorder.dispose();
    } catch (_) {
      // Already disposed.
    }
  }
}

Int16List pcm16FromBytes(Uint8List bytes) {
  final n = bytes.length ~/ 2;
  final out = Int16List(n);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < n; i++) {
    out[i] = data.getInt16(i * 2, Endian.little);
  }
  return out;
}
