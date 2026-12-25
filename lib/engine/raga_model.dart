import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

class ModelLayer {
  ModelLayer({required this.inDim, required this.outDim, required this.w, required this.b});

  final int inDim;
  final int outDim;

  /// Row-major weights: w[i * outDim + j] connects input i to output j.
  final Float64List w;
  final Float64List b;

  factory ModelLayer.fromJson(Map<String, dynamic> json) {
    final rows = (json['W'] as List<dynamic>).cast<List<dynamic>>();
    final inDim = rows.length;
    final outDim = rows.first.length;
    final w = Float64List(inDim * outDim);
    for (var i = 0; i < inDim; i++) {
      final row = rows[i];
      for (var j = 0; j < outDim; j++) {
        w[i * outDim + j] = (row[j] as num).toDouble();
      }
    }
    final b = Float64List.fromList((json['b'] as List<dynamic>).map((e) => (e as num).toDouble()).toList());
    return ModelLayer(inDim: inDim, outDim: outDim, w: w, b: b);
  }
}

/// The small on-device neural network that turns tonic-relative usage of the
/// 13 swarasthana positions into probabilities for 200 ragas.
class RagaModel {
  RagaModel({
    required this.version,
    required this.name,
    required this.classes,
    required this.classNames,
    required this.layers,
    required this.metrics,
  });

  final int version;
  final String name;

  /// Raga ids, in the order of the model's output units.
  final List<String> classes;
  final List<String> classNames;
  final List<ModelLayer> layers;
  final Map<String, dynamic> metrics;

  int get inputDim => layers.first.inDim;
  int get classCount => classes.length;

  static Future<RagaModel> load() async =>
      RagaModel.fromJsonString(await rootBundle.loadString('assets/data/model.json'));

  factory RagaModel.fromJsonString(String raw) => RagaModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  factory RagaModel.fromJson(Map<String, dynamic> json) {
    return RagaModel(
      version: json['version'] as int? ?? 1,
      name: json['name'] as String? ?? 'RagaLens model',
      classes: (json['classes'] as List<dynamic>).map((e) => e as String).toList(growable: false),
      classNames: ((json['classNames'] as List<dynamic>?) ?? const []).map((e) => e as String).toList(growable: false),
      layers: (json['layers'] as List<dynamic>)
          .map((e) => ModelLayer.fromJson(e as Map<String, dynamic>))
          .toList(growable: false),
      metrics: (json['metrics'] as Map<String, dynamic>?) ?? const {},
    );
  }

  /// Forward pass: returns the softmax distribution over [classes].
  Float64List predict(List<double> input) {
    if (input.length != inputDim) {
      throw ArgumentError('model expects $inputDim inputs, got ${input.length}');
    }
    var h = input;
    for (var l = 0; l < layers.length; l++) {
      final layer = layers[l];
      final last = l == layers.length - 1;
      final out = Float64List(layer.outDim);
      final w = layer.w;
      final b = layer.b;
      final outDim = layer.outDim;
      for (var j = 0; j < outDim; j++) {
        var s = b[j];
        for (var i = 0; i < layer.inDim; i++) {
          s += h[i] * w[i * outDim + j];
        }
        out[j] = last ? s : (s > 0 ? s : 0);
      }
      h = out;
    }
    var maxV = h[0];
    for (var i = 1; i < h.length; i++) {
      if (h[i] > maxV) maxV = h[i];
    }
    final probs = Float64List(h.length);
    var sum = 0.0;
    for (var i = 0; i < h.length; i++) {
      final e = math.exp(h[i] - maxV);
      probs[i] = e;
      sum += e;
    }
    for (var i = 0; i < probs.length; i++) {
      probs[i] /= sum;
    }
    return probs;
  }
}
