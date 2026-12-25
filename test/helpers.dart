import 'dart:io';

import 'package:raga_lens/domain/raga_repository.dart';
import 'package:raga_lens/engine/raga_detector.dart';
import 'package:raga_lens/engine/raga_model.dart';

String assetText(String path) => File(path).readAsStringSync();

RagaRepository testRepository() => RagaRepository.fromJsonString(assetText('assets/data/ragas.json'));

RagaModel testModel() => RagaModel.fromJsonString(assetText('assets/data/model.json'));

RagaDetector testDetector([RagaRepository? repo, RagaModel? model]) =>
    RagaDetector(model: model ?? testModel(), catalog: repo ?? testRepository());
