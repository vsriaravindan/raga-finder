import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'domain/raga_repository.dart';
import 'engine/raga_model.dart';
import 'state/app_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final repository = await RagaRepository.load();
  final model = await RagaModel.load();
  final settings = AppSettings(store: FileSettingsStore());
  await settings.load();
  runApp(RagaLensApp(repository: repository, model: model, settings: settings));
}
