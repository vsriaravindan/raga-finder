import 'dart:math' as math;
import 'dart:typed_data';

/// In-place radix-2 complex FFT. [re] and [im] must have the same power-of-two length.
void fft(Float64List re, Float64List im, {required bool inverse}) {
  final n = re.length;
  // bit-reversal permutation
  var j = 0;
  for (var i = 1; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      final tr = re[i];
      re[i] = re[j];
      re[j] = tr;
      final ti = im[i];
      im[i] = im[j];
      im[j] = ti;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final ang = (inverse ? 2 : -2) * math.pi / len;
    final wlenR = math.cos(ang);
    final wlenI = math.sin(ang);
    final half = len >> 1;
    for (var i = 0; i < n; i += len) {
      var wr = 1.0;
      var wi = 0.0;
      for (var k = 0; k < half; k++) {
        final uR = re[i + k];
        final uI = im[i + k];
        final vR = re[i + k + half] * wr - im[i + k + half] * wi;
        final vI = re[i + k + half] * wi + im[i + k + half] * wr;
        re[i + k] = uR + vR;
        im[i + k] = uI + vI;
        re[i + k + half] = uR - vR;
        im[i + k + half] = uI - vI;
        final nwr = wr * wlenR - wi * wlenI;
        wi = wr * wlenI + wi * wlenR;
        wr = nwr;
      }
    }
  }
  if (inverse) {
    final inv = 1.0 / n;
    for (var i = 0; i < n; i++) {
      re[i] *= inv;
      im[i] *= inv;
    }
  }
}

/// Autocorrelation r[tau] = sum_j x[j] * x[j + tau] for lag 0..[maxLag].
/// [x] is zero-padded to the next power of two >= 2 * length.
Float64List autocorrelation(Float64List x, int maxLag) {
  var n = 1;
  while (n < x.length * 2) {
    n <<= 1;
  }
  final re = Float64List(n);
  final im = Float64List(n);
  for (var i = 0; i < x.length; i++) {
    re[i] = x[i];
  }
  fft(re, im, inverse: false);
  for (var i = 0; i < n; i++) {
    re[i] = re[i] * re[i] + im[i] * im[i];
    im[i] = 0;
  }
  fft(re, im, inverse: true);
  return Float64List.sublistView(re, 0, math.min(maxLag + 1, n));
}
