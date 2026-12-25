import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/instruments.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/chord.dart';
import '../../domain/music.dart';
import '../../domain/raga.dart';
import '../../engine/demo_synth.dart';
import '../../engine/tone_synth.dart';
import '../../services/sound_player.dart';
import '../../state/app_settings.dart';
import '../scale_map/scale_map_screen.dart';
import '../voicings/voicings_screen.dart';

class RagaDetailScreen extends StatefulWidget {
  const RagaDetailScreen({super.key, required this.raga, this.initialKeyPc, this.soundPlayerFactory});

  final Raga raga;
  final int? initialKeyPc;
  final SoundPlayer Function()? soundPlayerFactory;

  @override
  State<RagaDetailScreen> createState() => _RagaDetailScreenState();
}

class _RagaDetailScreenState extends State<RagaDetailScreen> {
  late int _keyPc;
  int _rootOffset = 0;
  ChordCategory? _category;
  String? _playingLine;
  SoundPlayer? _player;
  StreamSubscription<void>? _completedSub;

  Raga get raga => widget.raga;

  @override
  void initState() {
    super.initState();
    _keyPc = widget.initialKeyPc ?? context.read<AppSettings>().keyPc;
  }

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
      if (mounted) setState(() => _playingLine = null);
    });
    return p;
  }

  Future<void> _playLine({required bool ascending}) async {
    final id = ascending ? 'aro' : 'ava';
    if (_playingLine == id) {
      await _player?.stop();
      if (mounted) setState(() => _playingLine = null);
      return;
    }
    final settings = context.read<AppSettings>();
    final midis = RagaDemoSynth.lineMidis(ascending ? raga.arohana : raga.avarohana, _keyPc, ascending: ascending);
    final wav = ToneSynth.sequenceWav(midis);
    final started = await _ensurePlayer().playWav(wav);
    if (!mounted) return;
    if (started) {
      setState(() => _playingLine = id);
      // Guard against players that never emit a completion event.
      Future<void>.delayed(Duration(milliseconds: 420 * midis.length + 900), () {
        if (mounted && _playingLine == id) setState(() => _playingLine = null);
      });
    } else {
      // Even when audio output is unavailable, keep the button responsive.
      setState(() => _playingLine = id);
      Future<void>.delayed(Duration(milliseconds: 420 * midis.length + 500), () {
        if (mounted && _playingLine == id) setState(() => _playingLine = null);
      });
    }
    settings.keyPc; // read so the provider stays a dependency for rebuilds
  }

  Future<void> _pickKey() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _KeyPickerSheet(current: _keyPc),
    );
    if (picked == null || !mounted) return;
    context.read<AppSettings>().setKey(picked);
    setState(() => _keyPc = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    // If the key is changed elsewhere, follow it.
    if (settings.keyPc != _keyPc && widget.initialKeyPc == null) {
      _keyPc = settings.keyPc;
    }
    final rootPc = (_keyPc + _rootOffset) % 12;
    final scalePcs = raga.scalePitchClasses(_keyPc);
    final all = ChordCatalog.forRoot(rootPc: rootPc, scalePcs: scalePcs);
    final chords = _category == null ? all : all.where((c) => c.category == _category).toList();
    final offsets = raga.swaraOffsets;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('detail-back'),
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                  iconSize: 17,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                trailing: CircleIconButton(
                  key: const Key('detail-info'),
                  icon: Icons.question_mark_rounded,
                  tooltip: 'About this raga',
                  iconSize: 18,
                  onTap: () => _RagaInfoSheet.show(context, raga: raga, keyPc: _keyPc),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('detail-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 36),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            raga.name,
                            style: AppText.display(context, size: 42, weight: FontWeight.w600, height: 0.98),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            CircleIconButton(
                              key: const Key('open-piano-scale'),
                              icon: Icons.piano_rounded,
                              tooltip: 'Keyboard & scale',
                              size: 38,
                              background: p.surfaceAlt,
                              iconSize: 18,
                              onTap: () => _openScale(ScaleInstrument.piano),
                            ),
                            const SizedBox(width: 8),
                            CircleGlyphButton(
                              key: const Key('open-guitar-scale'),
                              glyph: GuitarGlyph(size: 18, color: p.ink),
                              tooltip: 'Fretboard & scale',
                              size: 38,
                              background: p.surfaceAlt,
                              onTap: () => _openScale(ScaleInstrument.guitar),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            _SwaraLineRow(
                              key: const Key('arohana-line'),
                              ascending: true,
                              swaras: raga.arohana,
                              playing: _playingLine == 'aro',
                              onPlay: () => _playLine(ascending: true),
                            ),
                            const SizedBox(height: 8),
                            _SwaraLineRow(
                              key: const Key('avarohana-line'),
                              ascending: false,
                              swaras: raga.avarohana,
                              playing: _playingLine == 'ava',
                              onPlay: () => _playLine(ascending: false),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _KeyBox(keyPc: _keyPc, onTap: _pickKey),
                    ],
                  ),
                  const SizedBox(height: 22),
                  SectionLabel('Diatonic chords', trailing: Text('${all.length} chords', style: AppText.sans(context, size: 12, weight: FontWeight.w700, color: p.inkSoft))),
                  const SizedBox(height: 10),
                  // Root tabs: every note of the raga in this key, from Sa upward.
                  SizedBox(
                    height: 46,
                    child: ListView.separated(
                      key: const Key('root-tabs'),
                      scrollDirection: Axis.horizontal,
                      itemCount: offsets.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, i) {
                        final off = offsets[i];
                        final selected = off == _rootOffset;
                        final note = noteName((_keyPc + off) % 12);
                        return _RootTab(
                          key: Key('root-tab-${offsets[i]}'),
                          label: note,
                          selected: selected,
                          onTap: () => setState(() => _rootOffset = off),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in ChordCategory.values)
                        _CategoryChip(
                          key: Key('cat-${cat.name}'),
                          category: cat,
                          selected: _category == cat,
                          onTap: () => setState(() => _category = _category == cat ? null : cat),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (chords.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 26),
                      child: Column(
                        children: [
                          Icon(Icons.music_off_rounded, size: 30, color: p.inkFaint),
                          const SizedBox(height: 10),
                          Text(
                            'No ${(_category ?? ChordCategory.triad).label.toLowerCase()} chords in ${raga.name} on ${noteName(rootPc)}.',
                            key: const Key('no-chords'),
                            textAlign: TextAlign.center,
                            style: AppText.sans(context, size: 14, weight: FontWeight.w600, color: p.inkSoft, height: 1.45),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Every note of a chord has to belong to the raga’s scale.',
                            textAlign: TextAlign.center,
                            style: AppText.sans(context, size: 12.5, color: p.inkFaint),
                          ),
                        ],
                      ),
                    )
                  else
                    GridView.builder(
                      key: const Key('chord-grid'),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: chords.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 0.9,
                      ),
                      itemBuilder: (context, i) {
                        final chord = chords[i];
                        return _ChordCard(
                          key: Key('chord-${chord.template.suffix.isEmpty ? 'maj' : chord.template.suffix}'),
                          chord: chord,
                          onTap: () => _openVoicings(chord),
                        );
                      },
                    ),
                  const SizedBox(height: 20),
                  Center(
                    child: Text(
                      'Scales follow public Carnatic references; regional variants exist.',
                      textAlign: TextAlign.center,
                      style: AppText.sans(context, size: 11.5, color: p.inkFaint),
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

  void _openVoicings(Chord chord) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VoicingsScreen(
          raga: raga,
          chord: chord,
          keyPc: _keyPc,
          soundPlayerFactory: widget.soundPlayerFactory,
        ),
      ),
    );
  }

  void _openScale(ScaleInstrument instrument) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScaleMapScreen(
          raga: raga,
          keyPc: _keyPc,
          initialInstrument: instrument,
          soundPlayerFactory: widget.soundPlayerFactory,
        ),
      ),
    );
  }
}

class _SwaraLineRow extends StatelessWidget {
  const _SwaraLineRow({
    super.key,
    required this.ascending,
    required this.swaras,
    required this.playing,
    required this.onPlay,
  });

  final bool ascending;
  final List<dynamic> swaras;
  final bool playing;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          label: ascending ? 'Play arohanam' : 'Play avarohanam',
          child: InkWell(
            onTap: onPlay,
            customBorder: const CircleBorder(),
            child: Container(
              width: 32,
              height: 32,
              margin: const EdgeInsets.only(top: 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: p.ink.withValues(alpha: 0.55), width: 1.3),
              ),
              child: Icon(
                playing ? Icons.stop_rounded : (ascending ? Icons.play_arrow_rounded : Icons.play_arrow_rounded),
                size: 19,
                color: p.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SwaraLineText(
            swaras.cast(),
            size: 22,
            weight: FontWeight.w600,
            upperColor: p.ink,
          ),
        ),
      ],
    );
  }
}

class _KeyBox extends StatelessWidget {
  const _KeyBox({required this.keyPc, required this.onTap});

  final int keyPc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: 'Key ${noteName(keyPc)}. Tap to change.',
      child: Material(
        key: const Key('key-box'),
        color: p.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 86,
            height: 82,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('KEY', style: AppText.label(context, color: p.inkSoft, size: 10)),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(noteName(keyPc), style: AppText.display(context, size: 26, weight: FontWeight.w600, height: 1.0)),
                    const SizedBox(width: 4),
                    Icon(Icons.unfold_more_rounded, size: 18, color: p.inkSoft),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RootTab extends StatelessWidget {
  const _RootTab({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: 'Root $label',
      child: Material(
        color: selected ? p.ink : p.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 46),
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              label,
              style: AppText.display(
                context,
                size: 21,
                weight: FontWeight.w600,
                color: selected ? p.bg : p.ink,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({super.key, required this.category, required this.selected, required this.onTap});

  final ChordCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${category.label} chords',
      child: Material(
        color: selected ? p.ink : Colors.transparent,
        shape: StadiumBorder(side: BorderSide(color: selected ? p.ink : p.line, width: 1.1)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              category.label,
              style: AppText.sans(context, size: 13, weight: FontWeight.w700, color: selected ? p.bg : p.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChordCard extends StatelessWidget {
  const _ChordCard({super.key, required this.chord, required this.onTap});

  final Chord chord;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SoftCard(
      onTap: onTap,
      radius: 13,
      color: p.surfaceAlt,
      padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(Icons.piano_rounded, size: 13, color: p.inkSoft.withValues(alpha: 0.7)),
              GuitarGlyph(size: 13, color: p.inkSoft.withValues(alpha: 0.7)),
            ],
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  chord.name,
                  style: AppText.display(context, size: 22, weight: FontWeight.w600, height: 1.0),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyPickerSheet extends StatelessWidget {
  const _KeyPickerSheet({required this.current});

  final int current;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AppSheet(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Choose Sa', style: AppText.display(context, size: 30, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'The key only changes the Western note names and fretboard positions; the raga stays the same.',
            style: AppText.sans(context, size: 13, color: p.inkSoft, height: 1.5),
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 12,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.9,
            ),
            itemBuilder: (context, i) {
              final selected = i == current;
              return Semantics(
                button: true,
                selected: selected,
                label: 'Key ${noteName(i)}',
                child: Material(
                  key: Key('key-option-$i'),
                  color: selected ? p.ink : p.surfaceAlt,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: selected ? p.ink : p.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(i),
                    child: Center(
                      child: Text(
                        noteName(i),
                        style: AppText.display(
                          context,
                          size: 24,
                          weight: FontWeight.w600,
                          color: selected ? p.bg : p.ink,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// Bottom sheet describing the raga's scale and plain-language notes.
class _RagaInfoSheet extends StatelessWidget {
  const _RagaInfoSheet({required this.raga, required this.keyPc});

  final Raga raga;
  final int keyPc;

  static Future<void> show(BuildContext context, {required Raga raga, required int keyPc}) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _RagaInfoSheet(raga: raga, keyPc: keyPc),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final maxH = MediaQuery.sizeOf(context).height * 0.84;
    final notes = raga.scaleNotes(keyPc);
    final count = ChordCatalog.forRoot(rootPc: keyPc, scalePcs: raga.scalePitchClasses(keyPc)).length;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: AppSheet(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(raga.name, style: AppText.display(context, size: 34, weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                '${raga.typeLabel}${raga.isMelakarta ? ' · Janaka raga' : ''} · ${raga.swaras.length} swarasthanas',
                style: AppText.sans(context, size: 13, weight: FontWeight.w700, color: p.inkSoft),
              ),
              const SizedBox(height: 16),
              const SectionLabel('Arohanam · ascending'),
              const SizedBox(height: 6),
              SwaraLineText(raga.arohana, size: 24),
              const SizedBox(height: 12),
              const SectionLabel('Avarohanam · descending'),
              const SizedBox(height: 6),
              SwaraLineText(raga.avarohana, size: 24),
              const SizedBox(height: 18),
              SectionLabel('In the key of ${noteName(keyPc)}'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in notes)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: p.surfaceAlt,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            margin: const EdgeInsets.only(right: 7),
                            decoration: BoxDecoration(
                              color: Color(colorForPitchClass((keyPc + n.offset) % 12)),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Text(
                            '${swaraNameForOffset(raga, n.offset)} · ${n.note}',
                            style: AppText.sans(context, size: 13, weight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '$count diatonic chords can be built on Sa in ${noteName(keyPc)}: every chord tone must come from this scale. '
                'Raga scales vary between traditions and schools; this app follows the public list on Wikipedia, cross-checked with the ragaexplorer-api tables.',
                style: AppText.sans(context, size: 13, color: p.inkSoft, height: 1.55),
              ),
              const SizedBox(height: 16),
              PillButton(
                key: const Key('info-close'),
                label: 'Close',
                onTap: () => Navigator.of(context).pop(),
                expanded: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
