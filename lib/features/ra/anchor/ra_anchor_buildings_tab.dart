import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../items/items_providers.dart';
import '../../shared/number_format.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_items_tab.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// The buildings of the base with their upgrades, those of the stages' maps,
/// and what each level of the base asks for.
class RaAnchorBuildingsTab extends ConsumerWidget {
  const RaAnchorBuildingsTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final chains = index.search(index.chains, query);
    final field = index.search(guide.fieldBuildings, query);
    final levels = index.search(guide.baseLevels, query);
    return RaAnchorSections(
      tab: RaAnchorTab.buildings,
      sections: [
        RaAnchorSectionView(
          id: 'base',
          title: i18n.t('ra_anchor.buildings.base'),
          count: chains.length,
          builder: () => RaAnchorList(
            name: 'base-buildings',
            i18n: i18n,
            groups: [
              for (final kind in {
                for (final chain in chains) chain.first.kind,
              })
                if ([
                  for (final chain in chains)
                    if (chain.first.kind == kind) chain,
                ]
                    case final group)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'baseKind', kind),
                    count: group.length,
                    minTileWidth: 340,
                    builder: (place) => _ChainCard(index, group[place], i18n),
                  ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'field',
          title: i18n.t('ra_anchor.buildings.field'),
          count: field.length,
          builder: () => RaAnchorList(
            name: 'field-buildings',
            i18n: i18n,
            groups: [
              for (final kind in {for (final building in field) building.kind})
                if ([
                  for (final building in field)
                    if (building.kind == kind) building,
                ]
                    case final group)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'fieldKind', kind),
                    count: group.length,
                    builder: (place) => _FieldCard(index, group[place], i18n),
                  ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'levels',
          title: i18n.t('ra_anchor.buildings.levels'),
          count: levels.length,
          builder: () => RaAnchorList(
            name: 'base-levels',
            i18n: i18n,
            leading: [
              if (raAnchorSourceNotice(i18n, guide) case final notice?) notice,
            ],
            groups: [
              RaAnchorGroup(
                count: levels.length,
                minTileWidth: 400,
                builder: (place) => _LevelCard(index, levels[place], i18n),
              ),
              RaAnchorGroup(
                title: i18n.t('ra_anchor.scoreRules'),
                note: i18n.t('ra_anchor.scoreRulesNote'),
                count: query.trim().isEmpty ? guide.scoreRules.length : 0,
                minTileWidth: 400,
                builder: (place) => _RuleCard(guide.scoreRules[place]),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChainCard extends StatelessWidget {
  const _ChainCard(this.index, this.chain, this.i18n);

  final RaAnchorIndex index;
  final List<RaAnchorBaseBuilding> chain;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final first = chain.first;
    final item = index.item(first.itemId);
    if (item == null) {
      return const SizedBox.shrink();
    }
    return RaAnchorItemCard(
      item: item,
      extra: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (chain.length > 1)
            RdPill(
              label: i18n.t('ra_anchor.levels', {'count': chain.length}),
              color: RdColors.accentSoft,
              textColor: RdColors.accentText,
            ),
          if (first.score > 0)
            RdPill(
              label: '${i18n.t('ra_anchor.constructScore')} '
                  '${chain.length > 1 ? '${first.score}–${chain.last.score}' : first.score}',
            ),
        ],
      ),
    );
  }
}

class _FieldCard extends StatelessWidget {
  const _FieldCard(this.index, this.building, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorFieldBuilding building;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final item = index.item(building.itemId);
    if (item == null) {
      return const SizedBox.shrink();
    }
    return RaAnchorItemCard(
      item: item,
      extra: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (label, value) in raAnchorFieldFacts(i18n, building))
            RdPill(label: '$label $value'),
        ],
      ),
    );
  }
}

/// The numbers of a field building, without those that are nothing.
List<(String, String)> raAnchorFieldFacts(
  NexusI18n i18n,
  RaAnchorFieldBuilding building,
) =>
    [
      if (building.prosperity != 0)
        (i18n.t('ra_anchor.prosperity'), '${building.prosperity}'),
      if (building.appeal != 0)
        (i18n.t('ra_anchor.appeal'), '${building.appeal}'),
      if (building.limit case final limit?)
        (i18n.t('ra_anchor.limit'), '$limit'),
    ];

class _LevelCard extends ConsumerWidget {
  const _LevelCard(this.index, this.level, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorBaseLevel level;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(itemCodexProvider).valueOrNull;
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Lv.${level.level}', style: RdText.sectionTitle),
          if (level.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            RaAnchorText(level.text),
          ],
          if (level.wonder.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${i18n.t('ra_anchor.wonder')}: ${level.wonder} · '
              '${i18n.t('ra_anchor.constructScore')} +${level.wonderScore}',
              style: RdText.caption,
            ),
          ],
          if (level.unlocks.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.unlocks')),
            for (final unlock in level.unlocks)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  [
                    unlock.text,
                    if (unlock.level > 0) 'Lv.${unlock.level}',
                    if (unlock.count > 0) '${unlock.count}',
                  ].join(' · '),
                  style: RdText.caption,
                ),
              ),
          ],
          if (level.conditions.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.conditions')),
            for (final condition in level.conditions)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _Condition(index, condition, i18n),
              ),
          ],
          if (level.cost.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.cost')),
            RaAnchorAmounts(index: index, amounts: level.cost),
          ],
          if (level.rewards.isNotEmpty) ...[
            RaAnchorCaption(i18n.t('ra_anchor.rewards')),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final reward in level.rewards)
                  RdChip(
                    label:
                        '${items?.byId[reward.itemId]?.name ?? reward.itemId}'
                        ' ×${formatPlanNumber(reward.count)}',
                    onPressed: items?.byId[reward.itemId] == null
                        ? null
                        : () => context.push(
                              '/items/${Uri.encodeComponent(reward.itemId)}',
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

/// A condition in the region's language where its structure is known, else
/// the table's text.
class _Condition extends StatelessWidget {
  const _Condition(this.index, this.condition, this.i18n);

  final RaAnchorIndex index;
  final RaAnchorCondition condition;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    if (condition.building case final building?) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: RaAnchorItemChip(
          index: index,
          itemId: building.itemId,
          note: '×${building.count}',
        ),
      );
    }
    if (condition.stageCode case final code?) {
      final stage = index.stageByCode(code);
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: RdChip(
          label: i18n.t('ra_anchor.condition.stage', {'code': code}),
          onPressed: stage == null
              ? null
              : () => context.push(raAnchorStagePath(stage.id)),
        ),
      );
    }
    final score = condition.score;
    return Text(
      score == null
          ? condition.text
          : '${i18n.t('ra_anchor.constructScore')} '
              '${formatPlanNumber(score)}',
      style: RdText.caption,
    );
  }
}

class _RuleCard extends StatelessWidget {
  const _RuleCard(this.rule);

  final RaAnchorScoreRule rule;

  @override
  Widget build(BuildContext context) => RdCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(child: RaAnchorText(rule.text)),
            const SizedBox(width: 10),
            Text(
              '+${rule.score}',
              style: RdText.body.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      );
}
