import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemy_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

bool _isOf(RaSandFoe foe, RaSandFoeKind kind) => switch (kind) {
      RaSandFoeKind.drops => foe.drops.isNotEmpty,
      RaSandFoeKind.prey => foe.livestock != null,
      RaSandFoeKind.racers => foe.racer != null,
      RaSandFoeKind.bosses => foe.bossRewards.isNotEmpty,
      RaSandFoeKind.raids => foe.raidTypes.isNotEmpty,
    };

/// The enemies of the mode with what they leave.
class RaSandFoesTab extends ConsumerWidget {
  const RaSandFoesTab({required this.regions, super.key});

  final RaSandRegions regions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final kinds = ref.watch(raSandFoeKindsProvider);
    final found = search.foes(regions);
    final shown = [
      for (final foe in found)
        if (kinds.isEmpty || kinds.any((kind) => _isOf(foe, kind))) foe,
    ];
    // The tower is a device, so it has no enemy page.
    final devices =
        kinds.isEmpty ? search.devices(regions) : const <RaSandBossReward>[];
    return RaSandTabBody(
      filters: [
        RaChipBar<RaSandFoeKind>(
          name: 'sand-foe',
          selected: kinds,
          onChanged: (kinds) =>
              ref.read(raSandFoeKindsProvider.notifier).state = kinds,
          options: [
            for (final kind in RaSandFoeKind.values)
              (
                value: kind,
                label: i18n.t('ra_sand.foe.${kind.name}'),
                count: found.where((foe) => _isOf(foe, kind)).length,
              ),
          ],
        ),
      ],
      child: shown.isEmpty && devices.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'enemies',
              groups: [
                if (shown.isNotEmpty)
                  RaSandGroup(
                    count: shown.length,
                    builder: (context, index) => _FoeCard(
                      catalogue: search.catalogue,
                      foe: shown[index],
                      name: search.names.enemy(shown[index].enemyId),
                      i18n: i18n,
                    ),
                  ),
                for (final device in devices)
                  RaSandGroup.single(
                    RaSandSection(
                      title: search.names.trap(device.unitId),
                      note: i18n.t('ra_sand.foe.shown'),
                      children: [
                        RaSandChips.items(search.catalogue, device.rewards),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _FoeCard extends StatelessWidget {
  const _FoeCard({
    required this.catalogue,
    required this.foe,
    required this.name,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandFoe foe;
  final String name;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final livestock = foe.livestock;
    return RaSandCard(
      key: ValueKey('ra-sand-enemy-${foe.enemyId}'),
      onTap: () => context.push(raSandEnemyPath(foe.enemyId)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EnemyPortrait(enemyId: foe.enemyId, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
                for (final (label, value) in [
                  (
                    'ra_sand.foe.drops',
                    [
                      for (final drop in foe.drops)
                        '${catalogue.nameOf(drop.itemId)} ×${drop.count}',
                    ].join(' · '),
                  ),
                  (
                    'ra_sand.foe.bosses',
                    foe.bossRewards.map(catalogue.nameOf).join(' · '),
                  ),
                  (
                    'ra_sand.foe.prey',
                    livestock == null ? '' : catalogue.nameOf(livestock.itemId),
                  ),
                  (
                    'ra_sand.foe.racers',
                    foe.racer == null
                        ? ''
                        : catalogue.nameOf(foe.racer!.itemId),
                  ),
                  (
                    'ra_sand.foe.raids',
                    [for (final type in foe.raidTypes) type.name].join(' · '),
                  ),
                ])
                  if (value.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${i18n.t(label)}  ',
                              style: const TextStyle(color: RdColors.text3),
                            ),
                            TextSpan(text: value),
                          ],
                        ),
                        style: RaSandText.body.copyWith(
                          fontSize: 12.5,
                          height: 1.4,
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

/// The raids by kind, each with its enemies.
class RaSandRaidsTab extends ConsumerWidget {
  const RaSandRaidsTab({required this.regions, super.key});

  final RaSandRegions regions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final types = ref.watch(raSandRaidTypesProvider);
    final found = search.raids(regions);
    // Two kinds are both called special raids: they are one here.
    final names = {for (final type in regions.raids) type.name};
    List<RaSandNumberedRaid> of(String name) => [
          for (final entry in found)
            if (entry.type.name == name) entry,
        ];
    final shown = [
      for (final name in names)
        if ((types.isEmpty || types.contains(name)) && of(name).isNotEmpty)
          name,
    ];
    return RaSandTabBody(
      filters: [
        RaChipBar<String>(
          name: 'sand-raid',
          selected: types,
          onChanged: (types) =>
              ref.read(raSandRaidTypesProvider.notifier).state = types,
          options: [
            for (final name in names)
              (value: name, label: name, count: of(name).length),
          ],
        ),
      ],
      child: shown.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'raids',
              groups: [
                RaSandGroup.single(
                  Text(
                    i18n.t('ra_sand.raid.note'),
                    style: RdText.small.copyWith(height: 1.45),
                  ),
                ),
                for (final name in shown)
                  RaSandGroup(
                    minWidth: 380,
                    header: RaSandHeader(title: name, count: of(name).length),
                    count: of(name).length,
                    builder: (context, index) => RaSandRaidCard(
                      catalogue: search.catalogue,
                      entry: of(name)[index],
                      i18n: i18n,
                    ),
                  ),
              ],
            ),
    );
  }
}

class RaSandRaidCard extends StatelessWidget {
  const RaSandRaidCard({
    required this.catalogue,
    required this.entry,
    required this.i18n,
    super.key,
  });

  final RaSandCatalogue catalogue;
  final RaSandNumberedRaid entry;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final raid = entry.raid;
    final mark = raSandRaidMark(raid);
    return RaSandCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  raSandRaidName(entry),
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
              ),
              if (mark != null) ...[
                RdPill(label: i18n.t('ra_sand.raid.${mark.name}')),
                const SizedBox(width: 8),
              ],
              Text(
                i18n.t('ra_sand.raid.total', {'count': raid.total}),
                style: RdText.small,
              ),
            ],
          ),
          const SizedBox(height: 8),
          RaSandChips(
            children: [
              for (final MapEntry(key: id, value: count)
                  in raid.enemies.entries)
                RaSandEnemyChip(enemyId: id, trailing: '×$count'),
            ],
          ),
          if (raid.rewards.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${i18n.t('ra_sand.raid.rewards')}  '
              '${raid.rewards.map(catalogue.nameOf).join(' · ')}',
              style: RdText.small.copyWith(height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}
