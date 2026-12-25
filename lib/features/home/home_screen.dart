import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../domain/raga.dart';
import '../../domain/raga_repository.dart';
import '../../services/mic_source.dart';
import '../../services/sound_player.dart';
import '../about/about_sheet.dart';
import '../listen/listen_screen.dart';
import '../raga_detail/raga_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.mic, this.soundPlayerFactory, this.clock});

  /// Injectable for tests; defaults to the device microphone.
  final MicSource? mic;
  final SoundPlayer Function()? soundPlayerFactory;
  final DateTime Function()? clock;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openListen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenScreen(
          mic: widget.mic,
          soundPlayerFactory: widget.soundPlayerFactory,
        ),
      ),
    );
  }

  void _openRaga(Raga raga) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RagaDetailScreen(raga: raga, soundPlayerFactory: widget.soundPlayerFactory),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final repo = context.read<RagaRepository>();
    final results = repo.search(_query);
    final searching = _query.trim().isNotEmpty;
    final today = repo.ragaOfTheDay((widget.clock ?? DateTime.now)());

    // Item layout: [header/card] + one item per raga (+ count label while searching).
    final bool showCard = !searching;
    final headerCount = showCard ? 1 : 1; // card, or the "N ragas" label
    final total = headerCount + results.length;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              child: TopBar(
                leading: CircleIconButton(
                  icon: Icons.info_outline_rounded,
                  tooltip: 'About RagaLens',
                  onTap: () => AboutSheet.show(context),
                  iconSize: 20,
                ),
                trailing: CircleIconButton(
                  key: const Key('home-listen'),
                  icon: Icons.graphic_eq_rounded,
                  tooltip: 'Find a raga',
                  filled: true,
                  onTap: _openListen,
                  iconSize: 21,
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  ListView.builder(
                    key: const Key('home-list'),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
                    itemCount: total == 0 ? 1 : total,
                    itemBuilder: (context, index) {
                      if (showCard && index == 0) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: _RagaOfTheDayCard(raga: today, onTap: () => _openRaga(today)),
                        );
                      }
                      if (!showCard && index == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                          child: Row(
                            children: [
                              Text(
                                results.isEmpty
                                    ? 'No ragas match “${_query.trim()}”'
                                    : '${results.length} ${results.length == 1 ? 'raga' : 'ragas'}',
                                key: const Key('search-count'),
                                style: AppText.sans(context, size: 13, weight: FontWeight.w700, color: p.inkSoft),
                              ),
                            ],
                          ),
                        );
                      }
                      if (results.isEmpty) return const SizedBox.shrink();
                      final i = index - headerCount;
                      final r = results[i];
                      final first = i == 0;
                      final last = i == results.length - 1;
                      return _RagaRow(raga: r, first: first, last: last, onTap: () => _openRaga(r));
                    },
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 14,
                    child: _SearchPill(
                      controller: _search,
                      onChanged: (v) => setState(() => _query = v),
                      onClear: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      hint: 'Search 951 ragas',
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

class _RagaOfTheDayCard extends StatelessWidget {
  const _RagaOfTheDayCard({required this.raga, required this.onTap});

  final Raga raga;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SoftCard(
      key: const Key('raga-of-day'),
      onTap: onTap,
      radius: 22,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 17),
      color: p.surface,
      border: Border.all(color: p.line),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionLabel('Raga of the day'),
                const SizedBox(height: 6),
                Text(
                  raga.name,
                  style: AppText.display(context, size: 29, weight: FontWeight.w600, height: 1.05),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: p.inkFaint, size: 26),
        ],
      ),
    );
  }
}

class _RagaRow extends StatelessWidget {
  const _RagaRow({required this.raga, required this.first, required this.last, required this.onTap});

  final Raga raga;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    const radius = Radius.circular(18);
    return Material(
      color: p.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: first ? radius : Radius.zero,
          bottom: last ? radius : Radius.zero,
        ),
      ),
      child: InkWell(
        key: Key('raga-row-${raga.id}'),
        onTap: onTap,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: p.line, width: 1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  raga.name,
                  style: AppText.display(context, size: 23, weight: FontWeight.w500, height: 1.1),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.inkFaint, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchPill extends StatelessWidget {
  const _SearchPill({required this.controller, required this.onChanged, required this.onClear, required this.hint});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final hasText = controller.text.isNotEmpty;
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.line),
        boxShadow: [BoxShadow(color: p.shadow, blurRadius: 22, offset: const Offset(0, 8))],
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(Icons.search_rounded, size: 22, color: p.inkSoft),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('search-field'),
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: AppText.sans(context, size: 16, weight: FontWeight.w600),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: AppText.sans(context, size: 16, weight: FontWeight.w500, color: p.inkFaint),
              ),
            ),
          ),
          if (hasText)
            IconButton(
              key: const Key('search-clear'),
              onPressed: onClear,
              icon: Icon(Icons.close_rounded, size: 20, color: p.inkSoft),
              tooltip: 'Clear search',
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}
