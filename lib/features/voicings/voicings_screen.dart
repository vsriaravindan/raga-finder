import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/instruments.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/chord.dart';
import '../../domain/guitar_voicings.dart';
import '../../domain/music.dart';
import '../../domain/piano_voicings.dart';
import '../../domain/raga.dart';
import '../../domain/tuning.dart';
import '../../engine/tone_synth.dart';
import '../../services/sound_player.dart';
import '../../state/app_settings.dart';
import '../tuning/tuning_screen.dart';

enum VoicingInstrument { guitar, piano }

class VoicingsScreen extends StatefulWidget {
  const VoicingsScreen({
    super.key,
    required this.raga,
    required this.chord,
    required this.keyPc,
    this.soundPlayerFactory,
  });

  final Raga raga;
  final Chord chord;
  final int keyPc;
  final SoundPlayer Function()? soundPlayerFactory;

  @override
  State<VoicingsScreen> createState() => _VoicingsScreenState();
}

class _VoicingsScreenState extends State<VoicingsScreen> {
  VoicingInstrument _instrument = VoicingInstrument.guitar;
  SoundPlayer? _player;
  StreamSubscription<void>? _completedSub;
  String? _playingKey;

  String? _guitarCacheKey;
  List<GuitarVoicing> _guitarCache = const [];
  String? _pianoCacheKey;
  List<PianoVoicing> _pianoCache = const [];

  Chord get chord => widget.chord;

  @override
  void dispose() {
    _completedSub?.cancel();
    unawaited(_player?.dispose());
    super.dispose();
  }

  SoundPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final p = (widget.soundPlayerFactory ?? DeviceSoundPlayer.new)();
    _player = p;
    _completedSub = p.completed.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
    return p;
  }

  List<GuitarVoicing> _guitarFor(InstrumentTuning tuning) {
    final key = '${tuning.openMidi.join(',')}|${chord.rootPc}|${chord.template.suffix}';
    if (_guitarCacheKey != key) {
      _guitarCacheKey = key;
      _guitarCache = guitarVoicings(chord: chord, openMidi: tuning.openMidi);
    }
    return _guitarCache;
  }

  List<PianoVoicing> _pianoFor() {
    final key = '${chord.rootPc}|${chord.template.suffix}';
    if (_pianoCacheKey != key) {
      _pianoCacheKey = key;
      _pianoCache = pianoVoicings(chord, maxVoicings: chord.tones.length >= 4 ? 4 : 3);
    }
    return _pianoCache;
  }

  Future<void> _play(String key, List<int> midis) async {
    if (_playingKey == key) {
      await _player?.stop();
      if (mounted) setState(() => _playingKey = null);
      return;
    }
    final wav = ToneSynth.chordWav(midis);
    final started = await _ensurePlayer().playWav(wav);
    if (!mounted) return;
    setState(() => _playingKey = started ? key : null);
    if (started) {
      Future<void>.delayed(const Duration(milliseconds: 2400), () {
        if (mounted && _playingKey == key) setState(() => _playingKey = null);
      });
    }
  }

  Future<void> _openTuning() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const TuningScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    final tuning = settings.tuning;
    final guitar = _guitarFor(tuning);
    final piano = _pianoFor();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('voicings-back'),
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                  iconSize: 17,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                trailing: CircleIconButton(
                  key: const Key('open-tuning'),
                  icon: Icons.tune_rounded,
                  tooltip: 'Tuning',
                  iconSize: 19,
                  onTap: _openTuning,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('voicings-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
                children: [
                  Text(chord.name, style: AppText.display(context, size: 46, weight: FontWeight.w600, height: 1.0)),
                  const SizedBox(height: 6),
                  Text(
                    chord.notesLine,
                    key: const Key('chord-notes-line'),
                    style: AppText.sans(context, size: 15.5, weight: FontWeight.w700, color: p.inkSoft, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${chord.category.label} · ${chord.degreesLabel} · from ${widget.raga.name} in ${noteName(widget.keyPc)}',
                    style: AppText.sans(context, size: 12.5, weight: FontWeight.w600, color: p.inkFaint),
                  ),
                  const SizedBox(height: 18),
                  _InstrumentSwitch(
                    value: _instrument,
                    onChanged: (v) => setState(() => _instrument = v),
                  ),
                  const SizedBox(height: 16),
                  if (_instrument == VoicingInstrument.guitar) ...[
                    Row(
                      children: [
                        const SectionLabel('Tuning'),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: InkWell(
                              key: const Key('tuning-chip'),
                              onTap: _openTuning,
                              borderRadius: BorderRadius.circular(20),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        tuning.fullLabel,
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
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (guitar.isEmpty)
                      _EmptyVoicings(text: 'No playable ${tuning.name} voicing fits ${chord.name} within four frets. Try another tuning.')
                    else
                      for (var i = 0; i < guitar.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _GuitarVoicingCard(
                            key: Key('guitar-voicing-$i'),
                            voicing: guitar[i],
                            tune: tuning,
                            playing: _playingKey == 'guitar-$i',
                            onPlay: () => _play('guitar-$i', guitar[i].midis(tuning.openMidi)),
                          ),
                        ),
                    Text(
                      'Only chord tones are played, the root sits in the bass, and muted strings are marked ×. Patterns move up the neck.',
                      style: AppText.sans(context, size: 12.5, color: p.inkFaint, height: 1.5),
                    ),
                  ] else ...[
                    const SectionLabel('Keyboard voicings'),
                    const SizedBox(height: 10),
                    for (var i = 0; i < piano.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PianoVoicingCard(
                          key: Key('piano-voicing-$i'),
                          chord: chord,
                          voicing: piano[i],
                          playing: _playingKey == 'piano-$i',
                          onPlay: () => _play('piano-$i', piano[i].notes.map((n) => n.midi).toList()),
                        ),
                      ),
                    Text(
                      'Root position then inversions: each step lifts the lowest note by an octave. Labels show the chord degree and the note name.',
                      style: AppText.sans(context, size: 12.5, color: p.inkFaint, height: 1.5),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstrumentSwitch extends StatelessWidget {
  const _InstrumentSwitch({required this.value, required this.onChanged});

  final VoicingInstrument value;
  final ValueChanged<VoicingInstrument> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget tab(VoicingInstrument v, Widget Function(Color color) icon, String label) {
      final selected = value == v;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Material(
            key: Key('instrument-${v.name}'),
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
                    Text(
                      label,
                      style: AppText.sans(context, size: 14, weight: FontWeight.w800, color: selected ? p.ink : p.inkSoft),
                    ),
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
          tab(VoicingInstrument.guitar, (c) => GuitarGlyph(size: 18, color: c), 'Guitar'),
          tab(VoicingInstrument.piano, (c) => Icon(Icons.piano_rounded, size: 18, color: c), 'Piano'),
        ],
      ),
    );
  }
}

class _GuitarVoicingCard extends StatelessWidget {
  const _GuitarVoicingCard({
    super.key,
    required this.voicing,
    required this.tune,
    required this.playing,
    required this.onPlay,
  });

  final GuitarVoicing voicing;
  final InstrumentTuning tune;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final openMidi = tune.openMidi;
    final fretsText = voicing.frets.map((f) => f == null ? 'x' : '$f').join(' ');
    final notes = voicing.midis(openMidi).map((m) => noteName(m % 12)).join(' ');
    return SoftCard(
      color: p.surface,
      border: Border.all(color: p.line),
      radius: 20,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: SectionLabel(voicing.label)),
              _PlayPill(playing: playing, onTap: onPlay, label: 'Play'),
            ],
          ),
          const SizedBox(height: 4),
          GuitarChordDiagram(voicing: voicing, openMidi: openMidi),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Frets $fretsText',
                  style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft),
                ),
              ),
              Text(notes, style: AppText.sans(context, size: 12.5, weight: FontWeight.w800, color: p.ink)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PianoVoicingCard extends StatelessWidget {
  const _PianoVoicingCard({
    super.key,
    required this.chord,
    required this.voicing,
    required this.playing,
    required this.onPlay,
  });

  final Chord chord;
  final PianoVoicing voicing;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final window = PianoKeyboard.windowFor(voicing.notes.map((n) => n.midi));
    final highlights = voicingHighlights(voicing, chord);
    return SoftCard(
      color: p.surface,
      border: Border.all(color: p.line),
      radius: 20,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Row(
              children: [
                Expanded(child: SectionLabel(voicing.label)),
                _PlayPill(playing: playing, onTap: onPlay, label: 'Play'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ColoredBox(
              color: p.surfaceAlt,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: PianoKeyboard(
                  lowMidi: window.low,
                  highMidi: window.high,
                  highlights: highlights,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              voicing.notes.map((n) => '${n.degree} ${noteName(n.pitchClass)}').join('  ·  '),
              style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayPill extends StatelessWidget {
  const _PlayPill({required this.playing, required this.onTap, required this.label});

  final bool playing;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: playing ? 'Stop' : '$label this voicing',
      child: Material(
        color: p.goldSoft,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(playing ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 16, color: p.gold),
                const SizedBox(width: 4),
                Text(playing ? 'Stop' : label, style: AppText.sans(context, size: 12.5, weight: FontWeight.w800, color: p.gold)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyVoicings extends StatelessWidget {
  const _EmptyVoicings({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SoftCard(
      color: p.surface,
      border: Border.all(color: p.line),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: p.inkSoft),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: AppText.sans(context, size: 13.5, color: p.inkSoft, height: 1.5))),
        ],
      ),
    );
  }
}
