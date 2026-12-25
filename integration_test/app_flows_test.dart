import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:raga_lens/app.dart';
import 'package:raga_lens/core/widgets.dart';
import 'package:raga_lens/domain/raga_repository.dart';
import 'package:raga_lens/engine/raga_model.dart';
import 'package:raga_lens/features/analysis/analysis_screen.dart';
import 'package:raga_lens/features/home/home_screen.dart';
import 'package:raga_lens/features/listen/listen_screen.dart';
import 'package:raga_lens/features/onboarding/onboarding_screen.dart';
import 'package:raga_lens/features/raga_detail/raga_detail_screen.dart';
import 'package:raga_lens/features/scale_map/scale_map_screen.dart';
import 'package:raga_lens/features/tuning/tuning_screen.dart';
import 'package:raga_lens/features/voicings/voicings_screen.dart';
import 'package:raga_lens/services/mic_source.dart';
import 'package:raga_lens/services/sound_player.dart';
import 'package:raga_lens/state/app_settings.dart';

/// End-to-end flow on a real Android emulator, driven by
/// .github/workflows/android-e2e.yml with `flutter test`; every checkpoint prints
/// a RAGALENS_SHOT marker that scripts/capture_screenshots.sh saves with screencap.
///
/// The app is booted with in-memory preferences and a silent player so the run
/// is deterministic and needs no microphone permission dialog; the recogniser
/// itself is the real on-device pipeline (demo phrase -> YIN -> model).
class _IdleMic implements MicSource {
  @override
  Future<bool> hasPermission() async => false;
  @override
  Future<Stream<Int16List>> start() async => const Stream<Int16List>.empty();
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('onboarding -> browse -> chords -> voicings -> scale -> AI -> analysis', (tester) async {
    // Screenshots are captured on the host: the test prints a marker to logcat
    // and holds the frame still while scripts/capture_screenshots.sh runs
    // `adb exec-out screencap` for it. (`flutter test` is used instead of
    // `flutter drive`, whose VM-service isolate handshake fails on current
    // Android images with "Sentinel kind: Collected from resume()".)
    Future<void> shotLive(String name) async {
      // ignore: avoid_print
      print('RAGALENS_SHOT:$name');
      // Hold this frame for ~1.6 s so the host watcher can grab it.
      await tester.pump(const Duration(milliseconds: 1600));
    }

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await shotLive(name);
    }

    Future<void> tapKey(String key) async {
      final f = find.byKey(Key(key));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
    }

    Future<void> scrollTo(Key scrollKey, Key targetKey, {double delta = 180}) async {
      final scrollable = find.descendant(of: find.byKey(scrollKey), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(targetKey), delta, scrollable: scrollable);
      await tester.pumpAndSettle();
    }

    final repo = await RagaRepository.load();
    final model = await RagaModel.load();
    final store = MemorySettingsStore({'themeMode': 'light', 'keyPc': 2});
    final settings = AppSettings(store: store);
    await settings.load();

    await tester.pumpWidget(
      RagaLensApp(
        repository: repo,
        model: model,
        settings: settings,
        mic: _IdleMic(),
        soundPlayerFactory: SilentSoundPlayer.new,
        clock: () => DateTime(2026, 12, 25),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Onboarding ---------------------------------------------------------
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Hear the raga.'), findsOneWidget);
    await shotLive('01-onboarding-hear');
    await tapKey('onboarding-next');
    await shot('02-onboarding-chords');
    await tapKey('onboarding-next');
    await shot('03-onboarding-browse');
    await tapKey('onboarding-next');
    await tester.pumpAndSettle();

    // 2. Home + search --------------------------------------------------------
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('RAGA OF THE DAY'), findsOneWidget);
    expect(find.text('Search 951 ragas'), findsOneWidget);
    await shot('04-home');
    await tester.enterText(find.byKey(const Key('search-field')), 'nalinakanthi');
    await tester.pumpAndSettle();
    await shot('05-home-search');

    // 3. Raga detail: key change, filter, empty state -------------------------
    await tester.tap(find.byKey(const Key('raga-row-nalinakanthi')));
    await tester.pumpAndSettle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    expect(find.text('13 chords'), findsOneWidget);
    await shot('06-detail-nalinakanthi');
    await scrollTo(const Key('detail-scroll'), const Key('cat-suspended'));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chord-sus2')), findsOneWidget);
    await shot('07-detail-suspended');
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('no-chords')), findsOneWidget);
    await shot('08-detail-empty-category');
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await tester.pumpAndSettle();
    // change key to C through the key sheet
    await scrollTo(const Key('detail-scroll'), const Key('key-box'), delta: -300);
    await tester.tap(find.byKey(const Key('key-box')));
    await tester.pumpAndSettle();
    expect(find.text('Choose Sa'), findsOneWidget);
    await shot('09-key-picker');
    await tester.tap(find.byKey(const Key('key-option-0')));
    await tester.pumpAndSettle();
    expect(settings.keyPc, 0);
    await tester.tap(find.byKey(const Key('root-tab-0')));
    await tester.pumpAndSettle();
    await shot('10-detail-key-c');
    // back to home
    await tester.tap(find.byKey(const Key('detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 4. Dwijavanthi -> D7sus4 voicings (guitar + piano) ----------------------
    await tester.enterText(find.byKey(const Key('search-field')), 'dwijavanthi');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('raga-row-dwijavanthi')));
    await tester.pumpAndSettle();
    await scrollTo(const Key('detail-scroll'), const Key('cat-suspended'));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await tester.pumpAndSettle();
    await scrollTo(const Key('detail-scroll'), const Key('chord-7sus4'));
    await tester.tap(find.byKey(const Key('chord-7sus4')));
    await tester.pumpAndSettle();
    expect(find.byType(VoicingsScreen), findsOneWidget);
    expect(find.text('D7sus4'), findsOneWidget);
    expect(find.text('D – G – A – C'), findsOneWidget);
    expect(find.byKey(const Key('guitar-voicing-0')), findsOneWidget);
    await shot('11-voicings-guitar');
    await tapKey('instrument-piano');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('piano-voicing-0')), findsOneWidget);
    await shot('12-voicings-piano');
    await tapKey('voicings-back');
    await tester.pumpAndSettle();

    // 5. Scale map: fretboard, keyboard, tuning --------------------------------
    await scrollTo(const Key('detail-scroll'), const Key('open-guitar-scale'), delta: -300);
    await tester.tap(find.byKey(const Key('open-guitar-scale')));
    await tester.pumpAndSettle();
    expect(find.byType(ScaleMapScreen), findsOneWidget);
    await shot('13-scale-fretboard');
    await tapKey('scale-mode-piano');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('scale-keyboard')), findsOneWidget);
    await shot('14-scale-keyboard');
    await tapKey('scale-mode-guitar');
    await tester.pumpAndSettle();
    await tapKey('scale-tuning-chip');
    await tester.pumpAndSettle();
    expect(find.byType(TuningScreen), findsOneWidget);
    await shot('15-tuning');
    await tapKey('tuning-preset-seven');
    await tester.pumpAndSettle();
    expect(settings.tuning.stringCount, 7);
    await tapKey('tuning-back');
    await tester.pumpAndSettle();
    await tapKey('scale-back');
    await tester.pumpAndSettle();
    await tapKey('detail-back');
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 6. Raga info sheet --------------------------------------------------------
    await tester.enterText(find.byKey(const Key('search-field')), 'mohanam');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('raga-row-mohanam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detail-info')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Janya raga'), findsOneWidget);
    await shot('16-raga-info');
    await tester.tap(find.widgetWithText(PillButton, 'Close').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detail-back')));
    await tester.pumpAndSettle();

    // 7. Listen -> demo -> analysis ---------------------------------------------
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    await shotLive('17-listen-idle');
    await tester.tap(find.byKey(const Key('listen-demo')));
    // The demo runs the real on-device model over ~9 s of synthesised audio.
    for (var i = 0; i < 200 && find.byType(AnalysisScreen).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
    expect(find.byKey(const Key('analysis-raga-name')), findsOneWidget);
    final ragaName = (tester.widget<Text>(find.byKey(const Key('analysis-raga-name'))).data ?? '');
    expect(ragaName, isNotEmpty);
    expect(find.textContaining('Detected Sa'), findsOneWidget);
    expect(find.byKey(const Key('prob-row-0')), findsOneWidget);
    await shot('18-analysis');
    final analysisScroll = find.descendant(of: find.byKey(const Key('analysis-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('avarohana-chart')), 160, scrollable: analysisScroll);
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('analysis-scroll')), const Offset(0, 230));
    await tester.pumpAndSettle();
    await shot('19-analysis-charts');
    await tester.tap(find.byKey(const Key('analysis-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await shot('20-analysis-dark');
    await tester.tap(find.byKey(const Key('analysis-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    // Open the recognised raga with the detected key, then come back.
    await tester.scrollUntilVisible(find.byKey(const Key('open-raga')), 200, scrollable: analysisScroll);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-raga')));
    await tester.pumpAndSettle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    await shot('21-recognised-raga-detail');
    await tester.tap(find.byKey(const Key('detail-back')));
    await tester.pumpAndSettle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('analysis-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    await shotLive('22-listen-again');
    await tester.tap(find.byKey(const Key('listen-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));

    // 8. About sheet + appearance -------------------------------------------------
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.tap(find.byTooltip('About RagaLens'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No account, no ads, no tracking'), findsOneWidget);
    await shot('23-about');
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.dark);
    await shot('24-about-dark');
    await tapKey('theme-light');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(settings.themeMode, ThemeMode.light);
    // close the sheet
    final scrollable = find.descendant(of: find.byType(SingleChildScrollView).last, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.widgetWithText(PillButton, 'Close'), 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PillButton, 'Close').last);
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 9. Preferences persisted to the store (on device this is a JSON file) -------
    final saved = await store.read();
    expect(saved['onboardingDone'], isTrue);
    expect(saved['keyPc'], 0);
    expect(saved['tuningId'], 'seven');
    await shot('25-home-after-flow');
    // ignore: avoid_print
    print('E2E OK: raga="$ragaName" saved=$saved');
  }, timeout: const Timeout(Duration(minutes: 25)));
}
