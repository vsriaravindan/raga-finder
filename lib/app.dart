import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'domain/raga_repository.dart';
import 'engine/raga_detector.dart';
import 'engine/raga_model.dart';
import 'features/home/home_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'services/mic_source.dart';
import 'services/sound_player.dart';
import 'state/app_settings.dart';

class RagaLensApp extends StatelessWidget {
  const RagaLensApp({
    super.key,
    required this.repository,
    required this.model,
    required this.settings,
    this.mic,
    this.soundPlayerFactory,
    this.enableOnboarding = true,
    this.clock,
  });

  final RagaRepository repository;
  final RagaModel model;
  final AppSettings settings;

  /// Injectable for tests; production uses the device microphone and player.
  final MicSource? mic;
  final SoundPlayer Function()? soundPlayerFactory;
  final bool enableOnboarding;

  /// Injectable clock so screenshots and tests get a fixed Raga of the Day.
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<RagaRepository>.value(value: repository),
        Provider<RagaDetector>(create: (_) => RagaDetector(model: model, catalog: repository)),
        ChangeNotifierProvider<AppSettings>.value(value: settings),
      ],
      child: Consumer<AppSettings>(
        builder: (context, s, _) {
          return MaterialApp(
            title: 'RagaLens',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(Brightness.light),
            darkTheme: buildAppTheme(Brightness.dark),
            themeMode: s.themeMode,
            home: !s.onboardingDone && enableOnboarding
                ? const OnboardingScreen()
                : HomeScreen(mic: mic, soundPlayerFactory: soundPlayerFactory, clock: clock),
            builder: (context, child) {
              final brightness = Theme.of(context).brightness;
              final palette = brightness == Brightness.dark ? Palette.dark : Palette.light;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: brightness == Brightness.dark ? Brightness.light : Brightness.dark,
                  statusBarBrightness: brightness,
                  systemNavigationBarColor: palette.bg,
                  systemNavigationBarIconBrightness: brightness == Brightness.dark ? Brightness.light : Brightness.dark,
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
          );
        },
      ),
    );
  }
}
