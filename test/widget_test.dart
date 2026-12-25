import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:raga_lens/app.dart';
import 'package:raga_lens/core/theme.dart';
import 'package:raga_lens/core/widgets.dart';
import 'package:raga_lens/features/analysis/analysis_screen.dart';
import 'package:raga_lens/features/about/about_sheet.dart';
import 'package:raga_lens/features/home/home_screen.dart';
import 'package:raga_lens/features/listen/listen_screen.dart';
import 'package:raga_lens/features/onboarding/onboarding_screen.dart';
import 'package:raga_lens/features/raga_detail/raga_detail_screen.dart';
import 'package:raga_lens/features/scale_map/scale_map_screen.dart';
import 'package:raga_lens/features/tuning/tuning_screen.dart';
import 'package:raga_lens/features/voicings/voicings_screen.dart';
import 'package:raga_lens/domain/raga_repository.dart';
import 'package:raga_lens/engine/demo_synth.dart';
import 'package:raga_lens/engine/raga_detector.dart';
import 'package:raga_lens/services/mic_source.dart';
import 'package:raga_lens/services/sound_player.dart';
import 'package:raga_lens/state/recognition_controller.dart';
import 'package:raga_lens/state/app_settings.dart';

import 'helpers.dart';

class Harness {
  Harness(this.repo, this.model, this.settings, this.store);
  final dynamic repo;
  final dynamic model;
  final AppSettings settings;
  final MemorySettingsStore store;
}

/// Phone-sized surface (393 x 852 logical) for every test.
void usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(786, 1704);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

/// Scrolls [finder] into view, pumps, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<Harness> pumpApp(
  WidgetTester tester, {
  bool onboardingDone = true,
  ThemeMode themeMode = ThemeMode.light,
  Map<String, dynamic> extra = const {},
  DateTime Function()? clock,
}) async {
  usePhoneView(tester);
  final repo = testRepository();
  final model = testModel();
  final store = MemorySettingsStore({'onboardingDone': onboardingDone, 'themeMode': themeMode.name, ...extra});
  final settings = AppSettings(store: store);
  await settings.load();
  await tester.pumpWidget(
    RagaLensApp(
      repository: repo,
      model: model,
      settings: settings,
      soundPlayerFactory: SilentSoundPlayer.new,
      clock: clock,
    ),
  );
  await tester.pumpAndSettle();
  return Harness(repo, model, settings, store);
}

void main() {
  testWidgets('onboarding walks through three slides and lands on Home', (tester) async {
    final h = await pumpApp(tester, onboardingDone: false);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Hear the raga.'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('Find its chords.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('951 ragas, offline.'), findsOneWidget);
    expect(find.text('Start listening'), findsOneWidget);

    await tester.tap(find.byKey(const Key('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('RAGA OF THE DAY'), findsOneWidget);
    expect(h.settings.onboardingDone, isTrue);
    expect(h.store.read().then((v) => v['onboardingDone']), completion(isTrue));
  });

  testWidgets('onboarding can be skipped and is remembered', (tester) async {
    final h = await pumpApp(tester, onboardingDone: false);
    await tester.tap(find.byKey(const Key('onboarding-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(h.settings.onboardingDone, isTrue);
  });

  testWidgets('home shows Raga of the day, the full list, and filters as you search', (tester) async {
    await pumpApp(tester, extra: {});
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('raga-of-day')), findsOneWidget);
    expect(find.text('Search 951 ragas'), findsOneWidget);
    expect(find.byKey(const Key('raga-row-abheri')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('search-field')), 'kaly');
    await tester.pump();
    expect(find.text('Kalyani'), findsWidgets);
    expect(find.byKey(const Key('raga-row-kalyani')), findsOneWidget);
    expect(find.textContaining('ragas'), findsWidgets);
    expect(find.byKey(const Key('raga-row-abheri')), findsNothing);

    await tester.enterText(find.byKey(const Key('search-field')), 'jujavanthi');
    await tester.pump();
    expect(find.byKey(const Key('raga-row-dwijavanthi')), findsOneWidget, reason: 'aliases are searchable');

    await tester.enterText(find.byKey(const Key('search-field')), 'zzzzzz');
    await tester.pump();
    expect(find.textContaining('No ragas match'), findsOneWidget);

    await tester.tap(find.byKey(const Key('search-clear')));
    await tester.pump();
    expect(find.byKey(const Key('raga-of-day')), findsOneWidget);
    expect(find.byKey(const Key('raga-row-abheri')), findsOneWidget);
  });

  testWidgets('raga detail: key change, root tabs, category filter and chord grid', (tester) async {
    final h = await pumpApp(tester, extra: {'keyPc': 2});
    await tester.enterText(find.byKey(const Key('search-field')), 'nalinakanthi');
    await tester.pump();
    await tester.tap(find.byKey(const Key('raga-row-nalinakanthi')));
    await tester.pumpAndSettle();

    expect(find.byType(RagaDetailScreen), findsOneWidget);
    expect(find.text('Nalinakanthi'), findsOneWidget);
    expect(find.byKey(const Key('arohana-line')), findsOneWidget);
    expect(find.byKey(const Key('avarohana-line')), findsOneWidget);
    // Key defaults to D; scale notes are D E F# G A C#
    for (final note in ['D', 'E', 'F#', 'G', 'A', 'C#']) {
      expect(find.descendant(of: find.byKey(const Key('root-tabs')), matching: find.text(note)), findsOneWidget, reason: note);
    }
    // 13 diatonic chords on D for Nalinakanthi
    expect(find.text('13 chords'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('chord-maj11')));
    expect(find.byKey(const Key('chord-maj')), findsOneWidget);
    expect(find.byKey(const Key('chord-sus4')), findsOneWidget);
    expect(find.byKey(const Key('chord-maj11')), findsOneWidget);

    // filter by Suspended
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chord-sus2')), findsOneWidget);
    expect(find.byKey(const Key('chord-maj')), findsNothing);
    // a category with no chords shows the empty state
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('no-chords')), findsOneWidget);
    expect(find.textContaining('No sixth chords in Nalinakanthi on D'), findsOneWidget);
    // clear filter again
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chord-maj')), findsOneWidget);

    // change root to G: G-B-D is not diatonic to Nalinakanthi (no B), but Gsus2 (G A D) is
    await tester.tap(find.byKey(const Key('root-tab-5')));
    await tester.pumpAndSettle();
    expect(find.text('Nalinakanthi'), findsOneWidget);
    expect(find.byKey(const Key('chord-sus2')), findsOneWidget);
    expect(find.byKey(const Key('chord-maj')), findsNothing);

    // change key: open sheet, pick C
    await tester.tap(find.byKey(const Key('key-box')));
    await tester.pumpAndSettle();
    expect(find.text('Choose Sa'), findsOneWidget);
    await tester.tap(find.byKey(const Key('key-option-0')));
    await tester.pumpAndSettle();
    expect(h.settings.keyPc, 0);
    // The chosen root (offset 5, G in D) becomes F in C.
    expect(find.descendant(of: find.byKey(const Key('root-tabs')), matching: find.text('F')), findsOneWidget);
    await tester.tap(find.byKey(const Key('root-tab-0')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('root-tabs')), matching: find.text('C')), findsOneWidget);
    expect(find.byKey(const Key('chord-maj')), findsOneWidget);

    // info sheet
    await tester.tap(find.byKey(const Key('detail-info')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Janya raga'), findsOneWidget);
    expect(find.text('IN THE KEY OF C'), findsOneWidget);
    await tester.tap(find.widgetWithText(PillButton, 'Close').last);
    await tester.pumpAndSettle();
  });

  testWidgets('chord voicings: guitar patterns, piano inversions, tuning change', (tester) async {
    final h = await pumpApp(tester, extra: {'keyPc': 2});
    await tester.enterText(find.byKey(const Key('search-field')), 'nalinakanthi');
    await tester.pump();
    await tester.tap(find.byKey(const Key('raga-row-nalinakanthi')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('chord-maj11')));

    expect(find.byType(VoicingsScreen), findsOneWidget);
    expect(find.text('Dmaj11'), findsOneWidget);
    expect(find.byKey(const Key('chord-notes-line')), findsOneWidget);
    expect(find.text('D – F# – A – C# – E – G'), findsOneWidget);
    expect(find.byKey(const Key('guitar-voicing-0')), findsOneWidget);
    expect(find.text('OPEN'), findsOneWidget);
    expect(find.text('TUNING'), findsOneWidget);

    // piano voicings
    await tester.tap(find.byKey(const Key('instrument-piano')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('piano-voicing-0')), findsOneWidget);
    expect(find.text('ROOT POSITION'), findsOneWidget);
    expect(find.text('1ST INVERSION'), findsOneWidget);
    expect(find.byKey(const Key('guitar-voicing-0')), findsNothing);

    // guitar + 7-string tuning from the tuning screen
    await tester.tap(find.byKey(const Key('instrument-guitar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-tuning')));
    await tester.pumpAndSettle();
    expect(find.byType(TuningScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('tuning-preset-seven')));
    await tester.pumpAndSettle();
    expect(h.settings.tuning.id, 'seven');
    expect(h.settings.tuning.stringCount, 7);
    await tester.tap(find.byKey(const Key('tuning-back')));
    await tester.pumpAndSettle();
    expect(find.textContaining('7-string'), findsWidgets);

    // custom tuning editing
    await tester.tap(find.byKey(const Key('open-tuning')));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('add-string')));
    await tester.scrollUntilVisible(find.byKey(const Key('string-value-7')), 200,
        scrollable: find.descendant(of: find.byKey(const Key('tuning-scroll')), matching: find.byType(Scrollable)).first);
    expect(find.byKey(const Key('string-value-7')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('string-plus-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('string-plus-0')));
    await tester.pumpAndSettle();
    expect(find.text('G1'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('tuning-apply')), 250,
        scrollable: find.descendant(of: find.byKey(const Key('tuning-scroll')), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(const Key('tuning-apply')));
    await tester.pumpAndSettle();
    expect(h.settings.tuning.id, 'custom');
    expect(h.settings.tuning.openMidi.first, 31);
    expect(h.settings.tuning.openMidi.length, 8);
    // let the floating confirmation disappear before using the bottom buttons
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('tuning-reset')), 250,
        scrollable: find.descendant(of: find.byKey(const Key('tuning-scroll')), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(const Key('tuning-reset')));
    await tester.pumpAndSettle();
    expect(h.settings.tuning.id, 'guitar');
    expect(find.byKey(const Key('string-value-7')), findsNothing);
  });

  testWidgets('scale map shows fretboard and keyboard and follows the tuning', (tester) async {
    await pumpApp(tester, extra: {'keyPc': 2});
    await tester.enterText(find.byKey(const Key('search-field')), 'dwijavanthi');
    await tester.pump();
    await tester.tap(find.byKey(const Key('raga-row-dwijavanthi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-guitar-scale')));
    await tester.pumpAndSettle();
    expect(find.byType(ScaleMapScreen), findsOneWidget);
    expect(find.textContaining('Scale in D'), findsOneWidget);
    expect(find.byKey(const Key('scale-tuning-chip')), findsOneWidget);
    expect(find.text('Guitar · E A D G B E'), findsOneWidget);

    await tester.tap(find.byKey(const Key('scale-mode-piano')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scale-keyboard')), findsOneWidget);
    expect(find.textContaining('Three octaves'), findsOneWidget);

    await tester.tap(find.byKey(const Key('scale-mode-guitar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('scale-tuning-chip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tuning-preset-drop_d')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tuning-back')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Drop D'), findsWidgets);
  });

  testWidgets('listen screen: demo phrase runs the real model and opens the analysis', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    expect(find.byKey(const Key('listen-demo')), findsOneWidget);
    expect(find.byKey(const Key('listen-mic')), findsOneWidget);

    await tester.tap(find.byKey(const Key('listen-demo')));
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('Reading the raga…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(AnalysisScreen), findsOneWidget);
    expect(find.byKey(const Key('analysis-raga-name')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('analysis-raga-name'))).data, 'Kalyani');
    expect(find.textContaining('Detected Sa ≈ D'), findsOneWidget);
    expect(find.byKey(const Key('analysis-waveform')), findsOneWidget);
    expect(find.byKey(const Key('prob-row-0')), findsOneWidget);
    final analysisScroll = find.descendant(of: find.byKey(const Key('analysis-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('prob-row-4')), 120, scrollable: analysisScroll);
    expect(find.byKey(const Key('prob-row-4')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('arohana-chart')), 160, scrollable: analysisScroll);
    expect(find.byKey(const Key('arohana-chart')), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const Key('avarohana-chart')), 160, scrollable: analysisScroll);
    expect(find.byKey(const Key('avarohana-chart')), findsOneWidget);

    // playback controls do not crash with the silent test player
    await tester.scrollUntilVisible(find.byKey(const Key('analysis-play')), -200, scrollable: analysisScroll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('analysis-play')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Playback is not available on this device.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('analysis-forward-5')));
    await tester.pump();

    // open the raga from the result with the detected key
    await tester.scrollUntilVisible(find.byKey(const Key('open-raga')), 200, scrollable: analysisScroll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-raga')));
    await tester.pumpAndSettle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    expect(find.text('Kalyani'), findsWidgets);
    expect(find.descendant(of: find.byKey(const Key('key-box')), matching: find.text('D')), findsOneWidget);

    // back to the analysis, then "Listen again" resets the listen screen
    await tester.tap(find.byKey(const Key('detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('analysis-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    expect(find.byKey(const Key('listen-demo')), findsOneWidget);
  });

  testWidgets('theme toggle switches Listen and Analysis to dark and persists the choice', (tester) async {
    final h = await pumpApp(tester);
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(Theme.of(tester.element(find.byType(ListenScreen))).brightness, Brightness.light);
    await tester.tap(find.byKey(const Key('listen-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.settings.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(ListenScreen))).brightness, Brightness.dark);
    expect(h.store.read().then((v) => v['themeMode']), completion('dark'));
  });

  testWidgets('about sheet lets the person switch appearance and replay the intro', (tester) async {
    final h = await pumpApp(tester);
    await tester.tap(find.byTooltip('About RagaLens'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutSheet), findsOneWidget);
    expect(find.textContaining('No account, no ads, no tracking'), findsOneWidget);
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pumpAndSettle();
    expect(h.settings.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(AboutSheet))).brightness, Brightness.dark);
    await tapVisible(tester, find.byKey(const Key('about-replay-intro')));
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Hear the raga.'), findsOneWidget);
  });

  testWidgets('Raga of the day card opens the raga detail', (tester) async {
    final fixed = DateTime(2026, 12, 25);
    final h = await pumpApp(tester, extra: {}, clock: () => fixed);
    final today = (h.repo as dynamic).ragaOfTheDay(fixed) as dynamic;
    expect(find.text(today.name as String), findsWidgets);
    await tester.tap(find.byKey(const Key('raga-of-day')));
    await tester.pumpAndSettle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    expect(find.text(today.name as String), findsWidgets);
  });

  testWidgets('listen screen never overflows on short viewports while live results show', (tester) async {
    usePhoneView(tester);
    final repo = testRepository();
    final model = testModel();
    final detector = RagaDetector(model: model, catalog: repo);
    final settings = AppSettings(store: MemorySettingsStore({'onboardingDone': true, 'themeMode': 'light'}));
    await settings.load();
    final mic = _SyncMic();
    final controller = RecognitionController(detector: detector, mic: mic);
    addTearDown(controller.dispose);
    addTearDown(mic.dispose);
    await controller.startListening();
    final pcm = RagaDemoSynth.synthesizePcm16(repo.byId('kalyani')!, 2);
    for (var off = 0; off + 3200 <= 16000 * 7 && off + 3200 <= pcm.length; off += 3200) {
      mic.emit(Int16List.sublistView(pcm, off, off + 3200));
    }
    expect(controller.live, isNotNull);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<RagaRepository>.value(value: repo),
          Provider<RagaDetector>.value(value: detector),
          ChangeNotifierProvider<AppSettings>.value(value: settings),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          home: ListenScreen(controller: controller, mic: mic, soundPlayerFactory: SilentSoundPlayer.new),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('live-top-raga')), findsOneWidget);
    // A small phone, then an even shorter viewport (as when the keyboard slides in).
    for (final size in [const Size(720, 1120), const Size(720, 760)]) {
      tester.view.physicalSize = size;
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: 'overflow at logical ${size.width / 2}x${size.height / 2}');
      expect(find.byKey(const Key('listen-mic')), findsOneWidget);
      expect(find.byKey(const Key('live-top-raga')), findsOneWidget);
    }
  });
}

class _SyncMic implements MicSource {
  final StreamController<Int16List> _c = StreamController<Int16List>(sync: true);
  void emit(Int16List d) => _c.add(d);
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
