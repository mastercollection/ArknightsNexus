import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_relic_sheet.dart';
import 'rogue_widgets.dart';

/// The collectibles of a theme with a search and facets.
class RogueRelicsTab extends ConsumerStatefulWidget {
  const RogueRelicsTab({required this.topicId, required this.guide, super.key});

  final String topicId;
  final RogueGuide guide;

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
    final view = applyRogueRelicFilter(widget.guide.relics, filter);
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
    final grid = view.relics.isEmpty
        ? Align(
            alignment: Alignment.topCenter,
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('rogue.empty'),
            ),
          )
        : GridView.builder(
            key: const PageStorageKey('rogue-relics'),
            padding: EdgeInsets.only(bottom: rogueListEnd(context)),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 420,
              mainAxisExtent: 104 * rogueTextScale(context),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: view.relics.length,
            itemBuilder: (context, index) {
              final relic = view.relics[index];
              return _RelicTile(
                key: ValueKey('rogue-relic-${relic.id}'),
                relic: relic,
                onTap: () => showRogueRelicSheet(
                  context,
                  topicId: widget.topicId,
                  guide: widget.guide,
                  relic: relic,
                ),
              );
            },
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
    final view = applyRogueRelicFilter(guide.relics, filter);
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => notifier.state = RogueRelicFilter(query: filter.query),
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
  const _RelicTile({required this.relic, required this.onTap, super.key});

  final RogueRelic relic;
  final VoidCallback onTap;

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
                      child: Text(
                        relic.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                    ),
                    if (relic.number.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        relic.number,
                        style: RdText.mono(fontSize: 12, color: RdColors.text3),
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
                Expanded(
                  child: Text(
                    roguePlainText(relic.effect),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: RdColors.text2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
