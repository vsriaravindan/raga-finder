import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_settings.dart';

/// About & preferences sheet, opened from the home screen's info button.
class AboutSheet extends StatelessWidget {
  const AboutSheet({super.key});

  static Future<void> show(BuildContext context) {
    // Grab the settings before the sheet opens: if the theme changes while the
    // sheet is up, the opener's element is rebuilt and cannot be looked up again.
    final settings = context.read<AppSettings>();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChangeNotifierProvider<AppSettings>.value(
        value: settings,
        child: const AboutSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    final maxH = MediaQuery.sizeOf(context).height * 0.86;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: AppSheet(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Wordmark(size: 26),
                  const Spacer(),
                  Text('1.0.0', style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft)),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'On-device Carnatic raga recognition, scales and diatonic chords.',
                style: AppText.display(context, size: 27, weight: FontWeight.w600, height: 1.12),
              ),
              const SizedBox(height: 12),
              Text(
                'RagaLens listens through your microphone only while you are on the Listen screen. The raga model, the raga catalogue and your preferences all stay on this device. No account, no ads, no tracking, no network permission.',
                style: AppText.sans(context, size: 13.5, color: p.inkSoft, height: 1.55),
              ),
              const SizedBox(height: 18),
              const SectionLabel('Appearance'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final (mode, label) in const [(ThemeMode.system, 'System'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')])
                    ChoiceChip(
                      key: Key('theme-${mode.name}'),
                      label: Text(label),
                      selected: settings.themeMode == mode,
                      onSelected: (_) => settings.setThemeMode(mode),
                      showCheckmark: false,
                      selectedColor: p.goldSoft,
                      backgroundColor: p.surface,
                      side: BorderSide(color: settings.themeMode == mode ? p.gold : p.line),
                      labelStyle: AppText.sans(
                        context,
                        size: 13.5,
                        weight: FontWeight.w700,
                        color: settings.themeMode == mode ? p.gold : p.ink,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              const SectionLabel('How it listens'),
              const SizedBox(height: 8),
              _bullet(context, 'A YIN pitch tracker follows the melody at 16 kHz.'),
              _bullet(context, 'A 200-class neural network (about 80,000 weights) reads which swaras were sung ascending, descending and overall, relative to the detected Sa.'),
              _bullet(context, 'Scale-only recognition can confuse ragas that share a scale (for example a janya and its melakarta parent). The top five candidates are always shown.'),
              const SizedBox(height: 16),
              const SectionLabel('Sources & licences'),
              const SizedBox(height: 8),
              _bullet(context, 'Raga scales: Wikipedia, “List of Janya ragas” (CC BY-SA 4.0), cross-checked with the ragaexplorer-api fixtures.'),
              _bullet(context, 'Typefaces: Cormorant Garamond (Christian Thalmann) and Manrope (Mikhail Sharanda), SIL Open Font License 1.1.'),
              _bullet(context, 'All chord shapes and voicings are generated on the device.'),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('about-replay-intro'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        settings.resetOnboarding();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.ink,
                        side: BorderSide(color: p.line),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: const StadiumBorder(),
                      ),
                      child: Text('Replay intro', style: AppText.sans(context, size: 14, weight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PillButton(
                      key: const Key('about-close'),
                      label: 'Close',
                      onTap: () => Navigator.of(context).pop(),
                      expanded: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bullet(BuildContext context, String text) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7, right: 10),
            child: Container(width: 5, height: 5, decoration: BoxDecoration(color: p.gold, shape: BoxShape.circle)),
          ),
          Expanded(
            child: Text(text, style: AppText.sans(context, size: 13, color: p.inkSoft, height: 1.5)),
          ),
        ],
      ),
    );
  }
}
