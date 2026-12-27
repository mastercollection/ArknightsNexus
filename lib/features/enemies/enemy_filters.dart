import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'ahead_widgets.dart';
import 'enemy_immunity.dart';
import 'enemy_providers.dart';

/// The heading of each facet.
String enemyFacetLabel(NexusI18n i18n, EnemyFacet facet) => switch (facet) {
      EnemyFacet.rank => i18n.t('enemies.facet.rank'),
      EnemyFacet.race => i18n.t('enemies.facet.race'),
      EnemyFacet.attack => i18n.t('enemies.facet.attack'),
      EnemyFacet.motion => i18n.t('stages.col.motion'),
      EnemyFacet.damage => i18n.t('stages.damage'),
      EnemyFacet.immunity => i18n.t('enemies.facet.immunity'),
    };

/// The name of one value of a facet. Statuses take the game's own names
/// from [immunity] where the data has them.
String enemyFacetValueLabel(
  NexusI18n i18n,
  EnemyCodex codex,
  StageImmunityInfo immunity,
  EnemyFacet facet,
  String value,
) =>
    switch (facet) {
      EnemyFacet.rank => i18n.t('stages.levelType.$value'),
      EnemyFacet.race => codex.raceName(value),
      EnemyFacet.attack => i18n.t('enemies.attack.$value'),
      EnemyFacet.motion => i18n.t('stages.motion.$value'),
      EnemyFacet.damage => i18n.t('stages.damage.$value'),
      EnemyFacet.immunity => immunity.label(i18n, value),
    };

/// The facets of the enemy list and the switch for reinforced levels: the
/// side column of a wide window, the content of the filter sheet elsewhere.
/// It watches the list itself, so it follows the taps inside a sheet too.
class EnemyFilterPanel extends ConsumerWidget {
  const EnemyFilterPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final codex = ref.watch(enemyCodexProvider).valueOrNull;
    final list = ref.watch(enemiesListControllerProvider);
    final immunity = ref.watch(enemyImmunityInfoProvider).valueOrNull ??
        const StageImmunityInfo();
    if (codex == null) {
      return const SizedBox.shrink();
    }
    final filters = list.filters;
    final ahead = ref.watch(enemyAheadProvider).valueOrNull ?? EnemyAhead.none;
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filters.activeCount,
      onReset: list.resetFilters,
      children: [
        for (final facet in EnemyFacet.values)
          RdFacetChips<String>(
            key: Key('enemy-facet-${facet.name}'),
            compact: true,
            facet: RdFacet(
              label: enemyFacetLabel(i18n, facet),
              selected: filters.of(facet),
              onChanged: (values) => list.setFacet(facet, values),
              options: [
                for (final MapEntry(key: value, value: count)
                    in _counted(codex, ahead, filters, facet).entries)
                  if (facet != EnemyFacet.immunity ||
                      immunity.names(i18n, value))
                    RdFacetOption(
                      value: value,
                      label: enemyFacetValueLabel(
                        i18n,
                        codex,
                        immunity,
                        facet,
                        value,
                      ),
                      count: count,
                    ),
              ],
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              i18n.t('enemies.facet.levels'),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: RdColors.text3,
              ),
            ),
            const SizedBox(height: 6),
            RdChip(
              key: const Key('enemy-reinforced-only'),
              label: i18n.t('enemies.filter.reinforced'),
              height: 32,
              selected: filters.reinforcedOnly,
              onPressed: () => list.setReinforcedOnly(!filters.reinforcedOnly),
            ),
          ],
        ),
        if (ahead.entries.isNotEmpty || filters.aheadOnly)
          AheadFilterChip(
            key: const Key('enemy-ahead-only'),
            i18n: i18n,
            label: i18n.t('enemies.ahead.only'),
            selected: filters.aheadOnly,
            onPressed: () => list.setAheadOnly(!filters.aheadOnly),
          ),
      ],
    );
  }

  /// Every value the archive has for [facet], with the number of enemies
  /// picking it would show: the region's own, or those of [ahead] while the
  /// list has only them.
  Map<String, int> _counted(
    EnemyCodex codex,
    EnemyAhead ahead,
    EnemyFilters filters,
    EnemyFacet facet,
  ) {
    final counts = filters.aheadOnly
        ? ahead.counts(filters, facet)
        : codex.counts(filters, facet);
    return {
      for (final value in codex.options(facet)) value: counts[value] ?? 0,
    };
  }
}

/// Opens the filters where the window has no room for the side column.
Future<void> showEnemyFilters(BuildContext context, NexusI18n i18n) {
  return showRdFilterSheet(
    context,
    title: i18n.t('kit.filter.title'),
    builder: (context) => const EnemyFilterPanel(),
  );
}
