import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:raga_lens/app.dart';
import 'package:raga_lens/core/theme.dart';
import 'package:raga_lens/domain/raga_repository.dart';
import 'package:raga_lens/engine/demo_synth.dart';
import 'package:raga_lens/engine/raga_detector.dart';
import 'package:raga_lens/engine/raga_model.dart';
import 'package:raga_lens/features/listen/listen_screen.dart';
import 'package:raga_lens/services/mic_source.dart';
import 'package:raga_lens/services/sound_player.dart';
import 'package:raga_lens/state/app_settings.dart';
import 'package:raga_lens/state/recognition_controller.dart';

import '../../test/helpers.dart' show assetText;

/// Renders the real screens at phone size into shots/goldens/*.png.
/// Run: flutter test --update-goldens tool/golden/goldens_test.dart
const String _dir = '../../shots/goldens/';

final DateTime _fixedDay = DateTime(2026, 12, 25);

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> assets) async {
    final loader = FontLoader(family);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await load('Cormorant', ['assets/fonts/CormorantGaramond.ttf', 'assets/fonts/CormorantGaramond-Italic.ttf']);
  await load('Manrope', ['assets/fonts/Manrope.ttf']);
  try {
    await load('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
  } catch (_) {
    // Icons fall back to whatever the test bundle provides.
  }
}

class _Env {
  _Env(this.repo, this.model, this.settings);
  final RagaRepository repo;
  final RagaModel model;
  final AppSettings settings;
}

Future<_Env> _pumpApp(WidgetTester tester, {bool onboarding = false, ThemeMode theme = ThemeMode.light, MicSource? mic}) async {
  tester.view.physicalSize = const Size(786, 1704);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  final repo = RagaRepository.fromJsonString(assetText('assets/data/ragas.json'));
  final model = RagaModel.fromJsonString(assetText('assets/data/model.json'));
  final store = MemorySettingsStore({'onboardingDone': !onboarding, 'themeMode': theme.name, 'keyPc': 2});
  final settings = AppSettings(store: store);
  await settings.load();
  await tester.pumpWidget(
    RepaintBoundary(
      child: RagaLensApp(
        repository: repo,
        model: model,
        settings: settings,
        soundPlayerFactory: SilentSoundPlayer.new,
        clock: () => _fixedDay,
        mic: mic,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Env(repo, model, settings);
}

Future<void> _shot(WidgetTester tester, String name) async {
  await expectLater(find.byType(RagaLensApp), matchesGoldenFile('$_dir$name.png'));
}

Future<void> _openRaga(WidgetTester tester, String query, String id) async {
  await tester.enterText(find.byKey(const Key('search-field')), query);
  await tester.pump();
  await tester.tap(find.byKey(Key('raga-row-$id')));
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Key scrollKey, Finder target, {double delta = 180}) async {
  final scrollable = find.descendant(of: find.byKey(scrollKey), matching: find.byType(Scrollable)).first;
  await tester.scrollUntilVisible(target, delta, scrollable: scrollable);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  testWidgets('onboarding slides', (tester) async {
    await _pumpApp(tester, onboarding: true);
    await _shot(tester, '01-onboarding-hear');
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    await _shot(tester, '02-onboarding-chords');
    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    await _shot(tester, '03-onboarding-browse');
  });

  testWidgets('home light + search', (tester) async {
    await _pumpApp(tester);
    await _shot(tester, '04-home-light');
    await tester.enterText(find.byKey(const Key('search-field')), 'kalyan');
    await tester.pump();
    await _shot(tester, '05-home-search');
  });

  testWidgets('home dark', (tester) async {
    await _pumpApp(tester, theme: ThemeMode.dark);
    await _shot(tester, '06-home-dark');
  });

  testWidgets('nalinakanthi detail light', (tester) async {
    await _pumpApp(tester);
    await _openRaga(tester, 'nalinakanthi', 'nalinakanthi');
    await _shot(tester, '07-detail-nalinakanthi-light');
  });

  testWidgets('dwijavanthi detail dark', (tester) async {
    await _pumpApp(tester, theme: ThemeMode.dark);
    await _openRaga(tester, 'dwijavanthi', 'dwijavanthi');
    await _shot(tester, '08-detail-dwijavanthi-dark');
    // suspended filter + root D
    await _scrollTo(tester, const Key('detail-scroll'), find.byKey(const Key('cat-suspended')));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await tester.pumpAndSettle();
    await _shot(tester, '09-detail-dwijavanthi-suspended-dark');
  });

  testWidgets('D7sus4 guitar + piano voicings', (tester) async {
    await _pumpApp(tester);
    await _openRaga(tester, 'dwijavanthi', 'dwijavanthi');
    await _scrollTo(tester, const Key('detail-scroll'), find.byKey(const Key('cat-suspended')));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await tester.pumpAndSettle();
    await _scrollTo(tester, const Key('detail-scroll'), find.byKey(const Key('chord-7sus4')));
    await tester.tap(find.byKey(const Key('chord-7sus4')));
    await tester.pumpAndSettle();
    await _shot(tester, '10-voicings-d7sus4-guitar');
    await tester.tap(find.byKey(const Key('instrument-piano')));
    await tester.pumpAndSettle();
    await _shot(tester, '11-voicings-d7sus4-piano');
  });

  testWidgets('scale map guitar + keyboard', (tester) async {
    await _pumpApp(tester);
    await _openRaga(tester, 'dwijavanthi', 'dwijavanthi');
    await tester.tap(find.byKey(const Key('open-guitar-scale')));
    await tester.pumpAndSettle();
    await _shot(tester, '12-scale-dwijavanthi-guitar');
    await tester.tap(find.byKey(const Key('scale-mode-piano')));
    await tester.pumpAndSettle();
    await _shot(tester, '13-scale-dwijavanthi-keyboard');
  });

  testWidgets('tuning screen', (tester) async {
    await _pumpApp(tester);
    await _openRaga(tester, 'dwijavanthi', 'dwijavanthi');
    await tester.tap(find.byKey(const Key('open-guitar-scale')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scale-tuning-chip')));
    await tester.pumpAndSettle();
    await _shot(tester, '14-tuning');
  });

  testWidgets('raga info sheet', (tester) async {
    await _pumpApp(tester);
    await _openRaga(tester, 'nalinakanthi', 'nalinakanthi');
    await tester.tap(find.byKey(const Key('detail-info')));
    await tester.pumpAndSettle();
    await _shot(tester, '15-raga-info');
  });

  testWidgets('about sheet', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.byTooltip('About RagaLens'));
    await tester.pumpAndSettle();
    await _shot(tester, '16-about');
  });

  testWidgets('listen idle light', (tester) async {
    final mic = _GoldenMic();
    addTearDown(mic.dispose);
    await _pumpApp(tester, mic: mic);
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await _shot(tester, '17-listen-idle-light');
  });

  testWidgets('analysis light (scrolled cards + dark)', (tester) async {
    final mic = _GoldenMic();
    addTearDown(mic.dispose);
    await _pumpApp(tester, mic: mic);
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.tap(find.byKey(const Key('listen-demo')));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump();
    await tester.pumpAndSettle();
    await _shot(tester, '18-analysis-top-light');
    final scrollable = find.descendant(of: find.byKey(const Key('analysis-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('avarohana-chart')), 160, scrollable: scrollable);
    await tester.pumpAndSettle();
    // scroll back slightly so the probabilities + arohanam cards are in view
    await tester.drag(find.byKey(const Key('analysis-scroll')), const Offset(0, 220));
    await tester.pumpAndSettle();
    await _shot(tester, '19-analysis-charts-light');
    await tester.tap(find.byKey(const Key('analysis-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '20-analysis-charts-dark');
  });

  testWidgets('listen live with a candidate', (tester) async {
    tester.view.physicalSize = const Size(786, 1704);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final repo = RagaRepository.fromJsonString(assetText('assets/data/ragas.json'));
    final model = RagaModel.fromJsonString(assetText('assets/data/model.json'));
    final settings = AppSettings(store: MemorySettingsStore({'onboardingDone': true, 'themeMode': 'light'}));
    await settings.load();
    final mic = _GoldenMic();
    addTearDown(mic.dispose);
    final controller = RecognitionController(detector: RagaDetector(model: model, catalog: repo), mic: mic);
    addTearDown(controller.dispose);
    await controller.startListening();
    final pcm = RagaDemoSynth.synthesizePcm16(repo.byId('kalyani')!, 2);
    // Feed ~7 seconds so at least three live snapshots have been taken.
    for (var off = 0; off < 16000 * 7 && off < pcm.length; off += 3200) {
      mic.emit(Int16List.sublistView(pcm, off, off + 3200 > pcm.length ? pcm.length : off + 3200));
      await tester.pump(const Duration(milliseconds: 12));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(
      RepaintBoundary(
        child: MultiProvider(
          providers: [
            Provider<RagaRepository>.value(value: repo),
            Provider<RagaDetector>(create: (_) => RagaDetector(model: model, catalog: repo)),
            ChangeNotifierProvider<AppSettings>.value(value: settings),
          ],
          child: ListenApp(settings: settings, controller: controller, mic: mic),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('${_dir}21-listen-live-light.png'));
    // dark variant
    settings.setThemeMode(ThemeMode.dark);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('${_dir}22-listen-live-dark.png'));
  });
}

class ListenApp extends StatelessWidget {
  const ListenApp({super.key, required this.settings, required this.controller, required this.mic});
  final AppSettings settings;
  final RecognitionController controller;
  final MicSource mic;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: settings.themeMode,
        home: ListenScreen(controller: controller, mic: mic, soundPlayerFactory: SilentSoundPlayer.new),
      ),
    );
  }
}

class _GoldenMic implements MicSource {
  final StreamController<Int16List> _c = StreamController<Int16List>(sync: true);
  void emit(Int16List c) => _c.add(c);
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<Stream<Int16List>> start() async => _c.stream;
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {
    if (_c.hasListener) {
      await _c.close();
    } else {
      unawaited(_c.close());
    }
  }
}
