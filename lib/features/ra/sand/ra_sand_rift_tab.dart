import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemy_widgets.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_search.dart';
import 'ra_sand_widgets.dart';

/// The rifts: difficulties, objectives, what they are like and who holds
/// them.
class RaSandRiftTab extends ConsumerWidget {
  const RaSandRiftTab({required this.rift, super.key});

  final RaSandRift rift;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final catalogue = search.catalogue;
    final goals = search.goals(rift);
    final sideGoals = search.sideGoals(rift);
    final fixed = search.fixedRifts(rift);
    final factions = search.factions(rift);
    final teams = search.teams(rift);
    final traits = [
      ('ra_sand.rift.terrains', search.terrains(rift)),
      ('ra_sand.rift.climates', search.climates(rift)),
      ('ra_sand.rift.effects', search.riftEffects(rift)),
    ];
    return RaSandList(
      name: 'rift',
      groups: [
        for (final ladder in rift.ladders)
          if (search.steps(ladder) case final steps when steps.isNotEmpty)
            RaSandGroup(
              header: RaSandHeader(
                title: ladder.name,
                note: i18n.t('ra_sand.rift.ladderNote'),
              ),
              count: steps.length,
              builder: (context, index) => _StepCard(
                catalogue: catalogue,
                step: steps[index],
                i18n: i18n,
              ),
            ),
        if (fixed.isNotEmpty)
          RaSandGroup(
            header: RaSandHeader(title: rift.fixedName, count: fixed.length),
            count: fixed.length,
            builder: (context, index) => RaSandCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fixed[index].name,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  RaSandChips.items(catalogue, fixed[index].rewards),
                ],
              ),
            ),
          ),
        if (goals.isNotEmpty)
          RaSandGroup(
            header: RaSandHeader(
              title: i18n.t('ra_sand.rift.goals'),
              count: goals.length,
              note: i18n.t('ra_sand.rift.goalsNote'),
            ),
            count: goals.length,
            builder: (context, index) => _GoalCard(
              title: goals[index].title,
              text: goals[index].text,
              story: goals[index].story,
              days: goals[index].days,
              i18n: i18n,
            ),
          ),
        if (sideGoals.isNotEmpty)
          RaSandGroup(
            header: RaSandHeader(
              title: i18n.t('ra_sand.rift.sideGoals'),
              count: sideGoals.length,
            ),
            count: sideGoals.length,
            builder: (context, index) => _GoalCard(
              title: sideGoals[index].name,
              text: sideGoals[index].text,
              i18n: i18n,
            ),
          ),
        if (traits.any((entry) => entry.$2.isNotEmpty))
          RaSandGroup.single(
            RaSandSection(
              title: i18n.t('ra_sand.rift.traits'),
              note: i18n.t('ra_sand.rift.traitsNote'),
              children: [
                for (final (label, entries) in traits)
                  if (entries.isNotEmpty)
                    RaSandBlock(
                      label: i18n.t(label),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final entry in entries)
                            RaSandLinkChip(label: raSandOneLine(entry.name)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        if (factions.isNotEmpty)
          RaSandGroup(
            minWidth: 260,
            header: RaSandHeader(
              title: i18n.t('ra_sand.rift.factions'),
              count: factions.length,
              note: i18n.t('ra_sand.rift.factionsNote'),
            ),
            count: factions.length,
            builder: (context, index) => _FactionCard(
              faction: factions[index],
              i18n: i18n,
            ),
          ),
        if (teams.isNotEmpty)
          RaSandGroup(
            minWidth: 340,
            header: RaSandHeader(
              title: i18n.t('ra_sand.rift.teams'),
              count: teams.length,
              note: raSandPlain(rift.teamText),
            ),
            count: teams.length,
            builder: (context, index) =>
                _TeamCard(team: teams[index], i18n: i18n),
          ),
      ],
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.catalogue,
    required this.step,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandStep step;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: RdColors.accentSoft,
                    borderRadius: BorderRadius.circular(RdRadii.chip),
                  ),
                  child: Text(
                    '${step.level}',
                    style: RdText.mono(
                      fontSize: 15,
                      color: RdColors.accentText,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RaSandText(
                    step.text,
                    style: RaSandText.body.copyWith(color: RdColors.text),
                  ),
                ),
              ],
            ),
            if (step.rewards.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '${i18n.t('ra_sand.rift.rewards')}  '
                '${step.rewards.map(catalogue.nameOf).join(' · ')}',
                style: RdText.small.copyWith(height: 1.45),
              ),
            ],
          ],
        ),
      );
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.title,
    required this.text,
    required this.i18n,
    this.story = '',
    this.days,
  });

  final String title;
  final String text;
  final String story;
  final int? days;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: RdText.small)),
                if (days case final days?)
                  RdPill(label: raSandDays(i18n, days)),
              ],
            ),
            const SizedBox(height: 3),
            RaSandText(
              text,
              style: RaSandText.body.copyWith(
                color: RdColors.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (story.isNotEmpty) ...[
              const SizedBox(height: 4),
              RaSandText(story, style: RaSandText.story),
            ],
          ],
        ),
      );
}

class _FactionCard extends StatelessWidget {
  const _FactionCard({required this.faction, required this.i18n});

  final RaSandFaction faction;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        key: ValueKey('ra-sand-faction-${faction.id}'),
        onTap: faction.replaces.isEmpty
            ? null
            : () => showRdSheet<void>(
                  context: context,
                  builder: (_) => _FactionSheet(faction: faction),
                ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    faction.name,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    faction.replaces.isEmpty
                        ? i18n.t('ra_sand.rift.replacesNone')
                        : i18n.t('ra_sand.rift.replaces', {
                            'count': faction.replaces.length,
                          }),
                    style: RdText.small,
                  ),
                ],
              ),
            ),
            if (faction.replaces.isNotEmpty)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: RdColors.text3,
              ),
          ],
        ),
      );
}

/// Which enemy comes in place of which.
class _FactionSheet extends ConsumerWidget {
  const _FactionSheet({required this.faction});

  final RaSandFaction faction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final names = ref.watch(raSandNamesProvider);
    final pairs = faction.replaces.entries.toList();
    Widget side(String enemyId) => Expanded(
          child: Row(
            children: [
              EnemyPortrait(enemyId: enemyId, size: 32),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  names.enemy(enemyId),
                  style: const TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    color: RdColors.text,
                  ),
                ),
              ),
            ],
          ),
        );
    return RdSheetFrame(
      title: faction.name,
      closeLabel: i18n.t('kit.viewer.close'),
      scrollable: false,
      sheetHeight: MediaQuery.sizeOf(context).height * 0.8,
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: pairs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) => Row(
          children: [
            side(pairs[index].key),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.arrow_forward,
                size: 16,
                color: RdColors.text3,
              ),
            ),
            side(pairs[index].value),
          ],
        ),
      ),
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({required this.team, required this.i18n});

  final RaSandTeam team;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(team.name, style: RdText.sectionTitle.copyWith(fontSize: 14)),
            const SizedBox(height: 4),
            RaSandText(team.text, style: RaSandText.story),
            const SizedBox(height: 8),
            for (final (index, effect) in team.levels.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${index + 1}',
                        style: RdText.mono(
                          fontSize: 13,
                          color: RdColors.accentText,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RaSandText(effect),
                          RaSandInBattle(
                            team.inBattle.elementAtOrNull(index) ?? '',
                            shown: [effect],
                            guessed: true,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
}
