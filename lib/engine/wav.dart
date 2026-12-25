import 'dart:typed_data';

/// Wraps 16-bit mono PCM in a RIFF/WAVE container.
Uint8List wavFromPcm16(Int16List samples, int sampleRate) {
  final dataBytes = samples.length * 2;
  final out = ByteData(44 + dataBytes);
  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      out.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  out.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little); // PCM
  out.setUint16(22, 1, Endian.little); // mono
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 2, Endian.little);
  out.setUint16(32, 2, Endian.little);
  out.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  out.setUint32(40, dataBytes, Endian.little);
  final bytes = out.buffer.asUint8List();
  final pcmBytes = samples.buffer.asUint8List(samples.offsetInBytes, dataBytes);
  bytes.setRange(44, 44 + dataBytes, pcmBytes);
  return bytes;
}

Int16List pcm16FromFloat(Float64List samples, {double gain = 1.0}) {
  final out = Int16List(samples.length);
  for (var i = 0; i < samples.length; i++) {
    var v = samples[i] * gain;
    if (v > 1) v = 1;
    if (v < -1) v = -1;
    out[i] = (v * 32767).round();
  }
  return out;
}
