import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/music.dart';
import '../../domain/raga.dart';
import '../../domain/raga_repository.dart';
import '../../domain/swara.dart';
import '../../engine/wav.dart';
import '../../services/sound_player.dart';
import '../../state/app_settings.dart';
import '../../state/recognition_controller.dart';
import '../raga_detail/raga_detail_screen.dart';

/// Result screen after a listening pass: raga probabilities, the waveform
/// coloured by what was heard, and arohanam/avarohanam swara usage charts.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({
    super.key,
    required this.outcome,
    required this.repository,
    this.soundPlayerFactory,
  });

  final RecognitionOutcome outcome;
  final RagaRepository repository;
  final SoundPlayer Function()? soundPlayerFactory;

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  SoundPlayer? _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  bool _playing = false;
  bool _playbackFailed = false;
  Duration _position = Duration.zero;
  late final Duration _duration;
  late final List<RagaSegment> _segments;
  Uint8List? _wav;

  RecognitionOutcome get outcome => widget.outcome;

  @override
  void initState() {
    super.initState();
    _duration = Duration(milliseconds: (outcome.durationSec * 1000).round());
    _segments = outcome.segments(widget.repository);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    unawaited(_player?.dispose());
    super.dispose();
  }

  SoundPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final pl = (widget.soundPlayerFactory ?? DeviceSoundPlayer.new)();
    _player = pl;
    _subs.add(pl.positions.listen((d) {
      if (mounted) setState(() => _position = d > _duration ? _duration : d);
    }));
    _subs.add(pl.playing.listen((v) {
      if (mounted) setState(() => _playing = v);
    }));
    _subs.add(pl.completed.listen((_) {
      if (mounted) {
        setState(() {
          _playing = false;
          _position = Duration.zero;
        });
      }
    }));
    return pl;
  }

  Future<void> _togglePlay() async {
    if (_playing) {
      await _player?.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    _wav ??= wavFromPcm16(outcome.pcm, outcome.sampleRate);
    final ok = await _ensurePlayer().playWav(_wav!);
    if (!mounted) return;
    setState(() {
      _playing = ok;
      _playbackFailed = !ok;
    });
  }

  Future<void> _skip(int seconds) async {
    final target = _position + Duration(seconds: seconds);
    final clamped = target < Duration.zero ? Duration.zero : (target > _duration ? _duration : target);
    setState(() => _position = clamped);
    if (_playing) await _player?.seek(clamped);
  }

  Future<void> _openRaga() async {
    final best = outcome.detection.best;
    if (best == null) return;
    await _player?.stop();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RagaDetailScreen(
          raga: best.raga,
          initialKeyPc: outcome.detection.tonicPc,
          soundPlayerFactory: widget.soundPlayerFactory,
        ),
      ),
    );
  }

  static String _clock(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    final detection = outcome.detection;
    final top = detection.top;
    final best = top.first;
    final raga = best.raga;
    final progress = _duration.inMilliseconds == 0 ? 0.0 : (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('analysis-back'),
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Listen again',
                  iconSize: 17,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                trailing: CircleIconButton(
                  key: const Key('analysis-theme'),
                  icon: Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                  tooltip: 'Switch appearance',
                  iconSize: 19,
                  onTap: () => settings.toggleTheme(Theme.of(context).brightness),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('analysis-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                children: [
                  Text(
                    raga.name,
                    key: const Key('analysis-raga-name'),
                    style: AppText.display(context, size: 46, weight: FontWeight.w600, height: 1.0),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: p.goldSoft, borderRadius: BorderRadius.circular(20)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.tune_rounded, size: 13, color: p.gold),
                            const SizedBox(width: 5),
                            Text(
                              'Detected Sa ≈ ${noteName(detection.tonicPc)}',
                              key: const Key('analysis-tonic'),
                              style: AppText.sans(context, size: 12, weight: FontWeight.w800, color: p.gold),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${(best.probability * 100).toStringAsFixed(0)}% confidence',
                        style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // ---- Waveform & playback -------------------------------------
                  SoftCard(
                    color: p.surfaceAlt,
                    radius: 22,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 124,
                          width: double.infinity,
                          child: CustomPaint(
                            key: const Key('analysis-waveform'),
                            painter: _WaveformPainter(
                              waveform: outcome.waveform,
                              segments: _segments,
                              durationSec: outcome.durationSec,
                              palette: p,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: Stack(
                            children: [
                              Container(height: 4, color: p.surfaceStrong),
                              FractionallySizedBox(
                                widthFactor: progress.toDouble(),
                                child: Container(height: 4, color: p.gold),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            SizedBox(
                              width: 40,
                              child: Text(_clock(_position), style: AppText.sans(context, size: 12, weight: FontWeight.w700, color: p.inkSoft)),
                            ),
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  IconButton(
                                    key: const Key('analysis-back-5'),
                                    onPressed: () => _skip(-5),
                                    tooltip: 'Back 5 seconds',
                                    icon: Icon(Icons.replay_5_rounded, size: 24, color: p.inkSoft),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  const SizedBox(width: 8),
                                  Semantics(
                                    button: true,
                                    label: _playing ? 'Pause recording' : 'Play recording',
                                    child: Material(
                                      key: const Key('analysis-play'),
                                      color: p.gold,
                                      shape: const CircleBorder(),
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        onTap: _togglePlay,
                                        customBorder: const CircleBorder(),
                                        child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: Icon(
                                            _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                            size: 28,
                                            color: p.isDark ? const Color(0xFF1A1408) : Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    key: const Key('analysis-forward-5'),
                                    onPressed: () => _skip(5),
                                    tooltip: 'Forward 5 seconds',
                                    icon: Icon(Icons.forward_5_rounded, size: 24, color: p.inkSoft),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 40,
                              child: Text(
                                _clock(_duration),
                                textAlign: TextAlign.right,
                                style: AppText.sans(context, size: 12, weight: FontWeight.w700, color: p.inkSoft),
                              ),
                            ),
                          ],
                        ),
                        if (_playbackFailed)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Playback is not available on this device.',
                              style: AppText.sans(context, size: 11.5, color: p.inkFaint),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  // ---- Raga probabilities --------------------------------------
                  SoftCard(
                    color: p.surface,
                    border: Border.all(color: p.line),
                    radius: 22,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SectionLabel('Raga probabilities'),
                        const SizedBox(height: 14),
                        for (var i = 0; i < top.length; i++)
                          _ProbabilityRow(
                            key: Key('prob-row-$i'),
                            name: top[i].raga.name,
                            probability: top[i].probability,
                            top: i == 0,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _UsageCard(
                    key: const Key('arohana-card'),
                    title: 'Arohanam',
                    chartKey: const Key('arohana-chart'),
                    values: detection.ascDisplay,
                    members: raga.arohanaMask,
                  ),
                  const SizedBox(height: 14),
                  _UsageCard(
                    key: const Key('avarohana-card'),
                    title: 'Avarohanam',
                    chartKey: const Key('avarohana-chart'),
                    values: detection.descDisplay,
                    members: raga.avarohanaMask,
                  ),
                  const SizedBox(height: 22),
                  PillButton(
                    key: const Key('open-raga'),
                    label: 'Open raga & chords',
                    icon: Icons.music_note_rounded,
                    expanded: true,
                    onTap: _openRaga,
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: TextButton(
                      key: const Key('analysis-again'),
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: TextButton.styleFrom(foregroundColor: p.inkSoft),
                      child: Text('Listen again', style: AppText.sans(context, size: 14, weight: FontWeight.w700, color: p.inkSoft)),
                    ),
                  ),
                  Center(
                    child: Text(
                      'Scale-only recognition can confuse ragas that share a scale. The top five candidates are shown above; open the raga to pick chords and a key.',
                      textAlign: TextAlign.center,
                      style: AppText.sans(context, size: 11.5, color: p.inkFaint, height: 1.5),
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

int stableHash(String s) {
  var h = 0;
  for (final c in s.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return h;
}

const List<int> _segmentPalette = [
  0xFFD99B2B,
  0xFFC9627A,
  0xFF3E8E7E,
  0xFF8A63C9,
  0xFF4F8FBF,
  0xFF5E9E57,
  0xFFC54F4F,
  0xFFB5651D,
];

Color _segmentColor(Raga raga) => Color(_segmentPalette[stableHash(raga.id) % _segmentPalette.length]);

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({required this.waveform, required this.segments, required this.durationSec, required this.palette});

  final List<double> waveform;
  final List<RagaSegment> segments;
  final double durationSec;
  final Palette palette;

  Color _colorAt(double t) {
    for (final s in segments) {
      if (t >= s.fromSec && t <= s.toSec && s.toSec > s.fromSec) return _segmentColor(s.raga);
    }
    return const Color(0xFFD99B2B);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = palette;
    final w = size.width;
    final h = size.height;
    final mid = h * 0.58;
    final maxAmp = h * 0.36;
    final total = durationSec > 0 ? durationSec : (waveform.length / 24.0);
    if (total <= 0 || waveform.isEmpty) return;

    final barCount = math.min(150, math.max(36, (w / 2.7).floor()));
    final per = waveform.length / barCount;
    var peak = 0.0001;
    for (final v in waveform) {
      if (v > peak) peak = v;
    }
    final step = w / barCount;
    final barW = math.max(1.4, step * 0.58);

    for (var b = 0; b < barCount; b++) {
      final from = (b * per).floor();
      final to = math.min(waveform.length, ((b + 1) * per).ceil());
      var sum = 0.0;
      var cnt = 0;
      for (var i = from; i < to; i++) {
        sum += waveform[i] * waveform[i];
        cnt++;
      }
      final rms = cnt == 0 ? 0.0 : math.sqrt(sum / cnt);
      final norm = (rms / peak).clamp(0.0, 1.0);
      final bh = 2.5 + norm * maxAmp * 1.8;
      final t = ((b + 0.5) / barCount) * total;
      final color = _colorAt(t);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(b * step + step / 2, mid), width: barW, height: bh.clamp(2.5, h - 8)),
        Radius.circular(barW / 2),
      );
      canvas.drawRRect(rect, Paint()..color = color.withValues(alpha: 0.42 + 0.5 * norm));
    }

    // soft top/bottom fades
    final fadeRect = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      fadeRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.surfaceAlt.withValues(alpha: 0.55), p.surfaceAlt.withValues(alpha: 0.0), p.surfaceAlt.withValues(alpha: 0.55)],
          stops: const [0.0, 0.35, 1.0],
        ).createShader(fadeRect),
    );
    canvas.drawLine(Offset(0, mid), Offset(w, mid), Paint()..color = p.line.withValues(alpha: 0.0));

    // segment labels & thin dividers
    for (final s in segments) {
      final x0 = (s.fromSec / total).clamp(0.0, 1.0) * w;
      final x1 = (s.toSec / total).clamp(0.0, 1.0) * w;
      if (x0 > 4) {
        canvas.drawLine(Offset(x0, 4), Offset(x0, h - 4), Paint()..color = p.surfaceAlt.withValues(alpha: 0.9)..strokeWidth = 2.0);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: s.raga.name,
          style: TextStyle(
            fontFamily: AppText.sansFamily,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: p.ink,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: math.max(0, w));
      if (x1 - x0 >= tp.width + 14 && x0 + tp.width + 10 < w) {
        tp.paint(canvas, Offset(x0 + 7, 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter old) =>
      old.waveform != waveform || old.segments != segments || old.palette != palette;
}

class _ProbabilityRow extends StatelessWidget {
  const _ProbabilityRow({super.key, required this.name, required this.probability, required this.top});

  final String name;
  final double probability;
  final bool top;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        children: [
          SizedBox(
            width: 122,
            child: Text(
              name,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.display(context, size: 21, weight: top ? FontWeight.w600 : FontWeight.w500, height: 1.1),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Container(height: 11, color: p.surfaceStrong),
                  FractionallySizedBox(
                    widthFactor: probability.clamp(0.0, 1.0).toDouble(),
                    child: Container(
                      height: 11,
                      decoration: BoxDecoration(
                        color: top ? p.ok : p.gold.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 38,
            child: Text(
              '${(probability * 100).toStringAsFixed(0)}%',
              textAlign: TextAlign.right,
              style: AppText.sans(context, size: 12, weight: FontWeight.w800, color: p.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({super.key, required this.title, required this.chartKey, required this.values, required this.members});

  final String title;
  final Key chartKey;
  final List<double> values;
  final List<bool> members;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SoftCard(
      color: p.surface,
      border: Border.all(color: p.line),
      radius: 22,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(title),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendDot(p.ok),
                  const SizedBox(width: 5),
                  Text('in this ${title.toLowerCase()}', style: AppText.sans(context, size: 11.5, weight: FontWeight.w600, color: p.inkSoft)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendDot(p.gold.withValues(alpha: 0.55)),
                  const SizedBox(width: 5),
                  Text('other swaras', style: AppText.sans(context, size: 11.5, weight: FontWeight.w600, color: p.inkSoft)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 128,
            child: Semantics(
              key: chartKey,
              label: '$title usage chart',
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 13; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.2),
                        child: Column(
                          children: [
                            Expanded(
                              child: LayoutBuilder(
                                builder: (context, c) {
                                  final v = i < values.length ? values[i].clamp(0.0, 1.0) : 0.0;
                                  final h = v < 0.03 ? 3.0 : c.maxHeight * v;
                                  return Align(
                                    alignment: Alignment.bottomCenter,
                                    child: Container(
                                      height: h,
                                      decoration: BoxDecoration(
                                        color: (i < members.length && members[i]) ? p.ok : p.gold.withValues(alpha: 0.5),
                                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                Swara.positionLabels[i],
                                style: AppText.sans(
                                  context,
                                  size: 9.5,
                                  weight: i == 0 || i == 12 ? FontWeight.w800 : FontWeight.w600,
                                  color: i == 0 || i == 12 ? p.gold : p.inkSoft,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color c) => Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)));
}
