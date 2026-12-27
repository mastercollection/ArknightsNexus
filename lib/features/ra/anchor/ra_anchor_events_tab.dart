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

const raAnchorTaskKindFilter = 'task-kind';
const raAnchorTaskDifficultyFilter = 'task-difficulty';

const _difficulties = ['EASY', 'NORMAL', 'HARD'];

/// The tasks of the stages, the scenes that send operators out, and the
/// storyline.
class RaAnchorEventsTab extends ConsumerWidget {
  const RaAnchorEventsTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final kind = ref.watch(raAnchorFilterProvider(raAnchorTaskKindFilter));
    final difficulty =
        ref.watch(raAnchorFilterProvider(raAnchorTaskDifficultyFilter));
    final tasks = index.search(guide.tasks, query);
    final shown = [
      for (final task in tasks)
        if ((kind == null || task.kind == kind) &&
            (difficulty == null || task.difficulty == difficulty))
          task,
    ];
    final scenes = index.search(index.scenesByTitle.values, query);
    final quests = index.search(guide.quests, query);
    final notice = [
      if (raAnchorSourceNotice(i18n, guide) case final notice?) notice,
    ];
    return RaAnchorSections(
      tab: RaAnchorTab.events,
      sections: [
        RaAnchorSectionView(
          id: 'tasks',
          title: i18n.t('ra_anchor.events.tasks'),
          count: tasks.length,
          builder: () => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RaAnchorFilterBar(
                filters: [
                  RaAnchorFilter(
                    name: raAnchorTaskKindFilter,
                    options: [
                      for (final kind in raAnchorTaskKinds)
                        (
                          value: kind,
                          label: i18n.t('ra_anchor.task.$kind'),
                          count:
                              tasks.where((task) => task.kind == kind).length,
                        ),
                    ],
                  ),
                  RaAnchorFilter(
                    name: raAnchorTaskDifficultyFilter,
                    options: [
                      for (final id in _difficulties)
                        (
                          value: id,
                          label: i18n.t('ra_anchor.task.$id'),
                          count: tasks
                              .where(
                                (task) =>
                                    task.difficulty == id &&
                                    (kind == null || task.kind == kind),
                              )
                              .length,
                        ),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: RaAnchorList(
                  name: 'tasks-$kind-$difficulty',
                  i18n: i18n,
                  leading: notice,
                  groups: [
                    RaAnchorGroup(
                      count: shown.length,
                      minTileWidth: 380,
                      builder: (place) => RaAnchorTaskCard(
                        task: shown[place],
                        index: index,
                        i18n: i18n,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'scenes',
          title: i18n.t('ra_anchor.events.scenes'),
          count: scenes.length,
          builder: () => RaAnchorList(
            name: 'scenes',
            i18n: i18n,
            leading: notice,
            groups: [
              RaAnchorGroup(
                title: i18n.t('ra_anchor.events.scenes'),
                note: i18n.t('ra_anchor.scene.note'),
                count: scenes.length,
                minTileWidth: 420,
                builder: (place) => _SceneCard(scenes[place], i18n),
              ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'story',
          title: i18n.t('ra_anchor.events.story'),
          count: quests.length,
          builder: () => RaAnchorList(
            name: 'story',
            i18n: i18n,
            leading: notice,
            groups: [
              for (final isMain in [true, false])
                if ([
                  for (final line in quests)
                    if (line.isMain == isMain) line,
                ]
                    case final lines)
                  RaAnchorGroup(
                    title: i18n.t(
                      isMain ? 'ra_anchor.story.main' : 'ra_anchor.story.side',
                    ),
                    count: lines.length,
                    minTileWidth: 420,
                    builder: (place) => _QuestCard(lines[place], index),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class RaAnchorTaskCard extends StatelessWidget {
  const RaAnchorTaskCard({
    required this.task,
    required this.index,
    required this.i18n,
    this.showStages = true,
    super.key,
  });

  final RaAnchorTask task;
  final RaAnchorIndex index;
  final NexusI18n i18n;

  /// False on a stage's own page.
  final bool showStages;

  @override
  Widget build(BuildContext context) {
    final rewards = index.rewardsOf(task);
    final stages = index.stagesOfTask(task.id);
    return RdCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RaAnchorText(
            task.text,
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.w600,
              color: RdColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (task.kind.isNotEmpty)
                RdPill(label: raAnchorLabel(i18n, 'task', task.kind)),
              if (task.difficulty.isNotEmpty)
                RdPill(
                  label: raAnchorLabel(i18n, 'task', task.difficulty),
                  textColor: switch (task.difficulty) {
                    'HARD' => RdColors.dangerText,
                    'NORMAL' => RdColors.warningText,
                    _ => RdColors.text2,
                  },
                ),
              RdPill(
                label: '${i18n.t('ra_anchor.buildScore')} +${task.score}',
              ),
            ],
          ),
          if (task.deliveries.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.task.deliver')),
            RaAnchorAmounts(index: index, amounts: task.deliveries),
          ],
          if (rewards.certain.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.rewards')),
            RaAnchorAmounts(index: index, amounts: rewards.certain),
          ],
          for (final draw in rewards.draws) ...[
            RaAnchorCaption(
              draw.times > 1
                  ? i18n.t('ra_anchor.task.draws', {'count': draw.times})
                  : i18n.t('ra_anchor.task.oneOf'),
            ),
            RaAnchorFoldedWrap(
              i18n: i18n,
              limit: 3,
              children: [
                for (final option in draw.options)
                  RaAnchorItemChip(
                    index: index,
                    itemId: option.itemId,
                    note: '×${option.counts.map(formatPlanNumber).join('/')}',
                  ),
              ],
            ),
          ],
          if (showStages && stages.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              stages.map((stage) => stage.code).join(' · '),
              style: RdText.small,
            ),
          ],
        ],
      ),
    );
  }
}

/// The class names the app has, by the game's ids.
const _professions = {
  'PIONEER': 'Vanguard',
  'WARRIOR': 'Guard',
  'TANK': 'Defender',
  'SNIPER': 'Sniper',
  'CASTER': 'Caster',
  'MEDIC': 'Medic',
  'SUPPORT': 'Supporter',
  'SPECIAL': 'Specialist',
};

/// A scene with its versions.
class _SceneCard extends StatelessWidget {
  const _SceneCard(this.versions, this.i18n);

  final List<RaAnchorScene> versions;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(versions.first.title, style: RdText.sectionTitle),
          for (final (place, scene) in versions.indexed) ...[
            const SizedBox(height: 12),
            if (versions.length > 1)
              Text(
                i18n.t('ra_anchor.scene.version', {'number': place + 1}),
                style: RdText.small.copyWith(fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 4),
            _FoldedText(scene.text, i18n),
            const SizedBox(height: 8),
            for (final choice in scene.choices)
              if (choice.operators > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.groups_outlined,
                        size: 16,
                        color: RdColors.text3,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            '${i18n.profession(_professions[choice.profession] ?? choice.profession)}'
                                ' ×${choice.operators}',
                            if (choice.elite > 0)
                              i18n.t(
                                'ra_anchor.scene.elite',
                                {'level': choice.elite},
                              ),
                          ].join(' · '),
                          style: const TextStyle(
                            fontSize: 13,
                            color: RdColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

/// Two lines of prose, and all of it after a tap.
class _FoldedText extends StatefulWidget {
  const _FoldedText(this.text, this.i18n);

  final String text;
  final NexusI18n i18n;

  @override
  State<_FoldedText> createState() => _FoldedTextState();
}

class _FoldedTextState extends State<_FoldedText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        expanded: _open,
        child: InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Text(
                  widget.text,
                  maxLines: _open ? null : 2,
                  overflow: _open ? null : TextOverflow.ellipsis,
                  style: RaAnchorText.defaultStyle,
                ),
              ),
              Icon(
                _open ? Icons.expand_less : Icons.expand_more,
                size: 18,
                color: RdColors.text3,
              ),
            ],
          ),
        ),
      );
}

class _QuestCard extends StatelessWidget {
  const _QuestCard(this.line, this.index);

  final RaAnchorQuestLine line;
  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context) => RdCard.tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(line.title, style: RdText.sectionTitle),
            const SizedBox(height: 6),
            RaAnchorText(line.text),
            for (final (place, quest) in line.quests.indexed)
              // The table has some steps twice in a row.
              if (place == 0 ||
                  quest.title != line.quests[place - 1].title ||
                  quest.goal != line.quests[place - 1].goal) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quest.title,
                            style: RdText.body
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          Text(quest.goal, style: RdText.small),
                        ],
                      ),
                    ),
                    if (index.stage(quest.stageId ?? '') case final stage?) ...[
                      const SizedBox(width: 8),
                      RdChip(
                        label: stage.code,
                        onPressed: () =>
                            context.push(raAnchorStagePath(stage.id)),
                      ),
                    ],
                  ],
                ),
              ],
          ],
        ),
      );
}
