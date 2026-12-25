import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:raga_lens/app.dart';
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
    const e2eChannel = MethodChannel('ragalens/e2e');
    Future<void> shotLive(String name) async {
      // Log straight to logcat through the small bridge in MainActivity: the
      // integration_test binding buffers print() until the test finishes, so
      // print() markers are not visible to the host watcher in real time.
      try {
        await e2eChannel.invokeMethod<void>('log', 'SHOT:$name');
      } catch (_) {
        // Not on Android (widget-test tooling): fall back to stdout.
        // ignore: avoid_print
        print('RAGALENS_SHOT:$name');
      }
      // Hold this frame for ~1.7 s so the host watcher can grab it.
      await tester.pump(const Duration(milliseconds: 1700));
    }

    // A pumpAndSettle with a short, explicit timeout: the default is 10 minutes,
    // which makes a stuck animation look like a hung CI job.
    Future<void> settle() => tester.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 60),
        );

    Future<void> shot(String name) async {
      await settle();
      await shotLive(name);
    }

    Future<void> tapKey(String key) async {
      final f = find.byKey(Key(key));
      await tester.ensureVisible(f);
      await settle();
      await tester.tap(f);
      await settle();
    }

    Future<void> scrollTo(Key scrollKey, Key targetKey, {double delta = 180}) async {
      final scrollable = find.descendant(of: find.byKey(scrollKey), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(targetKey), delta, scrollable: scrollable);
      await settle();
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
    await settle();

    // 1. Onboarding ---------------------------------------------------------
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.text('Hear the raga.'), findsOneWidget);
    await shotLive('01-onboarding-hear');
    await tapKey('onboarding-next');
    await shot('02-onboarding-chords');
    await tapKey('onboarding-next');
    await shot('03-onboarding-browse');
    await tapKey('onboarding-next');
    await settle();

    // 2. Home + search --------------------------------------------------------
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('RAGA OF THE DAY'), findsOneWidget);
    expect(find.text('Search 951 ragas'), findsOneWidget);
    await shot('04-home');
    await tester.enterText(find.byKey(const Key('search-field')), 'nalinakanthi');
    await settle();
    await shot('05-home-search');

    // 3. Raga detail: key change, filter, empty state -------------------------
    await tester.tap(find.byKey(const Key('raga-row-nalinakanthi')));
    await settle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    expect(find.text('13 chords'), findsOneWidget);
    await shot('06-detail-nalinakanthi');
    await scrollTo(const Key('detail-scroll'), const Key('cat-suspended'));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await settle();
    expect(find.byKey(const Key('chord-sus2')), findsOneWidget);
    await shot('07-detail-suspended');
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await settle();
    expect(find.byKey(const Key('no-chords')), findsOneWidget);
    await shot('08-detail-empty-category');
    await tester.tap(find.byKey(const Key('cat-sixth')));
    await settle();
    // change key to C through the key sheet
    await scrollTo(const Key('detail-scroll'), const Key('key-box'), delta: -300);
    await tester.tap(find.byKey(const Key('key-box')));
    await settle();
    expect(find.text('Choose Sa'), findsOneWidget);
    await shot('09-key-picker');
    await tester.tap(find.byKey(const Key('key-option-0')));
    await settle();
    expect(settings.keyPc, 0);
    await tester.tap(find.byKey(const Key('root-tab-0')));
    await settle();
    await shot('10-detail-key-c');
    // put the key back to D so Dwijavanthi below opens in the key the
    // original screenshots use (D)
    await scrollTo(const Key('detail-scroll'), const Key('key-box'), delta: -300);
    await tester.tap(find.byKey(const Key('key-box')));
    await settle();
    await tester.tap(find.byKey(const Key('key-option-2')));
    await settle();
    expect(settings.keyPc, 2);
    // back to home
    await tester.tap(find.byKey(const Key('detail-back')));
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 4. Dwijavanthi -> D7sus4 voicings (guitar + piano) ----------------------
    await tester.enterText(find.byKey(const Key('search-field')), 'dwijavanthi');
    await settle();
    await tester.tap(find.byKey(const Key('raga-row-dwijavanthi')));
    await settle();
    await scrollTo(const Key('detail-scroll'), const Key('cat-suspended'));
    await tester.tap(find.byKey(const Key('cat-suspended')));
    await settle();
    await scrollTo(const Key('detail-scroll'), const Key('chord-7sus4'));
    await tester.tap(find.byKey(const Key('chord-7sus4')));
    await settle();
    expect(find.byType(VoicingsScreen), findsOneWidget);
    expect(find.text('D7sus4'), findsOneWidget);
    expect(find.text('D – G – A – C'), findsOneWidget);
    expect(find.byKey(const Key('guitar-voicing-0')), findsOneWidget);
    await shot('11-voicings-guitar');
    await tapKey('instrument-piano');
    await settle();
    expect(find.byKey(const Key('piano-voicing-0')), findsOneWidget);
    await shot('12-voicings-piano');
    await tapKey('voicings-back');
    await settle();

    // 5. Scale map: fretboard, keyboard, tuning --------------------------------
    await scrollTo(const Key('detail-scroll'), const Key('open-guitar-scale'), delta: -300);
    await tester.tap(find.byKey(const Key('open-guitar-scale')));
    await settle();
    expect(find.byType(ScaleMapScreen), findsOneWidget);
    await shot('13-scale-fretboard');
    await tapKey('scale-mode-piano');
    await settle();
    expect(find.byKey(const Key('scale-keyboard')), findsOneWidget);
    await shot('14-scale-keyboard');
    await tapKey('scale-mode-guitar');
    await settle();
    await tapKey('scale-tuning-chip');
    await settle();
    expect(find.byType(TuningScreen), findsOneWidget);
    await shot('15-tuning');
    await tapKey('tuning-preset-seven');
    await settle();
    expect(settings.tuning.stringCount, 7);
    await tapKey('tuning-back');
    await settle();
    await tapKey('scale-back');
    await settle();
    await tapKey('detail-back');
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 6. Raga info sheet --------------------------------------------------------
    await tester.enterText(find.byKey(const Key('search-field')), 'mohanam');
    await settle();
    await tester.tap(find.byKey(const Key('raga-row-mohanam')));
    await settle();
    await tester.tap(find.byKey(const Key('detail-info')));
    await settle();
    expect(find.textContaining('Janya raga'), findsOneWidget);
    await shot('16-raga-info');
    await tapKey('info-close');
    await tester.tap(find.byKey(const Key('detail-back')));
    await settle();

    // 7. Listen -> demo -> analysis ---------------------------------------------
    await tester.tap(find.byKey(const Key('home-listen')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    await shotLive('17-listen-idle');
    await tester.tap(find.byKey(const Key('listen-demo')));
    // The demo runs the real on-device model over ~9 s of synthesised audio.
    for (var i = 0; i < 250 && find.byType(AnalysisScreen).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if (find.byType(AnalysisScreen).evaluate().isEmpty) {
      final status = find.byKey(const Key('listen-status')).evaluate().isNotEmpty
          ? tester.widget<Text>(find.byKey(const Key('listen-status'))).data
          : 'listen screen not found';
      fail('Analysis screen did not open after the demo (listen status: $status)');
    }
    await settle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
    expect(find.byKey(const Key('analysis-raga-name')), findsOneWidget);
    final ragaName = (tester.widget<Text>(find.byKey(const Key('analysis-raga-name'))).data ?? '');
    expect(ragaName, isNotEmpty);
    expect(find.textContaining('Detected Sa'), findsOneWidget);
    expect(find.byKey(const Key('prob-row-0')), findsOneWidget);
    await shot('18-analysis');
    final analysisScroll = find.descendant(of: find.byKey(const Key('analysis-scroll')), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('avarohana-chart')), 160, scrollable: analysisScroll);
    await settle();
    await tester.drag(find.byKey(const Key('analysis-scroll')), const Offset(0, 230));
    await settle();
    await shot('19-analysis-charts');
    await tester.tap(find.byKey(const Key('analysis-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await shot('20-analysis-dark');
    await tester.tap(find.byKey(const Key('analysis-theme')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settle();

    // Open the recognised raga with the detected key, then come back.
    await tester.scrollUntilVisible(find.byKey(const Key('open-raga')), 200, scrollable: analysisScroll);
    await settle();
    await tester.tap(find.byKey(const Key('open-raga')));
    await settle();
    expect(find.byType(RagaDetailScreen), findsOneWidget);
    await shot('21-recognised-raga-detail');
    await tester.tap(find.byKey(const Key('detail-back')));
    await settle();
    expect(find.byType(AnalysisScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('analysis-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(ListenScreen), findsOneWidget);
    expect(find.text('Tap to listen'), findsOneWidget);
    await shotLive('22-listen-again');
    await tester.tap(find.byKey(const Key('listen-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));

    // 8. About sheet + appearance -------------------------------------------------
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.tap(find.byTooltip('About RagaLens'));
    await settle();
    expect(find.textContaining('No account, no ads, no tracking'), findsOneWidget);
    await shot('23-about');
    await tester.tap(find.byKey(const Key('theme-dark')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settle();
    expect(settings.themeMode, ThemeMode.dark);
    await shot('24-about-dark');
    await tapKey('theme-light');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await settle();
    expect(settings.themeMode, ThemeMode.light);
    // close the sheet
    await tapKey('about-close');
    await settle();
    expect(find.byType(HomeScreen), findsOneWidget);

    // 9. Preferences persisted to the store (on device this is a JSON file) -------
    final saved = await store.read();
    expect(saved['onboardingDone'], isTrue);
    expect(saved['keyPc'], 2);
    expect(saved['tuningId'], 'seven');
    await shot('25-home-after-flow');
    // ignore: avoid_print
    print('E2E OK: raga="$ragaName" saved=$saved');
  }, timeout: const Timeout(Duration(minutes: 25)));
}
