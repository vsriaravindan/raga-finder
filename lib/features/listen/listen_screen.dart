import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/raga_repository.dart';
import '../../engine/raga_detector.dart';
import '../../services/mic_source.dart';
import '../../services/sound_player.dart';
import '../../state/app_settings.dart';
import '../../state/recognition_controller.dart';
import '../analysis/analysis_screen.dart';

/// "Raga Finder AI" listening screen: live ripples, the current best
/// candidate's arohanam/avarohanam and top-3 probabilities.
class ListenScreen extends StatefulWidget {
  const ListenScreen({
    super.key,
    this.mic,
    this.soundPlayerFactory,
    this.controller,
  });

  final MicSource? mic;
  final SoundPlayer Function()? soundPlayerFactory;

  /// Injectable for tests; when null the screen owns a controller.
  final RecognitionController? controller;

  @override
  State<ListenScreen> createState() => _ListenScreenState();
}

class _ListenScreenState extends State<ListenScreen>
    with SingleTickerProviderStateMixin {
  late RecognitionController _controller;
  late MicSource _mic;
  bool _ownsMic = false;
  late AnimationController _pulse;
  bool _openingAnalysis = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    final detector = context.read<RagaDetector>();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _mic = widget.controller!.mic ?? widget.mic ?? DeviceMicSource();
    } else {
      final given = widget.mic;
      if (given != null) {
        _mic = given;
      } else {
        _mic = DeviceMicSource();
        _ownsMic = true;
      }
      _controller = RecognitionController(detector: detector, mic: _mic);
    }
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    if (widget.controller == null) {
      _controller.dispose();
      if (_ownsMic) _mic.dispose();
    }
    _pulse.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    if (_controller.phase == RecognitionPhase.done &&
        _controller.outcome != null &&
        !_openingAnalysis) {
      _openingAnalysis = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _openAnalysis());
    }
  }

  Future<void> _openAnalysis() async {
    if (!mounted) return;
    final outcome = _controller.outcome;
    if (outcome == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisScreen(
          outcome: outcome,
          repository: context.read<RagaRepository>(),
          soundPlayerFactory: widget.soundPlayerFactory,
        ),
      ),
    );
    _openingAnalysis = false;
    if (mounted) _controller.reset();
  }

  void _onMicTap() {
    switch (_controller.phase) {
      case RecognitionPhase.idle:
      case RecognitionPhase.error:
        _controller.startListening();
      case RecognitionPhase.listening:
        _controller.stopAndAnalyze();
      case RecognitionPhase.analyzing:
      case RecognitionPhase.done:
        break;
    }
  }

  void _close() {
    _controller.cancel();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    final phase = _controller.phase;
    final listening = phase == RecognitionPhase.listening;
    final analyzing = phase == RecognitionPhase.analyzing;
    final live = _controller.live;
    final best = live?.best;

    final title = switch (phase) {
      RecognitionPhase.listening => 'Listening…',
      RecognitionPhase.analyzing => 'Reading the raga…',
      RecognitionPhase.error => 'Couldn’t listen',
      _ => 'Tap to listen',
    };
    final subtitle = switch (phase) {
      RecognitionPhase.listening =>
        'Tap the microphone when you are ready to analyse',
      RecognitionPhase.analyzing => 'Tracing the swaras on this device',
      RecognitionPhase.error =>
        _controller.errorMessage ?? 'Something went wrong. Try again.',
      _ => 'Play or sing a phrase. RagaLens names the raga as you go — nothing leaves your phone.',
    };

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('listen-close'),
                  icon: Icons.close_rounded,
                  tooltip: 'Close',
                  iconSize: 20,
                  onTap: _close,
                ),
                trailing: CircleIconButton(
                  key: const Key('listen-theme'),
                  icon: Theme.of(context).brightness == Brightness.dark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  tooltip: 'Switch appearance',
                  iconSize: 19,
                  onTap: () =>
                      settings.toggleTheme(Theme.of(context).brightness),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              key: const Key('listen-status'),
              textAlign: TextAlign.center,
              style: AppText.display(
                context,
                size: 30,
                weight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 44),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                style: AppText.sans(
                  context,
                  size: 13,
                  color: phase == RecognitionPhase.error ? p.warn : p.inkSoft,
                  height: 1.45,
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final h = constraints.maxHeight;
                  // On short viewports (small phones, the keyboard sliding in or
                  // out) shrink the ripple and let the column scroll instead of
                  // ever overflowing.
                  final byHeight = math.max(138.0, h - 230.0);
                  final rippleSize = math
                      .min(math.min(w - 168, 250.0), byHeight)
                      .clamp(138.0, 250.0);
                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: h),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              height: rippleSize + 44,
                              width: w,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  AnimatedBuilder(
                                    animation: _pulse,
                                    builder: (context, _) => CustomPaint(
                                      size: Size.square(rippleSize),
                                      painter: _RipplePainter(
                                        progress: _pulse.value,
                                        active: listening || analyzing,
                                        palette: p,
                                        strength: best?.probability ?? 0.5,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 14,
                                    child: _SwaraColumn(
                                      key: const Key('listen-arohana'),
                                      label: 'AROHANAM',
                                      tokens: best?.raga.arohana
                                          .map((s) => s.token)
                                          .toList(),
                                      alignEnd: true,
                                    ),
                                  ),
                                  Positioned(
                                    right: 14,
                                    child: _SwaraColumn(
                                      key: const Key('listen-avarohana'),
                                      label: 'AVAROHANAM',
                                      tokens: best?.raga.avarohana
                                          .map((s) => s.token)
                                          .toList(),
                                      alignEnd: false,
                                    ),
                                  ),
                                  Semantics(
                                    button: true,
                                    label: listening
                                        ? 'Analyse now'
                                        : 'Start listening',
                                    child: GestureDetector(
                                      key: const Key('listen-mic'),
                                      onTap: _onMicTap,
                                      behavior: HitTestBehavior.opaque,
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 250,
                                        ),
                                        width: 86,
                                        height: 86,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            colors: listening
                                                ? [
                                                    p.ink,
                                                    Color.lerp(
                                                      p.ink,
                                                      p.gold,
                                                      0.25,
                                                    )!,
                                                  ]
                                                : [
                                                    p.gold,
                                                    Color.lerp(
                                                      p.gold,
                                                      Colors.black,
                                                      0.18,
                                                    )!,
                                                  ],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color:
                                                  (listening ? p.ink : p.gold)
                                                      .withValues(alpha: 0.28),
                                              blurRadius: 26,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        child: Center(
                                          child: analyzing
                                              ? SizedBox(
                                                  width: 28,
                                                  height: 28,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2.6,
                                                        color: p.isDark
                                                            ? const Color(
                                                                0xFF1A1408,
                                                              )
                                                            : Colors.white,
                                                      ),
                                                )
                                              : Icon(
                                                  listening
                                                      ? Icons.graphic_eq_rounded
                                                      : Icons.mic_rounded,
                                                  size: 36,
                                                  color: p.isDark
                                                      ? const Color(0xFF1A1408)
                                                      : Colors.white,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            _LiveResults(
                              detection: live,
                              listening: listening,
                              analyzing: analyzing,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (!listening && !analyzing)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextButton.icon(
                  key: const Key('listen-demo'),
                  onPressed: () => _controller.runDemo(),
                  icon: Icon(
                    Icons.auto_awesome_rounded,
                    size: 17,
                    color: p.gold,
                  ),
                  label: Text(
                    'Try a demo phrase',
                    style: AppText.sans(
                      context,
                      size: 14,
                      weight: FontWeight.w800,
                      color: p.gold,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(30, 0, 30, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_outline_rounded, size: 14, color: p.inkFaint),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Runs entirely on this device. Recordings are never saved or uploaded.',
                      textAlign: TextAlign.center,
                      style: AppText.sans(
                        context,
                        size: 11.5,
                        color: p.inkFaint,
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

class _RipplePainter extends CustomPainter {
  _RipplePainter({
    required this.progress,
    required this.active,
    required this.palette,
    required this.strength,
  });

  final double progress;
  final bool active;
  final Palette palette;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final c = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    final base = p.gold.withValues(alpha: p.isDark ? 0.22 : 0.16);
    const rings = 5;
    for (var i = 0; i < rings; i++) {
      final phase = active ? (progress + i / rings) % 1.0 : i / rings;
      final r = maxR * (0.30 + 0.70 * phase);
      final opacity = active
          ? (1 - phase) * (0.42 + 0.28 * strength.clamp(0.0, 1.0))
          : (0.55 - 0.35 * phase);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = p.gold.withValues(
            alpha: (opacity * (p.isDark ? 0.55 : 0.42)).clamp(0.0, 1.0),
          )
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = base
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }
    // soft centre glow
    canvas.drawCircle(
      c,
      54,
      Paint()
        ..shader = RadialGradient(
          colors: [
            p.isDark ? p.surface : Colors.white,
            (p.isDark ? p.surface : Colors.white).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: 54)),
    );
  }

  @override
  bool shouldRepaint(covariant _RipplePainter old) =>
      old.progress != progress ||
      old.active != active ||
      old.palette != palette ||
      old.strength != strength;
}

class _SwaraColumn extends StatelessWidget {
  const _SwaraColumn({
    super.key,
    required this.label,
    required this.tokens,
    required this.alignEnd,
  });

  final String label;
  final List<String>? tokens;
  final bool alignEnd;

  String _display(String token) {
    if (token == "S'") return 'S\u2032';
    if (token == 'S' || token == 'P') return token;
    return token;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final list = tokens ?? const <String>[];
    return SizedBox(
      width: 86,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(label, style: AppText.label(context, size: 9.5)),
          const SizedBox(height: 6),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                '—',
                style: AppText.display(context, size: 24, color: p.inkFaint),
              ),
            )
          else
            for (final t in list.take(9))
              Padding(
                padding: const EdgeInsets.only(bottom: 1),
                child: Text(
                  _display(t),
                  style: AppText.display(
                    context,
                    size: 23,
                    weight: FontWeight.w600,
                    color: t == 'S' || t == "S'" ? p.gold : p.ink,
                    height: 1.02,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _LiveResults extends StatelessWidget {
  const _LiveResults({
    required this.detection,
    required this.listening,
    required this.analyzing,
  });

  final RagaDetection? detection;
  final bool listening;
  final bool analyzing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final top = detection?.top ?? const <RagaScore>[];
    if (top.isEmpty) {
      return Column(
        children: [
          Text(
            listening
                ? 'Listening for a melody…'
                : analyzing
                ? 'Reading the phrase…'
                : 'Arohanam and avarohanam appear here',
            style: AppText.sans(
              context,
              size: 13,
              weight: FontWeight.w600,
              color: p.inkFaint,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: p.goldSoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              listening
                  ? 'Sing or play arohanam and avarohanam'
                  : 'Tip: hold a steady Sa',
              style: AppText.sans(
                context,
                size: 12,
                weight: FontWeight.w700,
                color: p.gold,
              ),
            ),
          ),
        ],
      );
    }
    final best = top.first;
    return Column(
      key: const Key('listen-results'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                best.raga.name,
                key: const Key('live-top-raga'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.display(
                  context,
                  size: 30,
                  weight: FontWeight.w600,
                  height: 1.0,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${(best.probability * 100).clamp(0, 99.9).toStringAsFixed(0)}%',
              style: AppText.sans(
                context,
                size: 16,
                weight: FontWeight.w800,
                color: p.gold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final s in top.skip(1).take(2))
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  s.raga.name,
                  style: AppText.display(
                    context,
                    size: 18,
                    weight: FontWeight.w500,
                    color: p.inkSoft,
                    height: 1.0,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${(s.probability * 100).toStringAsFixed(0)}%',
                  style: AppText.sans(
                    context,
                    size: 11.5,
                    weight: FontWeight.w700,
                    color: p.inkSoft,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
