import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/level_index.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_widgets.dart';
import '../../tools/tool_registry.dart';
import 'ra_sand_detail_page.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_races_tab.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// `/tools/ra/sand/enemies/:enemyId`: what an enemy means in this mode. Its
/// stats are on its page of the enemy archive.
class RaSandEnemyScreen extends ConsumerWidget {
  const RaSandEnemyScreen({required this.enemyId, super.key});

  static const routeName = 'ra-sand-enemy';

  final String enemyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final names = ref.watch(raSandNamesProvider);
    final regions = ref.watch(raSandRegionsProvider);
    final levels = ref.watch(raSandLevelsProvider);
    final rift = ref.watch(raSandRiftProvider).valueOrNull;
    return RaSandDetailPage<RaSandCatalogue>(
      i18n: i18n,
      tab: RaSandTab.enemies,
      data: ref.watch(raSandCatalogueProvider),
      onRetry: () => ref.invalidate(raSandCatalogueOfProvider),
      // Until the region's enemies are there the id stands for the name.
      title: (catalogue) => names.enemies.isEmpty ||
              names.enemies.containsKey(enemyId) ||
              catalogue.drops.any((drop) => drop.sourceId == enemyId)
          ? names.enemy(enemyId)
          : null,
      builder: (catalogue) {
        final parts = regions.valueOrNull ?? RaSandRegions(sites: const []);
        final foe = raSandFoesOf(catalogue, parts)
                .where((foe) => foe.enemyId == enemyId)
                .firstOrNull ??
            // What only runs in the races is in no list.
            RaSandFoe(
              enemyId: enemyId,
              racer: catalogue.races.racerOfRunner(enemyId),
            );
        final raids = [
          for (final entry in raSandRaidsOf(parts))
            if (entry.raid.enemies.containsKey(enemyId)) entry,
        ];
        final sites = raSandSitesOfEnemy(
          enemyId,
          parts,
          levels.valueOrNull ?? const {},
        );
        final factions = [
          for (final faction in rift?.factions ?? const <RaSandFaction>[])
            if (faction.replaces.containsValue(enemyId)) faction,
        ];
        return [
          _Head(enemyId: enemyId, i18n: i18n),
          if (foe.drops.isNotEmpty || foe.bossRewards.isNotEmpty)
            RaSandSection(
              title: i18n.t('ra_sand.foe.drops'),
              children: [
                if (foe.drops.isNotEmpty)
                  RaSandChips(
                    children: [
                      for (final drop in foe.drops)
                        RaSandItemChip(
                          catalogue: catalogue,
                          itemId: drop.itemId,
                          trailing: '×${drop.count}',
                        ),
                    ],
                  ),
                if (foe.bossRewards.isNotEmpty)
                  RaSandBlock(
                    label: i18n.t('ra_sand.foe.shown'),
                    child: RaSandChips.items(catalogue, foe.bossRewards),
                  ),
              ],
            ),
          if (foe.livestock case final animal?)
            RaSandSection(
              title: i18n.t('ra_sand.foe.prey'),
              note: i18n.t('ra_sand.foe.preyNote'),
              children: [
                RaSandChips.items(catalogue, [animal.itemId]),
                if (animal.rareItemId.isNotEmpty)
                  RaSandBlock(
                    label: i18n.t('ra_sand.foe.rare'),
                    child: RaSandChips.items(catalogue, [animal.rareItemId]),
                  ),
                if (animal.fenceId.isNotEmpty)
                  RaSandBlock(
                    label: i18n.t('ra_sand.foe.fence'),
                    child: RaSandLinkChip(label: names.trap(animal.fenceId)),
                  ),
              ],
            ),
          if (foe.racer case final racer?)
            RaSandSection(
              title: i18n.t('ra_sand.tab.races'),
              note: i18n.t('ra_sand.race.valuesNote'),
              children: [
                RaSandRaceValues(races: catalogue.races, racer: racer),
                const SizedBox(height: 10),
                RaSandChips.items(catalogue, [racer.itemId]),
                if (racer.id == enemyId && racer.wildId.isNotEmpty)
                  RaSandBlock(
                    label: i18n.t('ra_sand.race.wild'),
                    child: RaSandEnemyChip(enemyId: racer.wildId),
                  ),
              ],
            ),
          _Sites(
            sites: sites,
            levels: levels,
            i18n: i18n,
            onRetry: () => ref
              ..invalidate(raSandLevelsOfProvider)
              ..invalidate(raSandRegionsOfProvider),
          ),
          if (raids.isNotEmpty)
            RaSandSection(
              title: i18n.t('ra_sand.foe.raids'),
              count: raids.length,
              children: [
                RaSandMoreChips(
                  i18n: i18n,
                  children: [
                    for (final entry in raids)
                      RaSandLinkChip(
                        label: raSandRaidName(entry),
                        trailing: '×${entry.raid.enemies[enemyId]}',
                        onTap: () => showRdSheet<void>(
                          context: context,
                          builder: (_) => _RaidSheet(
                            catalogue: catalogue,
                            entry: entry,
                            i18n: i18n,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          if (factions.isNotEmpty)
            RaSandSection(
              title: i18n.t('ra_sand.rift.factions'),
              note: i18n.t('ra_sand.rift.factionsNote'),
              children: [
                for (final faction in factions)
                  RaSandBlock(
                    label: faction.name,
                    child: RaSandMoreChips(
                      i18n: i18n,
                      first: 6,
                      children: [
                        for (final MapEntry(:key, :value)
                            in faction.replaces.entries)
                          if (value == enemyId)
                            RaSandEnemyChip(enemyId: key, linked: false),
                      ],
                    ),
                  ),
              ],
            ),
        ];
      },
    );
  }
}

class _Head extends ConsumerWidget {
  const _Head({required this.enemyId, required this.i18n});

  final String enemyId;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(raSandNamesProvider);
    final archived = names.enemies.containsKey(enemyId) &&
        ref.watch(nexusToolsProvider).any(
              (tool) => tool.id == enemiesTool.id && tool.available,
            );
    return RdCard.tile(
      child: Row(
        children: [
          EnemyPortrait(
            enemyId: enemyId,
            size: context.rdLayout == RdLayout.compact ? 56 : 72,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(names.enemy(enemyId), style: RdText.sectionTitle),
                if (archived) ...[
                  const SizedBox(height: 10),
                  RdButton(
                    key: const ValueKey('ra-sand-to-archive'),
                    label: i18n.t('ra_sand.foe.archive'),
                    icon: Icons.open_in_new,
                    onPressed: () => context.push(enemyPath(enemyId)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The sites whose level has the enemy, from the level index.
class _Sites extends StatelessWidget {
  const _Sites({
    required this.sites,
    required this.levels,
    required this.i18n,
    required this.onRetry,
  });

  final List<(RaSandSite, LevelIndexEnemy)> sites;
  final AsyncValue<Map<String, LevelIndexEntry>> levels;
  final NexusI18n i18n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => RaSandSection(
        title: i18n.t('ra_sand.foe.sites'),
        count: sites.isEmpty ? null : sites.length,
        note: sites.isEmpty ? null : i18n.t('ra_sand.foe.sitesNote'),
        children: [
          if (sites.isNotEmpty)
            RaSandMoreChips(
              i18n: i18n,
              children: [
                for (final (site, enemy) in sites)
                  RaSandLinkChip(
                    key: ValueKey('ra-sand-to-${site.id}'),
                    label: site.name,
                    trailing:
                        enemy.isOnlyNamed ? null : '×${raSandListedOf(enemy)}',
                    onTap: () => context.push(raSandSitePath(site.id)),
                  ),
              ],
            )
          else if (levels.hasError && !levels.isLoading)
            ToolFailureView(
              i18n: i18n,
              error: levels.error!,
              onRetry: onRetry,
              layout: RdStateLayout.left,
            )
          else
            Text(
              i18n.t(
                levels.hasValue ? 'ra_sand.foe.noSites' : 'kit.loading',
              ),
              style: RdText.small,
            ),
        ],
      );
}

/// All of an enemy that the waves of a level list. One run sends fewer when
/// some are random: draws that exclude each other are all counted.
int raSandListedOf(LevelIndexEnemy enemy) =>
    enemy.countWith(enemy.hiddenCounts.keys.toSet()) +
    enemy.randomCount +
    enemy.branchCount;

class _RaidSheet extends StatelessWidget {
  const _RaidSheet({
    required this.catalogue,
    required this.entry,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandNumberedRaid entry;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdSheetFrame(
        title: raSandRaidName(entry),
        closeLabel: i18n.t('kit.viewer.close'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              i18n.t('ra_sand.raid.total', {'count': entry.raid.total}),
              style: RdText.small,
            ),
            const SizedBox(height: 10),
            RaSandChips(
              children: [
                for (final MapEntry(key: id, value: count)
                    in entry.raid.enemies.entries)
                  RaSandEnemyChip(
                    enemyId: id,
                    trailing: '×$count',
                    linked: false,
                  ),
              ],
            ),
            if (entry.raid.rewards.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                '${i18n.t('ra_sand.raid.rewards')}  '
                '${entry.raid.rewards.map(catalogue.nameOf).join(' · ')}',
                style: RdText.small.copyWith(height: 1.4),
              ),
            ],
          ],
        ),
      );
}
