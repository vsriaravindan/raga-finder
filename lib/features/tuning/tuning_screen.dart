import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/music.dart';
import '../../domain/tuning.dart';
import '../../state/app_settings.dart';

/// Built-in tunings plus a custom string editor (3–8 strings, any pitches).
class TuningScreen extends StatefulWidget {
  const TuningScreen({super.key});

  @override
  State<TuningScreen> createState() => _TuningScreenState();
}

class _TuningScreenState extends State<TuningScreen> {
  late List<int> _strings;
  bool _custom = false;

  @override
  void initState() {
    super.initState();
    final tuning = context.read<AppSettings>().tuning;
    _strings = List<int>.from(tuning.openMidi);
    _custom = tuning.id == 'custom';
  }

  void _selectPreset(InstrumentTuning preset) {
    context.read<AppSettings>().setTuning(preset);
    setState(() {
      _strings = List<int>.from(preset.openMidi);
      _custom = false;
    });
  }

  void _editString(int index, int delta) {
    setState(() {
      final next = (_strings[index] + delta).clamp(minStringMidi, maxStringMidi);
      _strings[index] = next;
      _custom = true;
    });
  }

  void _removeString(int index) {
    if (_strings.length <= minStrings) return;
    setState(() {
      _strings.removeAt(index);
      _custom = true;
    });
  }

  void _addString() {
    if (_strings.length >= maxStrings) return;
    setState(() {
      final lowest = _strings.reduce((a, b) => a < b ? a : b);
      final candidate = (lowest - 5).clamp(minStringMidi, maxStringMidi);
      _strings.insert(0, candidate);
      _custom = true;
    });
  }

  void _applyCustom() {
    final settings = context.read<AppSettings>();
    settings.setTuning(customTuning(_strings));
    setState(() => _custom = true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Tuning applied: ${_strings.map((m) => noteName(m % 12)).join(' ')}',
            style: AppText.sans(context, size: 13.5, weight: FontWeight.w700, color: Palette.of(context).bg),
          ),
          backgroundColor: Palette.of(context).ink,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 1500),
        ),
      );
  }

  void _resetStandard() {
    final standard = tuningPresets.first;
    context.read<AppSettings>().setTuning(standard);
    setState(() {
      _strings = List<int>.from(standard.openMidi);
      _custom = false;
    });
  }

  bool _matchesPreset(InstrumentTuning preset) {
    if (_custom) return false;
    if (preset.openMidi.length != _strings.length) return false;
    for (var i = 0; i < _strings.length; i++) {
      if (preset.openMidi[i] != _strings[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final settings = context.watch<AppSettings>();
    final dirty = _custom ||
        settings.tuning.id != 'custom' ||
        !_sameStrings(settings.tuning.openMidi, _strings);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  key: const Key('tuning-back'),
                  icon: Icons.arrow_back_ios_new_rounded,
                  tooltip: 'Back',
                  iconSize: 17,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
                trailing: CircleIconButton(
                  icon: Icons.restart_alt_rounded,
                  tooltip: 'Reset to standard guitar',
                  iconSize: 19,
                  onTap: _resetStandard,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: const Key('tuning-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
                children: [
                  Text('Tuning', style: AppText.display(context, size: 42, weight: FontWeight.w600, height: 1.0)),
                  const SizedBox(height: 6),
                  Text(
                    'Open strings, lowest to highest. Whatever you pick here is used for every fretboard and chord diagram.',
                    style: AppText.sans(context, size: 13.5, color: p.inkSoft, height: 1.5),
                  ),
                  const SizedBox(height: 20),
                  const SectionLabel('Instruments & tunings'),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in tuningPresets)
                        _PresetChip(
                          key: Key('tuning-preset-${preset.id}'),
                          preset: preset,
                          selected: _matchesPreset(preset),
                          onTap: () => _selectPreset(preset),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('Custom tuning'),
                  const SizedBox(height: 10),
                  SoftCard(
                    color: p.surface,
                    border: Border.all(color: p.line),
                    radius: 20,
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                    child: Column(
                      children: [
                        for (var i = 0; i < _strings.length; i++)
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            decoration: BoxDecoration(
                              border: i == _strings.length - 1
                                  ? null
                                  : Border(bottom: BorderSide(color: p.line, width: 1)),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 54,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'String ${i + 1}',
                                      style: AppText.sans(context, size: 12, weight: FontWeight.w700, color: p.inkSoft),
                                    ),
                                  ),
                                ),
                                Container(
                                  width: 9,
                                  height: 9,
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: Color(colorForPitchClass(_strings[i] % 12)),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                SizedBox(
                                  width: 56,
                                  child: Text(
                                    midiName(_strings[i]),
                                    key: Key('string-value-$i'),
                                    style: AppText.display(context, size: 26, weight: FontWeight.w600, height: 1.0),
                                  ),
                                ),
                                const Spacer(),
                                _StepButton(
                                  key: Key('string-minus-$i'),
                                  icon: Icons.remove_rounded,
                                  label: 'Lower string ${i + 1}',
                                  onTap: () => _editString(i, -1),
                                ),
                                const SizedBox(width: 6),
                                _StepButton(
                                  key: Key('string-plus-$i'),
                                  icon: Icons.add_rounded,
                                  label: 'Raise string ${i + 1}',
                                  onTap: () => _editString(i, 1),
                                ),
                                const SizedBox(width: 6),
                                _StepButton(
                                  key: Key('string-remove-$i'),
                                  icon: Icons.close_rounded,
                                  label: 'Remove string ${i + 1}',
                                  enabled: _strings.length > minStrings,
                                  onTap: () => _removeString(i),
                                ),
                              ],
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 2),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '${_strings.length} strings · ${_strings.map((m) => noteName(m % 12)).join(' ')}',
                                  style: AppText.sans(context, size: 12.5, weight: FontWeight.w700, color: p.inkSoft),
                                ),
                              ),
                              Flexible(
                                flex: 2,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    key: const Key('add-string'),
                                    onPressed: _strings.length >= maxStrings ? null : _addString,
                                    icon: const Icon(Icons.add_rounded, size: 17),
                                    style: TextButton.styleFrom(
                                      foregroundColor: p.gold,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      minimumSize: const Size(0, 36),
                                    ),
                                    label: Text('Add bass string', style: AppText.sans(context, size: 12.5, weight: FontWeight.w800, color: p.gold)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Extend down to an 8-string range, or trim to 3 strings. Each string can move by semitones between A0 and C6.',
                    style: AppText.sans(context, size: 12.5, color: p.inkFaint, height: 1.5),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('tuning-reset'),
                          onPressed: _resetStandard,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.ink,
                            side: BorderSide(color: p.line),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: const StadiumBorder(),
                          ),
                          child: Text('Standard', style: AppText.sans(context, size: 14, weight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: PillButton(
                          key: const Key('tuning-apply'),
                          label: 'Use this tuning',
                          icon: Icons.check_rounded,
                          expanded: true,
                          onTap: dirty ? _applyCustom : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _sameStrings(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({super.key, required this.preset, required this.selected, required this.onTap});

  final InstrumentTuning preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: '${preset.name} tuning, ${preset.stringNames}',
      child: Material(
        color: selected ? p.ink : p.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? p.ink : p.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    preset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(context, size: 13, weight: FontWeight.w800, color: selected ? p.bg : p.ink),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    preset.stringNames,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sans(
                      context,
                      size: 11.5,
                      weight: FontWeight.w700,
                      color: selected ? p.bg.withValues(alpha: 0.72) : p.inkFaint,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({super.key, required this.icon, required this.label, required this.onTap, this.enabled = true});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: p.surfaceAlt,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 17, color: enabled ? p.ink : p.inkFaint.withValues(alpha: 0.5)),
          ),
        ),
      ),
    );
  }
}
