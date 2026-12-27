import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/number_format.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// The scenarios by area and the frontier stages; then what changes a run.
class RaAnchorStagesTab extends ConsumerWidget {
  const RaAnchorStagesTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final stages = index.search(guide.stages, query);
    final zones = <(RaAnchorZone, List<RaAnchorStage>)>[
      for (final zone in guide.zones)
        (
          zone,
          [
            for (final stage in stages)
              if (stage.zoneId == zone.id) stage,
          ]
        ),
    ];
    final others = [
      for (final stage in stages)
        if (!guide.zones.any((zone) => zone.id == stage.zoneId)) stage,
    ];
    final difficulties = index.search(guide.difficulties, query);
    final modes = index.search(guide.modes, query);
    final weathers = index.search(guide.weathers, query);
    final squads = index.search(guide.squads, query);
    final notice = [
      if (raAnchorSourceNotice(i18n, guide) case final notice?) notice,
    ];
    RaAnchorGroup groupOf(String title, List<RaAnchorStage> stages) =>
        RaAnchorGroup(
          title: title,
          count: stages.length,
          minTileWidth: 340,
          builder: (place) => _StageCard(stages[place], i18n),
        );
    return RaAnchorSections(
      tab: RaAnchorTab.stages,
      sections: [
        RaAnchorSectionView(
          id: 'stages',
          title: i18n.t('ra_anchor.tab.stages'),
          count: stages.length,
          builder: () => RaAnchorList(
            name: 'stages',
            i18n: i18n,
            leading: notice,
            groups: [
              for (final (zone, stages) in zones)
                groupOf(raAnchorZoneName(i18n, zone, stages), stages),
              groupOf(i18n.t('ra_anchor.stage.other'), others),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'rules',
          title: i18n.t('ra_anchor.stages.rules'),
          count: difficulties.length +
              modes.length +
              weathers.length +
              squads.length,
          builder: () => RaAnchorList(
            name: 'stage-rules',
            i18n: i18n,
            leading: notice,
            groups: [
              RaAnchorGroup(
                title: i18n.t('ra_anchor.rules.modes'),
                count: modes.length,
                minTileWidth: 380,
                builder: (place) => _RuleCard(
                  title: modes[place].name,
                  factor: modes[place].factor,
                  text: modes[place].text,
                  i18n: i18n,
                ),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.rules.difficulty'),
                note: i18n.t('ra_anchor.rules.difficultyNote'),
                count: difficulties.length,
                minTileWidth: 380,
                builder: (place) => _RuleCard(
                  title: 'Lv.${difficulties[place].level}',
                  factor: difficulties[place].factor,
                  text: difficulties[place].text,
                  quiet: difficulties[place].conditions.join('\n'),
                  i18n: i18n,
                ),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.rules.squads'),
                count: squads.length,
                minTileWidth: 380,
                builder: (place) => _SquadCard(squads[place]),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.rules.weather'),
                count: weathers.length,
                minTileWidth: 380,
                builder: (place) => _RuleCard(
                  title: weathers[place].name,
                  text: weathers[place].effect,
                  quiet: weathers[place].text,
                  i18n: i18n,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The name of an area. The table has it in Chinese and, in small print, in
/// English; for the frontier's the app has the game's own word.
String raAnchorZoneName(
  NexusI18n i18n,
  RaAnchorZone zone,
  List<RaAnchorStage> stages,
) {
  if (stages.any((stage) => stage.isFrontier)) {
    return i18n.t('ra_anchor.stage.frontier');
  }
  if (zone.englishName.isEmpty || i18n.locale == 'cn' || i18n.locale == 'tw') {
    return zone.name;
  }
  return i18n.locale == 'en'
      ? zone.englishName
      : '${zone.name} · ${zone.englishName}';
}

class _StageCard extends StatelessWidget {
  const _StageCard(this.stage, this.i18n);

  final RaAnchorStage stage;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RaAnchorTapCard(
        key: ValueKey('ra-anchor-stage-${stage.id}'),
        onTap: () => context.push(raAnchorStagePath(stage.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: stage.code,
                    style: const TextStyle(color: RdColors.accentHover),
                  ),
                  TextSpan(text: '  ${stage.name}'),
                ],
              ),
              style: RdText.sectionTitle,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                RdPill(
                  label: i18n.t(
                    stage.days == 1 ? 'ra_anchor.day' : 'ra_anchor.days',
                    {'count': stage.days},
                  ),
                ),
                RdPill(
                  label: '${i18n.t('ra_anchor.buildScore')} ${stage.target}',
                ),
                if (stage.isFrontier)
                  RdPill(
                    label: i18n.t(
                      'ra_anchor.maxDifficulty',
                      {'level': stage.maxDifficulty},
                    ),
                  ),
              ],
            ),
            if (stage.goal.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                stage.goal,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RdText.small.copyWith(height: 1.45),
              ),
            ],
          ],
        ),
      );
}

class _RuleCard extends StatelessWidget {
  const _RuleCard({
    required this.title,
    required this.text,
    required this.i18n,
    this.quiet = '',
    this.factor,
  });

  final String title;
  final String text;
  final String quiet;
  final double? factor;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdCard.tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: RdText.sectionTitle)),
                if (factor case final factor?)
                  RdPill(
                    label: '${i18n.t('ra_anchor.scoreFactor')} '
                        '×${formatPlanNumber(factor)}',
                  ),
              ],
            ),
            const SizedBox(height: 6),
            RaAnchorText(text),
            if (quiet.isNotEmpty) ...[
              const SizedBox(height: 6),
              RaAnchorText(quiet, style: RdText.small.copyWith(height: 1.5)),
            ],
          ],
        ),
      );
}

class _SquadCard extends StatelessWidget {
  const _SquadCard(this.squad);

  final RaAnchorSquad squad;

  @override
  Widget build(BuildContext context) {
    // Every level repeats what the one before it does.
    var known = const <String>{};
    final levels = <(RaAnchorSquadLevel, String)>[];
    for (final level in squad.levels) {
      final lines = level.effect.split('\n');
      final added = [
        for (final line in lines)
          if (!known.contains(line)) line,
      ];
      levels.add((level, (added.isEmpty ? lines : added).join('\n')));
      known = {...known, ...lines};
    }
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(squad.name, style: RdText.sectionTitle),
          for (final (place, (level, effect)) in levels.indexed) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 40,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Lv.${place + 1}', style: RdText.small),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RaAnchorText(effect),
                      if (level.condition.isNotEmpty)
                        Text(level.condition, style: RdText.small),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
