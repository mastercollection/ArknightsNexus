import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemy_widgets.dart';
import '../../shared/number_format.dart';
import '../ra_browse.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// The races of the slugs: who can run and how well, what they learn, what
/// lies on the track and what winning gives.
class RaSandRacesTab extends ConsumerWidget {
  const RaSandRacesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final races = search.catalogue.races;
    final order = ref.watch(raSandRaceOrderProvider);
    final racers = raSandRacersBy(search.racers(), order);
    final items = search.raceItems();
    final traits = search.raceTraits();
    final medals = search.medals();
    // Their names are links; without the sites the medals stand alone.
    final sites = ref.watch(raSandRegionsProvider).valueOrNull;
    return RaSandTabBody(
      filters: [
        RaChipBar<int>(
          name: 'sand-race-order',
          single: true,
          selected: {if (order != null) order},
          onChanged: (order) => ref
              .read(raSandRaceOrderProvider.notifier)
              .state = order.firstOrNull,
          options: [
            for (final (index, (name, _)) in races.attributes.indexed)
              (
                value: index,
                label: i18n.t('ra_sand.race.orderBy', {'name': name}),
                count: null,
              ),
          ],
        ),
      ],
      child: racers.isEmpty && items.isEmpty && traits.isEmpty && medals.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'races',
              groups: [
                if (racers.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.race.racers'),
                      count: racers.length,
                      note: i18n.t('ra_sand.race.valuesNote'),
                    ),
                    count: racers.length,
                    builder: (context, index) =>
                        _RacerCard(races: races, racer: racers[index]),
                  ),
                if (items.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.race.items'),
                      count: items.length,
                    ),
                    count: items.length,
                    builder: (context, index) =>
                        _RaceItemCard(item: items[index], i18n: i18n),
                  ),
                for (final born in const [true, false])
                  if ([
                    for (final trait in traits)
                      if (trait.isBorn == born) trait,
                  ]
                      case final shown when shown.isNotEmpty)
                    RaSandGroup(
                      minWidth: 260,
                      header: RaSandHeader(
                        title: born ? races.bornName : races.learnedName,
                        count: shown.length,
                        note: born ? i18n.t('ra_sand.race.traitsNote') : null,
                      ),
                      count: shown.length,
                      builder: (context, index) => RaSandCard(
                        child: RaSandText(shown[index].text),
                      ),
                    ),
                if (medals.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.race.medals'),
                      count: medals.length,
                    ),
                    count: medals.length,
                    builder: (context, index) => _MedalCard(
                      medal: medals[index],
                      site: sites?.site(medals[index].siteId),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// [racers] with the highest value at [index] first, else as they are.
List<RaSandRacer> raSandRacersBy(List<RaSandRacer> racers, int? index) {
  if (index == null) {
    return racers;
  }
  int valueOf(RaSandRacer racer) => racer.values.elementAtOrNull(index) ?? 0;
  // Racers with the same value stay in the game's order.
  return [
    for (final value
        in {for (final racer in racers) valueOf(racer)}.toList()
          ..sort((a, b) => b.compareTo(a)))
      for (final racer in racers)
        if (valueOf(racer) == value) racer,
  ];
}

class _RacerCard extends StatelessWidget {
  const _RacerCard({required this.races, required this.racer});

  final RaSandRaces races;
  final RaSandRacer racer;

  @override
  Widget build(BuildContext context) => RaSandCard(
        key: ValueKey('ra-sand-racer-${racer.itemId}'),
        onTap: () => context.push(raSandItemPath(racer.itemId)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                EnemyPortrait(enemyId: racer.id, size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    racer.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            RaSandRaceValues(races: races, racer: racer),
          ],
        ),
      );
}

/// The values of a racer, each against the most any racer has.
class RaSandRaceValues extends StatelessWidget {
  const RaSandRaceValues({
    required this.races,
    required this.racer,
    super.key,
  });

  final RaSandRaces races;
  final RaSandRacer racer;

  @override
  Widget build(BuildContext context) => Table(
        columnWidths: const {
          0: IntrinsicColumnWidth(),
          1: FlexColumnWidth(),
          2: IntrinsicColumnWidth(),
        },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          for (final (index, value) in racer.values.indexed)
            if (races.attributes.elementAtOrNull(index)
                case (
                  final name,
                  final most,
                ))
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(name, style: RdText.small),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: most <= 0 ? 0 : (value / most).clamp(0, 1),
                        minHeight: 6,
                        color: RdColors.accent,
                        backgroundColor: RdColors.surface3,
                      ),
                    ),
                  ),
                  Text(
                    '$value',
                    textAlign: TextAlign.end,
                    style: RdText.mono(fontSize: 12.5, color: RdColors.text),
                  ),
                ],
              ),
        ],
      );
}

class _RaceItemCard extends StatelessWidget {
  const _RaceItemCard({required this.item, required this.i18n});

  final RaSandRaceItem item;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                ),
                if (item.seconds > 0)
                  RdPill(
                    label: i18n.t('ra_sand.race.seconds', {
                      'count': formatPlanNumber(item.seconds),
                    }),
                  ),
              ],
            ),
            if (item.text.isNotEmpty) ...[
              const SizedBox(height: 4),
              RaSandText(item.text),
            ],
          ],
        ),
      );
}

class _MedalCard extends StatelessWidget {
  const _MedalCard({required this.medal, required this.site});

  final RaSandMedal medal;
  final RaSandSite? site;

  @override
  Widget build(BuildContext context) {
    final site = this.site;
    return RaSandCard(
      onTap: site == null ? null : () => context.push(raSandSitePath(site.id)),
      child: Row(
        children: [
          const Icon(
            Icons.emoji_events_outlined,
            size: 22,
            color: RdColors.warningText,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  medal.name,
                  style: RdText.sectionTitle.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 2),
                RaSandText(
                  medal.text,
                  style: RaSandText.body.copyWith(fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (site != null)
            const Icon(Icons.map_outlined, size: 16, color: RdColors.text3),
        ],
      ),
    );
  }
}
