import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/tuning.dart';

/// Persistence boundary for the few preferences RagaLens keeps on the device.
abstract class SettingsStore {
  Future<Map<String, dynamic>> read();
  Future<void> write(Map<String, dynamic> data);
}

/// JSON file in the app's private support directory (no network, no account).
class FileSettingsStore implements SettingsStore {
  File? _file;

  Future<File> _resolve() async {
    if (_file != null) return _file!;
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/settings.json');
    _file = f;
    return f;
  }

  @override
  Future<Map<String, dynamic>> read() async {
    try {
      final f = await _resolve();
      if (!await f.exists()) return {};
      final decoded = jsonDecode(await f.readAsString());
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(Map<String, dynamic> data) async {
    try {
      final f = await _resolve();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {
      // Preferences are best-effort; the app still works if the write fails.
    }
  }
}

/// In-memory store used by tests.
class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([Map<String, dynamic>? initial]) : _data = {...?initial};
  Map<String, dynamic> _data;

  @override
  Future<Map<String, dynamic>> read() async => {..._data};

  @override
  Future<void> write(Map<String, dynamic> data) async => _data = {...data};
}

/// App-wide preferences: intro seen, theme, last key, active instrument tuning.
class AppSettings extends ChangeNotifier {
  AppSettings({required this._store});

  final SettingsStore _store;

  static const int defaultKeyPc = 2; // D
  static const String defaultTuningId = 'guitar';

  bool onboardingDone = false;
  ThemeMode themeMode = ThemeMode.system;
  int keyPc = defaultKeyPc;
  String tuningId = defaultTuningId;
  List<int>? customTuningMidi;

  InstrumentTuning get tuning => resolveTuning(tuningId, customTuningMidi);

  Future<void> load() async {
    final data = await _store.read();
    onboardingDone = data['onboardingDone'] == true;
    themeMode = switch (data['themeMode']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final k = data['keyPc'];
    keyPc = (k is int && k >= 0 && k < 12) ? k : defaultKeyPc;
    final tid = data['tuningId'];
    tuningId = tid is String ? tid : defaultTuningId;
    final cm = data['customTuningMidi'];
    customTuningMidi = cm is List ? cm.whereType<int>().toList() : null;
    notifyListeners();
  }

  Map<String, dynamic> toJson() => {
        'onboardingDone': onboardingDone,
        'themeMode': themeMode.name,
        'keyPc': keyPc,
        'tuningId': tuningId,
        'customTuningMidi': customTuningMidi,
      };

  Future<void> _persist() => _store.write(toJson());

  void completeOnboarding() {
    if (onboardingDone) return;
    onboardingDone = true;
    notifyListeners();
    unawaited(_persist());
  }

  void resetOnboarding() {
    onboardingDone = false;
    notifyListeners();
    unawaited(_persist());
  }

  void setThemeMode(ThemeMode mode) {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    unawaited(_persist());
  }

  /// Flips between light and dark using the currently visible brightness.
  void toggleTheme(Brightness current) {
    setThemeMode(current == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
  }

  void setKey(int pc) {
    final k = ((pc % 12) + 12) % 12;
    if (k == keyPc) return;
    keyPc = k;
    notifyListeners();
    unawaited(_persist());
  }

  void setTuning(InstrumentTuning tuning) {
    tuningId = tuning.id;
    customTuningMidi = tuning.id == 'custom' ? List<int>.from(tuning.openMidi) : null;
    notifyListeners();
    unawaited(_persist());
  }

  void resetTuning() {
    tuningId = defaultTuningId;
    customTuningMidi = null;
    notifyListeners();
    unawaited(_persist());
  }
}
