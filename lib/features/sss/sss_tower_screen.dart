import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/tower.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../enemies/enemies_tool.dart';
import '../events/events_widgets.dart';
import '../shared/region_async.dart';
import '../stages/stages_screen.dart';
import '../tools/tool_registry.dart';
import 'sss_providers.dart';
import 'sss_tool.dart';
import 'sss_view.dart';
import 'sss_widgets.dart';

/// `/tools/sss/:towerId`: one area. A link opens an unreleased area
/// whatever the preference on unreleased content says; the lists keep to it.
class SssTowerScreen extends ConsumerWidget {
  const SssTowerScreen({required this.towerId, super.key});

  static const routeName = 'sss-tower';

  final String towerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(sssDataProvider).orLoading;
    final data = async.valueOrNull;
    final tower = data?.tower(towerId);
    final retired =
        ref.watch(sssViewProvider)?.retired.contains(towerId) ?? false;

    final Widget body;
    if (data == null) {
      body = async.hasError
          ? ToolFailureView(
              i18n: i18n,
              error: async.error!,
              onRetry: () =>
                  ref.invalidate(sssPackProvider(ref.read(regionProvider))),
            )
          : RdToolLoading(i18n: i18n);
    } else if (tower != null) {
      body = _TowerBody(data: data, tower: tower);
    } else if (retired) {
      body = _RetiredBody(data: data, towerId: towerId);
    } else {
      body = RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('sss.missing.title'),
        message: i18n.t('common.missing.message'),
        action: RdButton(
          label: i18n.t('sss.missing.action'),
          variant: RdButtonVariant.tonal,
          onPressed: () => context.go(sssTool.path),
        ),
      );
    }

    return RdToolPage(
      title: tower?.name ??
          (retired ? sssRetiredName(i18n, towerId) : i18n.t(sssTool.titleKey)),
      backTooltip: i18n.t('kit.back'),
      backFallback: sssTool.path,
      child: body,
    );
  }
}

const _gap = SizedBox(height: 14);

List<Widget> _spaced(List<Widget> sections) => [
      for (final (index, section) in sections.indexed) ...[
        if (index > 0) _gap,
        section,
      ],
    ];

class _TowerBody extends ConsumerWidget {
  const _TowerBody({required this.data, required this.tower});

  final TowerData data;
  final Tower tower;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final card = data.card(tower.cardId);
    final curses = [
      for (final id in tower.curseCardIds)
        if (data.curseCard(id) case final curse?) curse,
    ];
    final overview = _Overview(data: data, tower: tower);
    final floors = _Floors(tower: tower);
    final rewards = [
      if (tower.ladder.isNotEmpty) _Ladder(data: data, tower: tower),
      if (tower.ladder.isNotEmpty && data.rules.caps.isNotEmpty)
        SssCaps(data: data),
    ];
    final effects = [
      if (tower.dangerText.isNotEmpty || tower.emergencyText.isNotEmpty)
        EventSection(
          title: i18n.t(
            tower.emergencyText.isEmpty
                ? 'sss.effects.danger'
                : 'sss.effects.title',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (tower.dangerText.isNotEmpty) SssText(tower.dangerText),
              if (tower.dangerText.isNotEmpty && tower.emergencyText.isNotEmpty)
                const SizedBox(height: 12),
              if (tower.emergencyText.isNotEmpty) SssText(tower.emergencyText),
            ],
          ),
        ),
    ];
    final cards = [
      if (card != null)
        EventSection(
          title: i18n.t('sss.area.card'),
          note: data.rules.moduleText,
          child: SssCardView(card: card),
        ),
      if (curses.isNotEmpty)
        EventSection(
          title: i18n.t('sss.area.curse'),
          note: i18n.t('sss.area.curse.note'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, curse) in curses.indexed) ...[
                if (index > 0) const SizedBox(height: 8),
                SssModuleBox(module: curse),
              ],
            ],
          ),
        ),
    ];
    final medals = [
      if (tower.medals.isNotEmpty) _Medals(medals: tower.medals),
    ];

    final side = [...effects, ...cards, ...medals];
    if (context.rdLayout != RdLayout.expanded || side.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced(
          [overview, ...effects, floors, ...rewards, ...cards, ...medals],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        overview,
        _gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced([floors, ...rewards]),
              ),
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced(side),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The boss, who asked for the service, the seasons and the briefing.
class _Overview extends ConsumerWidget {
  const _Overview({required this.data, required this.tower});

  final TowerData data;
  final Tower tower;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final source = tower.unreleasedSource;
    final running = ref.watch(sssViewProvider)?.running;
    final numbers = [
      for (final season in data.seasonsOf(tower.id))
        if (season.unreleasedSource == source) season.number,
    ]..sort();

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The page header cuts a long name on phones.
          if (context.rdLayout == RdLayout.compact) ...[
            RdHeading(tower.name, fontSize: 17),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source != null)
                SssUnreleasedBadge(source: source, i18n: i18n),
              if (running != null && running.towerIds.contains(tower.id))
                RdPill(
                  label: i18n.t('sss.area.current'),
                  color: RdColors.successFill,
                  textColor: RdColors.success,
                ),
              if (tower.isTraining) RdPill(label: i18n.t('sss.areas.training')),
              if (numbers.isNotEmpty)
                RdPill(
                  label: i18n.t(
                    'sss.season.numbers',
                    {'numbers': numbers.join(', ')},
                  ),
                ),
            ],
          ),
          if (tower.bossId != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _Boss(tower: tower),
            ),
          ],
          if (tower.client.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              i18n.t('sss.area.client', {'name': tower.client}),
              style: RdText.muted,
            ),
          ],
          if (tower.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            SssText(
              tower.description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: RdColors.text2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Boss extends ConsumerWidget {
  const _Boss({required this.tower});

  final Tower tower;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final id = tower.bossId!;
    final name = tower.bossName ?? id;
    final linked = ref.watch(sssLookupProvider).enemyCodes.containsKey(id) &&
        ref
            .watch(nexusToolsProvider)
            .any((tool) => tool.id == enemiesTool.id && tool.available);
    return EventLinkBox(
      target: linked ? enemyPath(id) : null,
      semanticLabel: i18n.t('events.open', {'name': name}),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SssTowerIcon(tower: tower, size: 56),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(i18n.t('sss.floor.boss'), style: RdText.small),
                  const SizedBox(height: 2),
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: linked ? RdColors.link : RdColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The floors in one of their two versions, each opening its stage.
class _Floors extends ConsumerStatefulWidget {
  const _Floors({required this.tower});

  final Tower tower;

  @override
  ConsumerState<_Floors> createState() => _FloorsState();
}

class _FloorsState extends ConsumerState<_Floors> {
  var _emergency = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final lookup = ref.watch(sssLookupProvider);
    final tower = widget.tower;
    final emergency = _emergency && tower.hasEmergency;
    final sum = sumOfDrops(tower, emergency: emergency);
    return EventSection(
      title: i18n.t('sss.floors.title'),
      note: sum.isEmpty ? null : i18n.t('sss.floors.note'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tower.hasEmergency) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: RdSegmented<bool>(
                  selected: emergency,
                  onChanged: (value) => setState(() => _emergency = value),
                  segments: [
                    RdSegment(
                      false,
                      i18n.t('sss.mode.normal'),
                      key: const ValueKey('sss-mode-normal'),
                    ),
                    RdSegment(
                      true,
                      i18n.t('sss.mode.emergency'),
                      key: const ValueKey('sss-mode-emergency'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          for (final (index, floor) in tower.floors.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            _FloorTile(
              key: ValueKey('sss-floor-${floor.number}'),
              floor: floor,
              emergency: emergency,
              lookup: lookup,
            ),
          ],
          if (sum.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  i18n.t('sss.floors.sum', {'count': tower.floors.length}),
                  style: RdText.muted,
                ),
                for (final drop in sum)
                  SssItemCount(
                    itemId: drop.itemId,
                    min: drop.min,
                    max: drop.max,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _FloorTile extends ConsumerWidget {
  const _FloorTile({
    required this.floor,
    required this.emergency,
    required this.lookup,
    super.key,
  });

  final TowerFloor floor;
  final bool emergency;
  final SssLookup lookup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final stage = (emergency ? floor.emergency : null) ?? floor.normal;
    final linked = lookup.stageIds.contains(stage.stageId);
    final description = floor.descriptionOf(emergency: emergency);
    final danger = stage.danger;
    final compact = context.rdLayout == RdLayout.compact;
    final drops = Wrap(
      spacing: 12,
      runSpacing: 6,
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      children: [
        for (final drop in stage.drops)
          SssItemCount(itemId: drop.itemId, min: drop.min, max: drop.max),
      ],
    );
    return EventLinkBox(
      target: linked ? StagesScreen.detailPath(stage.stageId) : null,
      semanticLabel: i18n.t('events.open', {'name': floor.code}),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: compact ? 44 : 56,
              child: Text(
                floor.code,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  fontWeight: FontWeight.w700,
                  color: linked ? RdColors.link : RdColors.text2,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        floor.name,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                      if (floor.kind == TowerFloorKind.high)
                        RdPill(
                          label: i18n.t('sss.floor.high'),
                          color: RdColors.warningFill,
                          textColor: RdColors.warningText,
                          fontSize: 11,
                        ),
                      if (floor.kind == TowerFloorKind.boss)
                        RdPill(
                          label: i18n.t('sss.floor.boss'),
                          color: RdColors.dangerFill,
                          textColor: RdColors.dangerText,
                          fontSize: 11,
                        ),
                    ],
                  ),
                  if (danger != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      i18n.t('sss.floor.danger', {'level': danger}),
                      style: const TextStyle(
                        fontSize: 12,
                        color: RdColors.text2,
                      ),
                    ),
                  ],
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SssText(
                      description,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: RdColors.text3,
                      ),
                    ),
                  ],
                  if (compact && stage.drops.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    drops,
                  ],
                ],
              ),
            ),
            if (!compact && stage.drops.isNotEmpty) ...[
              const SizedBox(width: 14),
              SizedBox(width: 150, child: drops),
            ],
          ],
        ),
      ),
    );
  }
}

/// The rewards for reaching each floor for the first time.
class _Ladder extends ConsumerWidget {
  const _Ladder({required this.data, required this.tower});

  final TowerData data;
  final Tower tower;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;

    String label(int floor) {
      final text = data.rules.ladderText;
      return text.contains('{0}')
          ? text.replaceAll('{0}', '$floor')
          : 'LT-$floor';
    }

    return EventSection(
      title: i18n.t('sss.ladder.title'),
      note: i18n.t('sss.ladder.note'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, step) in tower.ladder.indexed) ...[
            if (index > 0)
              const Divider(height: 17, thickness: 1, color: RdColors.line),
            Flex(
              direction: compact ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
              children: [
                if (compact)
                  Text(label(step.floor), style: RdText.body)
                else
                  Expanded(child: Text(label(step.floor), style: RdText.body)),
                const SizedBox(width: 12, height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final reward in step.rewards)
                      SssItemCount(itemId: reward.itemId, min: reward.count),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The medals of an area. The hidden one gets our own plain reading of the
/// game's riddle next to the riddle itself.
class _Medals extends ConsumerWidget {
  const _Medals({required this.medals});

  final List<TowerMedal> medals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return EventSection(
      title: i18n.t('sss.medals.title'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, medal) in medals.indexed) ...[
            if (index > 0)
              const Divider(height: 25, thickness: 1, color: RdColors.line),
            Row(
              key: ValueKey('sss-medal-${medal.id}'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CachedImage(
                  kind: CachedImageKind.medalIcon,
                  id: medal.id,
                  size: 52,
                  shape: BoxShape.rectangle,
                  fit: BoxFit.contain,
                  placeholder: const Center(
                    child: Icon(
                      Icons.military_tech_outlined,
                      size: 28,
                      color: RdColors.text3,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(medal.name, style: RdText.sectionTitle),
                          if (medal.hidden)
                            RdPill(
                              label: i18n.t('sss.medal.hidden'),
                              fontSize: 11,
                            ),
                        ],
                      ),
                      if (medal.obtain.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        SssText(medal.obtain),
                      ],
                      if (medal.kind == TowerMedalKind.perfect) ...[
                        const SizedBox(height: 4),
                        Text(
                          i18n.t('sss.medal.perfect'),
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.5,
                            color: RdColors.warningText,
                          ),
                        ),
                      ],
                      if (medal.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        SssText(
                          medal.description,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: RdColors.text3,
                          ),
                        ),
                      ],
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

/// What is left of an area the game no longer lists: its stages and medals.
class _RetiredBody extends ConsumerWidget {
  const _RetiredBody({required this.data, required this.towerId});

  final TowerData data;
  final String towerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup = ref.watch(sssLookupProvider);
    final stages = lookup.zones[towerId] ?? const <StageSummary>[];
    final medals = data.retiredMedals[towerId] ?? const <TowerMedal>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _spaced([
        RdNotice(text: i18n.t('sss.areas.retired.note')),
        if (stages.isNotEmpty)
          EventSection(
            title: i18n.t('sss.retired.stages'),
            child: RdAutoGrid(
              minTileWidth: 260,
              gap: 8,
              equalHeight: true,
              children: [
                for (final stage in stages)
                  EventLinkBox(
                    key: ValueKey('sss-stage-${stage.stageId}'),
                    target: StagesScreen.detailPath(stage.stageId),
                    semanticLabel: i18n.t('events.open', {'name': stage.code}),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(
                              stage.code,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RdColors.link,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(stage.name, style: RdText.body),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (medals.isNotEmpty) _Medals(medals: medals),
      ]),
    );
  }
}
