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

bool _isOf(RaSandEncounter encounter, RaSandEncounterGroup group) =>
    switch (group) {
      RaSandEncounterGroup.event => !encounter.hasDispatch,
      RaSandEncounterGroup.dispatch => encounter.hasDispatch,
      RaSandEncounterGroup.quest => encounter.isQuest,
    };

/// The encounters, those with a dispatch among them.
class RaSandEncountersTab extends ConsumerWidget {
  const RaSandEncountersTab({required this.events, super.key});

  final RaSandEvents events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final groups = ref.watch(raSandEncounterGroupsProvider);
    final found = search.encounters(events);
    final shown = [
      for (final encounter in found)
        if (groups.isEmpty || groups.any((group) => _isOf(encounter, group)))
          encounter,
    ];
    // They belong to no kind of encounter, so a picked one leaves them out.
    final effects =
        groups.isEmpty ? search.effects(events) : const <RaSandLastingEffect>[];
    return RaSandTabBody(
      filters: [
        RaChipBar<RaSandEncounterGroup>(
          name: 'sand-encounter',
          selected: groups,
          onChanged: (groups) =>
              ref.read(raSandEncounterGroupsProvider.notifier).state = groups,
          options: [
            for (final group in RaSandEncounterGroup.values)
              (
                value: group,
                label: i18n.t('ra_sand.encounter.${group.name}'),
                count:
                    found.where((encounter) => _isOf(encounter, group)).length,
              ),
          ],
        ),
      ],
      child: shown.isEmpty && effects.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'encounters',
              groups: [
                if (shown.isNotEmpty)
                  RaSandGroup(
                    count: shown.length,
                    builder: (context, index) => _EncounterCard(
                      encounter: shown[index],
                      i18n: i18n,
                    ),
                  ),
                if (effects.isNotEmpty)
                  RaSandGroup(
                    header: RaSandHeader(
                      title: i18n.t('ra_sand.encounter.effects'),
                      count: effects.length,
                      note: i18n.t('ra_sand.encounter.effectsNote'),
                    ),
                    count: effects.length,
                    builder: (context, index) => RaSandCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                RaSandText(effects[index].text),
                                RaSandInBattle(
                                  effects[index].inBattle,
                                  shown: [
                                    effects[index].text,
                                    raSandDays(i18n, effects[index].days),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          RdPill(
                            label: raSandDays(i18n, effects[index].days),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _EncounterCard extends StatelessWidget {
  const _EncounterCard({required this.encounter, required this.i18n});

  final RaSandEncounter encounter;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        key: ValueKey('ra-sand-encounter-${encounter.id}'),
        onTap: () => context.push(raSandEncounterPath(encounter.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              encounter.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RdText.sectionTitle.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 3),
            Text(
              [
                if (encounter.isQuest) i18n.t('ra_sand.encounter.quest'),
                if (encounter.hasDispatch)
                  i18n.t('ra_sand.encounter.dispatch')
                else if (!encounter.isQuest)
                  i18n.t('ra_sand.encounter.event'),
                i18n.t('ra_sand.encounter.scenes', {
                  'count': encounter.scenes.length,
                }),
              ].join(' · '),
              style: RdText.small,
            ),
            const SizedBox(height: 5),
            Text(
              raSandOneLine(encounter.scenes.first.text),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: RaSandText.body.copyWith(fontSize: 12.5),
            ),
          ],
        ),
      );
}
