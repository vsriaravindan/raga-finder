import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/instruments.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/music.dart';
import '../../state/app_settings.dart';

class _Slide {
  const _Slide({required this.title, required this.body, required this.art});
  final String title;
  final String body;
  final Widget art;
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  static const _slides = [
    _Slide(
      title: 'Hear the raga.',
      body: 'Play or sing a phrase. RagaLens listens on your device and names the raga as you go. No account, no server, no audio leaves your phone.',
      art: _ListenArt(),
    ),
    _Slide(
      title: 'Find its chords.',
      body: 'Every chord is drawn from the raga’s own notes — triads, suspended, add, sixth, ninth, eleventh and thirteenth chords, with guitar and piano voicings.',
      art: _ChordArt(),
    ),
    _Slide(
      title: '951 ragas, offline.',
      body: 'Browse arohanam and avarohanam, change the key, explore the fretboard and keyboard, and tune your instrument from ukulele to 8-string.',
      art: _BrowseArt(),
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.nextPage(duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    } else {
      context.read<AppSettings>().completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final last = _page == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
              child: Row(
                children: [
                  const Wordmark(size: 24),
                  const Spacer(),
                  TextButton(
                    key: const Key('onboarding-skip'),
                    onPressed: () => context.read<AppSettings>().completeOnboarding(),
                    style: TextButton.styleFrom(foregroundColor: p.inkSoft),
                    child: Text('Skip', style: AppText.sans(context, size: 14, weight: FontWeight.w700, color: p.inkSoft)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _slides.length,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (context, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      children: [
                        Expanded(flex: 11, child: Center(child: s.art)),
                        const SizedBox(height: 8),
                        Text(s.title, textAlign: TextAlign.center, style: AppText.display(context, size: 41, weight: FontWeight.w600)),
                        const SizedBox(height: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Text(
                            s.body,
                            textAlign: TextAlign.center,
                            style: AppText.sans(context, size: 14.5, weight: FontWeight.w500, color: p.inkSoft, height: 1.6),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 4, 28, 22),
              child: Row(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _page ? 22 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _page ? p.gold : p.line,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Semantics(
                    button: true,
                    label: last ? 'Start listening' : 'Next',
                    child: Material(
                      key: const Key('onboarding-next'),
                      color: p.gold,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _next,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: last ? 26 : 30, vertical: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                last ? 'Start listening' : 'Next',
                                style: AppText.sans(
                                  context,
                                  size: 15,
                                  weight: FontWeight.w800,
                                  color: p.isDark ? const Color(0xFF1A1408) : Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                last ? Icons.graphic_eq_rounded : Icons.arrow_forward_rounded,
                                size: 19,
                                color: p.isDark ? const Color(0xFF1A1408) : Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ListenArt extends StatelessWidget {
  const _ListenArt();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 330,
        height: 330,
        child: Stack(
          alignment: Alignment.center,
          children: [
            for (final (d, a) in const [(320.0, 0.30), (252.0, 0.5), (186.0, 0.75), (124.0, 1.0)])
              Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.goldSoft.withValues(alpha: a),
                  border: Border.all(color: p.gold.withValues(alpha: 0.10 + 0.08 * a), width: 1),
                ),
              ),
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [p.gold, Color.lerp(p.gold, Colors.black, 0.16)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
                boxShadow: [BoxShadow(color: p.gold.withValues(alpha: 0.35), blurRadius: 22, offset: const Offset(0, 8))],
              ),
              child: Icon(Icons.graphic_eq_rounded, size: 34, color: p.isDark ? const Color(0xFF1A1408) : Colors.white),
            ),
            const Positioned(left: 0, top: 74, child: _SideSwaras(label: 'AROHANAM', swaras: 'S G₃ R₂ M₁ P N₃ S′', alignEnd: true)),
            const Positioned(right: 0, top: 74, child: _SideSwaras(label: 'AVAROHANAM', swaras: 'S′ N₃ P M₁ G₃ R₂ S')),
            Positioned(
              bottom: 12,
              child: Column(
                children: [
                  Text('Kalyani', style: AppText.display(context, size: 30, weight: FontWeight.w600)),
                  Text('on-device · as you play', style: AppText.sans(context, size: 11.5, weight: FontWeight.w700, color: p.inkSoft)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideSwaras extends StatelessWidget {
  const _SideSwaras({required this.label, required this.swaras, this.alignEnd = false});
  final String label;
  final String swaras;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: 84,
      child: Column(
        crossAxisAlignment: alignEnd ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          Text(label, style: AppText.label(context, size: 9.5)),
          const SizedBox(height: 6),
          for (final s in swaras.split(' '))
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: Text(
                s,
                style: AppText.display(context, size: 22, weight: FontWeight.w600, color: p.ink),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChordArt extends StatelessWidget {
  const _ChordArt();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final chords = [
      ('D', ['D', 'F#', 'A']),
      ('Dsus2', ['D', 'E', 'A']),
      ('D(add9)', ['D', 'F#', 'A', 'E']),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (final (name, notes) in chords)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: SoftCard(
                  width: 92,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
                  radius: 16,
                  color: p.surface,
                  border: Border.all(color: p.line),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(Icons.piano_rounded, size: 15, color: p.inkFaint),
                          GuitarGlyph(size: 15, color: p.inkFaint),
                        ],
                      ),
                      const SizedBox(height: 14),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(name, style: AppText.display(context, size: 24, weight: FontWeight.w600)),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final n in notes)
                            Container(
                              width: 13,
                              height: 13,
                              margin: const EdgeInsets.symmetric(horizontal: 2.5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(colorForPitchClass(const ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'].indexOf(n))),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        SoftCard(
          color: p.surface,
          radius: 18,
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
          border: Border.all(color: p.line),
          child: PianoKeyboard(
            lowMidi: 60,
            highMidi: 72,
            whiteKeyWidth: 40,
            height: 132,
            highlights: {
              62: PianoHighlight(top: 'R', bottom: 'D', color: Color(colorForPitchClass(2)), isRoot: true),
              64: PianoHighlight(top: '2', bottom: 'E', color: Color(colorForPitchClass(4))),
              69: PianoHighlight(top: '5', bottom: 'A', color: Color(colorForPitchClass(9))),
            },
          ),
        ),
      ],
    );
  }
}

class _BrowseArt extends StatelessWidget {
  const _BrowseArt();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const names = ['Kalyani', 'Dwijavanthi', 'Hamsanadam', 'Nalinakanthi', 'Mohanam'];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SoftCard(
          color: p.surface,
          radius: 22,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          border: Border.all(color: p.line),
          width: 300,
          child: Column(
            children: [
              for (var i = 0; i < names.length; i++)
                Container(
                  height: 50,
                  decoration: BoxDecoration(
                    border: i == names.length - 1 ? null : Border(top: BorderSide.none, bottom: BorderSide(color: p.line, width: 1)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          names[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.display(context, size: 23, weight: FontWeight.w500),
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.inkFaint, size: 20),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(color: p.goldSoft, borderRadius: BorderRadius.circular(20)),
          child: Text(
            '951 ragas · 72 melakartas · 200 heard by the AI',
            style: AppText.sans(context, size: 12, weight: FontWeight.w700, color: p.gold),
          ),
        ),
      ],
    );
  }
}
