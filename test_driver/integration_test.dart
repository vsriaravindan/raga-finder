import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Host-side driver for `flutter drive`: writes every screenshot taken with
/// `binding.takeScreenshot(name)` into `artifacts/screenshots/<name>.png`.
Future<void> main() async {
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final dir = Directory('artifacts/screenshots')..createSync(recursive: true);
      File('${dir.path}/$name.png').writeAsBytesSync(bytes, flush: true);
      return true;
    },
  );
}
