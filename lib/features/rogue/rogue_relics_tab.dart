import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_relic_sheet.dart';
import 'rogue_run.dart';
import 'rogue_run_card.dart';
import 'rogue_widgets.dart';

/// The collectibles of a theme with a search and facets.
class RogueRelicsTab extends ConsumerStatefulWidget {
  const RogueRelicsTab({
    required this.topicId,
    required this.guide,
    this.linkedRelicId,
    this.isLinkOpened = false,
    this.onLinkOpened,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;

  /// The collectible of the address: opened over the tab, whether or not the
  /// list shows it.
  final String? linkedRelicId;

  /// Whether that has been done; the page remembers it, as this tab is built
  /// anew when another region's guide loads.
  final bool isLinkOpened;
  final VoidCallback? onLinkOpened;

  @override
  ConsumerState<RogueRelicsTab> createState() => _RogueRelicsTabState();
}

class _RogueRelicsTabState extends ConsumerState<RogueRelicsTab> {
  late final TextEditingController _search;

  AutoDisposeStateProvider<RogueRelicFilter> get _provider =>
      rogueRelicFilterProvider(widget.topicId);

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(_provider).query);
    _openLinked();
  }

  @override
  void didUpdateWidget(RogueRelicsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.linkedRelicId != widget.linkedRelicId) {
      _openLinked();
    }
  }

  /// The linked collectible with the guide that has it, which is the whole
  /// one when the lists hide it; null when there is none.
  (RogueGuide, RogueRelic)? get _linked {
    final id = widget.linkedRelicId;
    if (id == null) {
      return null;
    }
    for (final guide in [
      widget.guide,
      ref.read(rogueGuideProvider(widget.topicId)).valueOrNull,
    ]) {
      if (guide?.relic(id) case final relic?) {
        return (guide!, relic);
      }
    }
    return null;
  }

  void _openLinked() {
    final linked = _linked;
    if (linked == null || widget.isLinkOpened) {
      return;
    }
    widget.onLinkOpened?.call();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        showRogueRelicSheet(
          context,
          topicId: widget.topicId,
          guide: linked.$1,
          relic: linked.$2,
        );
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String query) {
    final notifier = ref.read(_provider.notifier);
    notifier.state = notifier.state.copyWith(query: query);
  }

  void _openFilters(NexusI18n i18n) {
    showRdFilterSheet(
      context,
      title: i18n.t('kit.filter.title'),
      builder: (_) =>
          _RelicFilterPanel(topicId: widget.topicId, guide: widget.guide),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(_provider);
    final run = ref.watch(rogueRunProvider);
    final held = run.heldIn(widget.topicId);
    final view = applyRogueRelicFilter(
      widget.guide.relics,
      filter,
      held: held,
    );
    final layout = context.rdLayout;
    final sidePanel = layout == RdLayout.expanded;

    final search = Row(
      children: [
        Expanded(
          child: RdSearchField(
            controller: _search,
            hintText: i18n.t('rogue.relic.search'),
            onChanged: _setQuery,
          ),
        ),
        if (!sidePanel) ...[
          const SizedBox(width: 8),
          RdIconButton(
            icon: Icons.tune,
            tooltip: filter.activeCount == 0
                ? i18n.t('kit.filter.title')
                : i18n.t('kit.filter.active', {'count': filter.activeCount}),
            active: filter.activeCount > 0,
            onPressed: () => _openFilters(i18n),
          ),
        ],
      ],
    );
    final grid = CustomScrollView(
      key: const PageStorageKey('rogue-relics'),
      slivers: [
        if (widget.linkedRelicId != null && _linked == null)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 12),
            sliver: SliverToBoxAdapter(
              child: RdNotice(
                text: i18n.t('rogue.relic.unknown'),
                tone: RdNoticeTone.warn,
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.only(bottom: 12),
          sliver: SliverToBoxAdapter(
            child: RogueRunCard(topicId: widget.topicId, guide: widget.guide),
          ),
        ),
        if (view.relics.isEmpty)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t(
                filter.heldOnly &&
                        !widget.guide.relics.any((r) => held.contains(r.id))
                    ? 'rogue.run.empty'
                    : 'rogue.empty',
              ),
            ),
          )
        else
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 420,
              mainAxisExtent: _RelicTile.heightOf(context),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: view.relics.length,
            itemBuilder: (context, index) {
              final relic = view.relics[index];
              return _RelicTile(
                key: ValueKey('rogue-relic-${relic.id}'),
                relic: relic,
                isHeld: held.contains(relic.id),
                i18n: i18n,
                onHeld: run.isLoaded
                    ? () => run.toggle(widget.topicId, relic.id)
                    : null,
                onTap: () => showRogueRelicSheet(
                  context,
                  topicId: widget.topicId,
                  guide: widget.guide,
                  relic: relic,
                ),
              );
            },
          ),
        SliverToBoxAdapter(child: SizedBox(height: rogueListEnd(context))),
      ],
    );
    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        search,
        const SizedBox(height: 8),
        Text(
          i18n.t('rogue.count', {
            'shown': view.relics.length,
            'total': widget.guide.relics.length,
          }),
          style: RdText.small,
        ),
        const SizedBox(height: 8),
        Expanded(child: grid),
      ],
    );
    if (!sidePanel) {
      return list;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: list),
        const SizedBox(width: 18),
        SizedBox(
          width: RdFilterPanel.sideWidth,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: RdCard(
              padding: const EdgeInsets.all(16),
              child: _RelicFilterPanel(
                topicId: widget.topicId,
                guide: widget.guide,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RelicFilterPanel extends ConsumerWidget {
  const _RelicFilterPanel({required this.topicId, required this.guide});

  final String topicId;
  final RogueGuide guide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final provider = rogueRelicFilterProvider(topicId);
    final filter = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final view = applyRogueRelicFilter(
      guide.relics,
      filter,
      held: ref.watch(rogueRunProvider).heldIn(topicId),
    );
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => notifier.state = RogueRelicFilter(
        query: filter.query,
        heldOnly: filter.heldOnly,
      ),
      children: [
        RdFacetChips<RogueRarity>(
          facet: RdFacet(
            label: i18n.t('rogue.relic.rarity'),
            selected: filter.rarities,
            onChanged: (rarities) =>
                notifier.state = filter.copyWith(rarities: rarities),
            options: [
              for (final rarity in RogueRarity.values)
                RdFacetOption(
                  value: rarity,
                  label: i18n.t('rogue.rarity.${rarity.name}'),
                  count: view.rarityCounts[rarity],
                ),
            ],
          ),
        ),
        RdFacetChips<RogueRelicTrait>(
          facet: RdFacet(
            label: i18n.t('rogue.relic.traits'),
            selected: filter.traits,
            onChanged: (traits) =>
                notifier.state = filter.copyWith(traits: traits),
            options: [
              for (final trait in RogueRelicTrait.values)
                // Not every theme has cursed or graded collectibles.
                if (guide.relics.any(trait.matches))
                  RdFacetOption(
                    value: trait,
                    label: i18n.t('rogue.trait.${trait.name}'),
                    count: view.traitCounts[trait],
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RelicTile extends StatelessWidget {
  const _RelicTile({
    required this.relic,
    required this.isHeld,
    required this.i18n,
    required this.onTap,
    required this.onHeld,
    super.key,
  });

  final RogueRelic relic;
  final bool isHeld;
  final NexusI18n i18n;
  final VoidCallback onTap;

  /// Marks it as held or takes the mark back; null while the marks load.
  final VoidCallback? onHeld;

  static final _name = RogueCardText.title.copyWith(fontSize: 14);
  static final _effect = RogueCardText.body.copyWith(color: RdColors.text2);
  static const _effectLines = 3;

  /// More than the icon needs beside it.
  static double heightOf(BuildContext context) =>
      RogueTapCard.defaultPadding.vertical +
      rogueCardLines(context, _name) +
      4 +
      rogueCardLines(context, _effect, _effectLines);

  @override
  Widget build(BuildContext context) {
    return RogueTapCard(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RogueRelicIcon(relic: relic),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: RogueCardText(relic.name, style: _name),
                    ),
                    // Beside large text it would leave no room for the name;
                    // the sheet has it too.
                    if (relic.number.isNotEmpty &&
                        MediaQuery.textScalerOf(context).scale(10) <= 14) ...[
                      const SizedBox(width: 6),
                      Text(
                        relic.number,
                        style: RdText.mono(fontSize: 12, color: RdColors.text3),
                      ),
                    ],
                    if (relic.unreleasedSource case final source?) ...[
                      const SizedBox(width: 6),
                      RogueUnreleasedBadge(
                        source: source,
                        i18n: i18n,
                        small: true,
                      ),
                    ],
                    if (relic.unlock.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.lock_outline,
                        size: 13,
                        color: RdColors.text3,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                RogueCardText(
                  roguePlainText(relic.effect),
                  style: _effect,
                  maxLines: _effectLines,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          RogueHeldButton(
            key: ValueKey('rogue-held-${relic.id}'),
            relic: relic,
            isHeld: isHeld,
            i18n: i18n,
            onPressed: onHeld,
          ),
        ],
      ),
    );
  }
}
