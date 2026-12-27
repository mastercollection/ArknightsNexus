import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import 'farm_format.dart';
import 'farm_providers.dart';
import 'farm_widgets.dart';

/// The order of the kind chips: what is farmed most first.
const _kindOrder = [
  FarmMaterialKind.material,
  FarmMaterialKind.skill,
  FarmMaterialKind.chip,
  FarmMaterialKind.exp,
  FarmMaterialKind.module,
  FarmMaterialKind.currency,
  FarmMaterialKind.other,
];

/// The servers Penguin Statistics collects for, in the item page's order.
const _servers = [
  PenguinServer.cn,
  PenguinServer.kr,
  PenguinServer.jp,
  PenguinServer.us,
];

/// Order, filters and the statistics server of the farming page: the side
/// column on wide windows, the content of the filter sheet elsewhere.
///
/// Watches the filter state itself, so it follows the taps inside a sheet.
class FarmFilterPanel extends ConsumerWidget {
  const FarmFilterPanel({this.dense = false, super.key});

  /// Smaller chips, for the side column: all six groups then fit a window
  /// 900 px tall without scrolling.
  final bool dense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filters = ref.watch(farmFiltersProvider);
    final materials =
        ref.watch(farmDataProvider).valueOrNull?.table.materials ?? const [];
    final server = ref.watch(penguinServerProvider);

    void update(FarmFilters Function(FarmFilters filters) change) {
      final notifier = ref.read(farmFiltersProvider.notifier);
      notifier.state = change(notifier.state);
    }

    final kindCounts = <FarmMaterialKind, int>{};
    final tierCounts = <int, int>{};
    for (final material in materials) {
      kindCounts[material.kind] = (kindCounts[material.kind] ?? 0) + 1;
      if (farmShowsTier(material.item) && material.tier > 0) {
        tierCounts[material.tier] = (tierCounts[material.tier] ?? 0) + 1;
      }
    }
    final tiers = tierCounts.keys.toList()..sort();

    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filters.activeCount,
      onReset: () => update(
        (filters) => FarmFilters(
          query: filters.query,
          sort: filters.sort,
          neededOnly: filters.neededOnly,
        ),
      ),
      children: [
        RdFacetChips<FarmSort>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.sort.label'),
            single: true,
            options: [
              for (final sort in FarmSort.values)
                RdFacetOption(
                  value: sort,
                  label: i18n.t('farm.sort.${sort.name}'),
                ),
            ],
            selected: {filters.sort},
            // A tap on the chosen order keeps it: there is always one.
            onChanged: (selected) {
              if (selected.isNotEmpty) {
                update((filters) => filters.copyWith(sort: selected.first));
              }
            },
          ),
        ),
        // Right under the order: the help sends the user here for it.
        RdFacetChips<PenguinServer>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.filter.server'),
            single: true,
            options: [
              for (final option in _servers)
                RdFacetOption(value: option, label: option.value),
            ],
            selected: {server},
            onChanged: (selected) {
              if (selected.isEmpty) {
                return;
              }
              // The region's own server is stored as "follow the region".
              final chosen = selected.first;
              final own = defaultPenguinServer(ref.read(regionProvider));
              ref
                  .read(userPrefsProvider.notifier)
                  .setPenguinServer(chosen == own ? null : chosen);
            },
          ),
        ),
        RdFacetChips<FarmMaterialKind>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.filter.kind'),
            options: [
              for (final kind in _kindOrder)
                if (kindCounts.containsKey(kind))
                  RdFacetOption(
                    value: kind,
                    label: farmKindLabel(i18n, kind),
                    count: kindCounts[kind],
                  ),
            ],
            selected: filters.kinds,
            onChanged: (selected) =>
                update((filters) => filters.copyWith(kinds: selected)),
          ),
        ),
        RdFacetChips<int>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.filter.tier'),
            options: [
              for (final tier in tiers)
                RdFacetOption(
                  value: tier,
                  label: 'T$tier',
                  count: tierCounts[tier],
                ),
            ],
            selected: filters.tiers,
            onChanged: (selected) =>
                update((filters) => filters.copyWith(tiers: selected)),
          ),
        ),
        RdFacetChips<int>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.filter.samples'),
            single: true,
            options: [
              for (final step in FarmFilters.sampleSteps)
                RdFacetOption(
                  value: step,
                  label: step == 0
                      ? i18n.t('farm.filter.samplesAny')
                      : i18n.t(
                          'farm.filter.samplesChip',
                          {'count': formatFarmCount(step)},
                        ),
                ),
            ],
            selected: {filters.minSamples},
            onChanged: (selected) {
              if (selected.isNotEmpty) {
                update(
                  (filters) => filters.copyWith(minSamples: selected.first),
                );
              }
            },
          ),
        ),
        RdFacetChips<bool>(
          compact: dense,
          facet: RdFacet(
            label: i18n.t('farm.filter.period'),
            single: true,
            options: [
              RdFacetOption(
                value: true,
                label: i18n.t('farm.filter.permanentOnly'),
              ),
            ],
            selected: {if (filters.permanentOnly) true},
            onChanged: (selected) => update(
              (filters) => filters.copyWith(permanentOnly: selected.isNotEmpty),
            ),
          ),
        ),
      ],
    );
  }
}
