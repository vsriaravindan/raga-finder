import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Thin playback boundary over audioplayers so screens stay testable.
abstract class SoundPlayer {
  /// Starts playing [wav] (a complete WAV file). Returns false if playback
  /// could not start on this device.
  Future<bool> playWav(Uint8List wav);
  Future<void> stop();
  Future<void> seek(Duration position);
  Stream<Duration> get positions;
  Stream<bool> get playing;
  Stream<void> get completed;
  Future<void> dispose();
}

class DeviceSoundPlayer implements SoundPlayer {
  AudioPlayer? _player;

  AudioPlayer _ensure() {
    final existing = _player;
    if (existing != null) return existing;
    final p = AudioPlayer();
    _player = p;
    return p;
  }

  @override
  Future<bool> playWav(Uint8List wav) async {
    try {
      final p = _ensure();
      await p.stop();
      await p.play(BytesSource(wav, mimeType: 'audio/wav'));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _player?.stop();
    } catch (_) {}
  }

  @override
  Future<void> seek(Duration position) async {
    try {
      await _player?.seek(position);
    } catch (_) {}
  }

  @override
  Stream<Duration> get positions => _ensure().onPositionChanged;

  @override
  Stream<bool> get playing => _ensure().onPlayerStateChanged.map((s) => s == PlayerState.playing);

  @override
  Stream<void> get completed => _ensure().onPlayerComplete;

  @override
  Future<void> dispose() async {
    try {
      await _player?.dispose();
    } catch (_) {}
  }
}

/// No-op player for tests.
class SilentSoundPlayer implements SoundPlayer {
  @override
  Future<bool> playWav(Uint8List wav) async => false;

  @override
  Future<void> stop() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Stream<Duration> get positions => const Stream.empty();

  @override
  Stream<bool> get playing => const Stream.empty();

  @override
  Stream<void> get completed => const Stream.empty();

  @override
  Future<void> dispose() async {}
}
