import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/ahead_widgets.dart';
import 'item_codex.dart';
import 'item_format.dart';
import 'items_providers.dart';

/// The name of a category; null is "all".
String itemKindLabel(NexusI18n i18n, ItemKind? kind) =>
    i18n.t('rd.items.kind.${kind?.name ?? 'all'}');

/// Which items the list is about: a switch above the filters.
class ItemScopeSwitch extends StatelessWidget {
  const ItemScopeSwitch({
    required this.i18n,
    required this.scope,
    required this.onChanged,
    this.height = 34,
    super.key,
  });

  final NexusI18n i18n;
  final ItemScope scope;
  final ValueChanged<ItemScope> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    return RdSegmented<ItemScope>(
      semanticLabel: i18n.t('rd.items.scope.label'),
      height: height,
      segments: [
        for (final scope in ItemScope.values)
          RdSegment(
            scope,
            i18n.t('rd.items.scope.${scope.name}'),
            key: ValueKey('items-scope-${scope.name}'),
          ),
      ],
      selected: scope,
      onChanged: onChanged,
    );
  }
}

/// Category, tier and source of the item list: the side column on wide
/// windows, the content of the filter sheet elsewhere.
///
/// Watches the filters itself, so it follows the taps inside a sheet.
class ItemsFilterPanel extends ConsumerWidget {
  const ItemsFilterPanel({this.dense = false, super.key});

  /// Smaller chips, for the side column.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filters = ref.watch(itemFiltersProvider);
    final result = ref.watch(itemListProvider).valueOrNull;

    void update(ItemFilters Function(ItemFilters filters) change) {
      final notifier = ref.read(itemFiltersProvider.notifier);
      notifier.state = change(notifier.state);
    }

    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filters.activeCount,
      onReset: () => update((filters) => filters.cleared()),
      children: [
        RdFacetChips<ItemKind>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('rd.items.filter.kind'),
            options: [
              for (final MapEntry(key: kind, value: count)
                  in (result?.kindCounts ?? const {}).entries)
                RdFacetOption(
                  value: kind,
                  label: itemKindLabel(i18n, kind),
                  count: count,
                ),
            ],
            selected: filters.kinds,
            onChanged: (kinds) =>
                update((filters) => filters.copyWith(kinds: kinds)),
          ),
        ),
        RdFacetChips<int>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('rd.items.filter.tier'),
            options: [
              for (final MapEntry(key: tier, value: count)
                  in (result?.tierCounts ?? const {}).entries)
                RdFacetOption(value: tier, label: 'T$tier', count: count),
            ],
            selected: filters.tiers,
            onChanged: (tiers) =>
                update((filters) => filters.copyWith(tiers: tiers)),
          ),
        ),
        RdFacetChips<ItemSource>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('rd.items.filter.source'),
            options: [
              for (final MapEntry(key: source, value: count)
                  in (result?.sourceCounts ?? const {}).entries)
                RdFacetOption(
                  value: source,
                  label: i18n.t('rd.items.source.${source.name}'),
                  count: count,
                ),
            ],
            selected: filters.sources,
            onChanged: (sources) =>
                update((filters) => filters.copyWith(sources: sources)),
          ),
        ),
        if ((result?.aheadTotal ?? 0) > 0 || filters.aheadOnly)
          AheadFilterChip(
            key: const Key('items-ahead-only'),
            i18n: i18n,
            label: i18n.t('rd.items.ahead.only'),
            selected: filters.aheadOnly,
            onPressed: () => update(
              (filters) => filters.copyWith(aheadOnly: !filters.aheadOnly),
            ),
          ),
        // Says why the shops are missing from the sources.
        if (ref.watch(itemExtrasProvider).hasError)
          Text(
            i18n.t('rd.items.filter.noShops'),
            style: const TextStyle(fontSize: 12, color: RdColors.text3),
          ),
      ],
    );
  }
}
