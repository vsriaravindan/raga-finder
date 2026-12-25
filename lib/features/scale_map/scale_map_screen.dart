import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/instruments.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/music.dart';
import '../../domain/raga.dart';
import '../../engine/demo_synth.dart';
import '../../engine/tone_synth.dart';
import '../../services/sound_player.dart';
import '../../state/app_settings.dart';
import '../tuning/tuning_screen.dart';

enum ScaleInstrument { guitar, piano }

/// Scale visualisation: the raga's notes across the whole tuned fretboard or
/// three octaves of keyboard, with a legend tying swaras to note names.
class ScaleMapScreen extends StatefulWidget {
  const ScaleMapScreen({
    super.key,
    required this.raga,
    required this.keyPc,
    this.initialInstrument = ScaleInstrument.guitar,
    this.soundPlayerFactory,
  });

  final Raga raga;
  final int keyPc;
  final ScaleInstrument initialInstrument;
  final SoundPlayer Function()? soundPlayerFactory;

  @override
  State<ScaleMapScreen> createState() => _ScaleMapScreenState();
}

class _ScaleMapScreenState extends State<ScaleMapScreen> {
  late ScaleInstrument _instrument;
  SoundPlayer? _player;
  StreamSubscription<void>? _completedSub;
  bool _playing = false;

  Raga get raga => widget.raga;

  @override
  void initState() {
    super.initState();
    _instrument = widget.initialInstrument;
  }

  @override
  void dispose() {
    _completedSub?.cancel();
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _playScale() async {
    if (_playing) {
      await _player?.stop();
      if (mounted) setState(() => _playing = false);
      return;
    }
    final aro = RagaDemoSynth.lineMidis(raga.arohana, widget.keyPc, ascending: true);
    final ava = RagaDemoSynth.lineMidis(raga.avarohana, widget.keyPc, ascending: false);
    final wav = ToneSynth.sequenceWav([...aro, ...ava], noteSec: 0.34);
    final player = _player ??= (widget.soundPlayerFactory ?? DeviceSoundPlayer.new)();
    _completedSub ??= player.completed.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
    final started = await player.playWav(wav);
    if (!mounted) return;
    setState(() => _playing = started);
    if (started) {
      Future<void>.delayed(Duration(milliseconds: 340 * (aro.length + ava.length) + 900), () {
        if (mounted && _playing) setState(() => _playing = false);
      });
    }
  }

  Future<void> _openTuning() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TuningScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tuning = context.watch<AppSettings>().tuning;
    final notes = raga.scaleNotes(widget.keyPc);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('scale-back'),
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                  iconSize: 17,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                trailing: CircleIconButton(
                  key: const Key('scale-play'),
                  icon: _playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  tooltip: _playing ? 'Stop' : 'Hear arohanam and avarohanam',
                  iconSize: 20,
                  onTap: _playScale,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('scale-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                children: [
                  Text(raga.name, style: AppText.display(context, size: 42, weight: FontWeight.w600, height: 1.0)),
                  const SizedBox(height: 4),
                  Text(
                    'Scale in ${noteName(widget.keyPc)} · ${raga.typeLabel}',
                    style: AppText.sans(context, size: 13.5, weight: FontWeight.w700, color: p.inkSoft),
                  ),
                  const SizedBox(height: 16),
                  _Switch(
                    value: _instrument,
                    onChanged: (v) => setState(() => _instrument = v),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final n in notes) _NoteChip(offset: n.offset, note: n.note, keyPc: widget.keyPc),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_instrument == ScaleInstrument.guitar) ...[
                    _TuneRow(tuningLabel: tuning.fullLabel, onTap: _openTuning),
                    const SizedBox(height: 10),
                    SoftCard(
                      color: p.surface,
                      border: Border.all(color: p.line),
                      radius: 20,
                      padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
                      child: FretboardMap(
                        key: ValueKey('fretboard-${tuning.openMidi.join(',')}-${widget.keyPc}-${raga.id}'),
                        openMidi: tuning.openMidi,
                        keyPc: widget.keyPc,
                        scaleOffsets: raga.swaraOffsets,
                        maxFret: 14,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Frets 0–14 on ${tuning.fullLabel}. Ringed notes are Sa; dots are coloured by note letter and labelled with their Western name in ${noteName(widget.keyPc)}.',
                      style: AppText.sans(context, size: 12.5, color: p.inkFaint, height: 1.5),
                    ),
                  ] else ...[
                    SoftCard(
                      color: p.surface,
                      border: Border.all(color: p.line),
                      radius: 20,
                      padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: ColoredBox(
                          color: p.surfaceAlt,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: PianoKeyboard(
                              key: const Key('scale-keyboard'),
                              lowMidi: 48,
                              highMidi: 84,
                              whiteKeyWidth: 42,
                              height: 196,
                              centerMidi: 60 + widget.keyPc,
                              highlights: scaleHighlights(raga: raga, keyPc: widget.keyPc, lowMidi: 48, highMidi: 84),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Three octaves from C3. Ringed keys are Sa; each coloured key shows its swara name and note name in ${noteName(widget.keyPc)}. Pinch or scroll sideways to see the whole keyboard.',
                      style: AppText.sans(context, size: 12.5, color: p.inkFaint, height: 1.5),
                    ),
                  ],
                  const SizedBox(height: 18),
                  const SectionLabel('Arohanam · Avarohanam'),
                  const SizedBox(height: 8),
                  SwaraLineText(raga.arohana, size: 24),
                  const SizedBox(height: 6),
                  SwaraLineText(raga.avarohana, size: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.value, required this.onChanged});
  final ScaleInstrument value;
  final ValueChanged<ScaleInstrument> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget tab(ScaleInstrument v, Widget Function(Color color) icon, String label) {
      final selected = value == v;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            key: Key('scale-mode-${v.name}'),
            color: selected ? p.surface : Colors.transparent,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onChanged(v),
              child: Container(
                height: 42,
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon(selected ? p.ink : p.inkSoft),
                    const SizedBox(width: 8),
                    Text(label, style: AppText.sans(context, size: 14, weight: FontWeight.w800, color: selected ? p.ink : p.inkSoft)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.surfaceAlt, borderRadius: BorderRadius.circular(28)),
      child: Row(
        children: [
          tab(ScaleInstrument.guitar, (c) => GuitarGlyph(size: 18, color: c), 'Fretboard'),
          tab(ScaleInstrument.piano, (c) => Icon(Icons.piano_rounded, size: 18, color: c), 'Keyboard'),
        ],
      ),
    );
  }
}

class _NoteChip extends StatelessWidget {
  const _NoteChip({required this.offset, required this.note, required this.keyPc});
  final int offset;
  final String note;
  final int keyPc;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = Color(colorForPitchClass((keyPc + offset) % 12));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: offset == 0 ? p.gold : p.line, width: offset == 0 ? 1.4 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 9, height: 9, margin: const EdgeInsets.only(right: 7), decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          Text(note, style: AppText.sans(context, size: 13, weight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class _TuneRow extends StatelessWidget {
  const _TuneRow({required this.tuningLabel, required this.onTap});
  final String tuningLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      children: [
        const SectionLabel('Tuning'),
        const Spacer(),
        InkWell(
          key: const Key('scale-tuning-chip'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.62),
                  child: Text(
                    tuningLabel,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: p.inkSoft),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
