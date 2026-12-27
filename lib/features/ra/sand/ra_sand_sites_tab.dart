import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// The sites with what they give; one opens its map.
class RaSandSitesTab extends ConsumerWidget {
  const RaSandSitesTab({required this.regions, super.key});

  final RaSandRegions regions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final catalogue = search.catalogue;
    final items = ref.watch(raSandSiteItemsProvider);
    final found = search.sites(regions);
    // Every one of the picked items: where wood and stone are found at once.
    final shown = [
      for (final site in found)
        if (items.every(site.rewards.contains)) site,
    ];
    final rewards = {
      for (final type in RaSandItemType.values)
        for (final item in catalogue.items)
          if (item.type == type &&
              regions.sites.any((site) => site.rewards.contains(item.id)))
            item.id,
    };
    // The chips are about what a site gives, so a picked one leaves these out.
    final zones = items.isEmpty ? search.zones(regions) : const <RaSandNamed>[];
    final zoneEffects = items.isEmpty
        ? search.zoneEffects(regions)
        : const <RaSandZoneEffect>[];
    final upgrades =
        items.isEmpty ? search.upgrades(regions) : const <RaSandSiteUpgrade>[];
    return RaSandTabBody(
      filters: [
        RaChipBar<String>(
          name: 'sand-reward',
          selected: items,
          onChanged: (items) =>
              ref.read(raSandSiteItemsProvider.notifier).state = items,
          options: [
            for (final id in rewards)
              (
                value: id,
                label: catalogue.nameOf(id),
                count: shown.where((site) => site.rewards.contains(id)).length,
              ),
          ],
        ),
      ],
      child: shown.isEmpty &&
              zones.isEmpty &&
              zoneEffects.isEmpty &&
              upgrades.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'sites',
              groups: [
                if (shown.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.tab.sites'),
                      count: shown.length,
                      note: i18n.t('ra_sand.site.zoneNote'),
                    ),
                    count: shown.length,
                    builder: (context, index) => _SiteCard(
                      catalogue: catalogue,
                      site: shown[index],
                      i18n: i18n,
                    ),
                  ),
                if (zones.isNotEmpty)
                  RaSandGroup.single(
                    RaSandSection(
                      title: i18n.t('ra_sand.site.zones'),
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final zone in zones)
                              RaSandLinkChip(label: zone.name),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (zoneEffects.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.site.zoneEffects'),
                      note: i18n.t('ra_sand.site.zoneEffectsNote'),
                    ),
                    count: zoneEffects.length,
                    builder: (context, index) =>
                        _ZoneEffectCard(effect: zoneEffects[index]),
                  ),
                if (upgrades.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.site.upgrades'),
                    ),
                    count: upgrades.length,
                    builder: (context, index) {
                      final upgrade = upgrades[index];
                      return RaSandCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              upgrade.name,
                              style: RdText.sectionTitle.copyWith(fontSize: 14),
                            ),
                            const SizedBox(height: 4),
                            RaSandText(upgrade.effect),
                            RaSandInBattle(
                              upgrade.inBattle,
                              shown: [upgrade.effect],
                            ),
                            const SizedBox(height: 4),
                            RaSandText(
                              upgrade.condition,
                              style: RaSandText.story,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
    );
  }
}

class _ZoneEffectCard extends StatelessWidget {
  const _ZoneEffectCard({required this.effect});

  final RaSandZoneEffect effect;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    effect.name,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                ),
                if (effect.zoneName.isNotEmpty) RdPill(label: effect.zoneName),
              ],
            ),
            const SizedBox(height: 4),
            RaSandText(effect.effect),
            if (effect.text.isNotEmpty) ...[
              const SizedBox(height: 4),
              RaSandText(effect.text, style: RaSandText.story),
            ],
          ],
        ),
      );
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.catalogue,
    required this.site,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandSite site;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        key: ValueKey('ra-sand-site-${site.id}'),
        onTap: () => context.push(raSandSitePath(site.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    site.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                ),
                if (site.isTraining) ...[
                  const SizedBox(width: 8),
                  RdPill(label: i18n.t('ra_sand.site.training')),
                ],
                const SizedBox(width: 8),
                const Icon(
                  Icons.map_outlined,
                  size: 16,
                  color: RdColors.text3,
                ),
              ],
            ),
            if (site.text.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                raSandOneLine(site.text),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RaSandText.body.copyWith(fontSize: 12.5),
              ),
            ],
            if (site.rewards.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final id in site.rewards)
                    RdPill(label: catalogue.nameOf(id)),
                ],
              ),
            ],
          ],
        ),
      );
}
