import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/region_code.dart';
import '../../domain/level_ref.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../stages/stage_detail_body.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_relic_sheet.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// `/tools/rogue/:topicId/op/:stageId`: an operation in the shared stage
/// view, below a bar that switches to the emergency operation and between
/// the level files the game may load. The id of an emergency stage opens the
/// page with the switch on.
class RogueOperationScreen extends ConsumerWidget {
  const RogueOperationScreen({
    required this.topicId,
    required this.stageId,
    super.key,
  });

  static const routeName = 'rogue-operation';

  final String topicId;
  final String stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // What a link leads to opens whatever the lists show; an operation they
    // show is linked to nothing they do not.
    final listed = ref.watch(visibleRogueGuideProvider(topicId));
    final guide = listed.valueOrNull?.operation(stageId) == null
        ? ref.watch(rogueGuideProvider(topicId))
        : listed;
    final fallback = roguePath(topicId, tab: RogueTab.operations);
    final operation = guide.valueOrNull?.operation(stageId);
    if (operation != null) {
      return Scaffold(
        backgroundColor: RdColors.bg,
        body: _OperationView(
          key: ValueKey(stageId),
          topicId: topicId,
          stageId: stageId,
          guide: guide.requireValue,
          operation: operation,
          i18n: i18n,
          onBack: () => toolBack(context, fallback: fallback),
        ),
      );
    }
    return RdToolPage(
      title: i18n.t('rogue.tab.operations'),
      backTooltip: i18n.t('kit.back'),
      backFallback: fallback,
      child: guide.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          onRetry: () => ref.invalidate(rogueGuideOfProvider),
        ),
        data: (_) => RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('rogue.op.missing'),
        ),
      ),
    );
  }
}

class _OperationView extends StatefulWidget {
  const _OperationView({
    required this.topicId,
    required this.stageId,
    required this.guide,
    required this.operation,
    required this.i18n,
    required this.onBack,
    super.key,
  });

  final String topicId;
  final String stageId;
  final RogueGuide guide;
  final RogueOperation operation;
  final NexusI18n i18n;
  final VoidCallback onBack;

  @override
  State<_OperationView> createState() => _OperationViewState();
}

class _OperationViewState extends State<_OperationView> {
  late var _layout = widget.operation.layoutOf(widget.stageId)!;
  late var _emergency = _layout.emergencyId == widget.stageId;

  Future<void> _openInfo() async {
    final open = await showRdSheet<_InfoTarget>(
      context: context,
      builder: (_) => _InfoSheet(
        guide: widget.guide,
        operation: widget.operation,
        i18n: widget.i18n,
      ),
    );
    if (!mounted) {
      return;
    }
    switch (open) {
      case _OperationTarget(:final id):
        await context.push(rogueOperationPath(widget.topicId, id));
      case _RelicTarget(:final relic):
        await showRogueRelicSheet(
          context,
          topicId: widget.topicId,
          guide: widget.guide,
          relic: relic,
        );
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final operation = widget.operation;
    final layout = _layout;
    // A layout without an emergency operation shows the normal one.
    final emergency = _emergency && layout.emergencyId != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bar(context, emergency: emergency),
        Expanded(
          // The bar already keeps clear of the status bar.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: StageDetailBody(
              source: LevelSource(
                LevelRef(
                  levelId: layout.levelId,
                  code: operation.code,
                  title: operation.name,
                  difficulty: emergency ? 'FOUR_STAR' : 'NORMAL',
                  // Only that region has the file.
                  source: RegionCode.values
                      .where((region) => region.name == layout.unreleasedSource)
                      .firstOrNull,
                ),
              ),
              onBack: widget.onBack,
            ),
          ),
        ),
      ],
    );
  }

  Widget _bar(BuildContext context, {required bool emergency}) {
    final i18n = widget.i18n;
    final operation = widget.operation;
    final compact = context.rdLayout == RdLayout.compact;
    final info = RdButton(
      key: const ValueKey('rogue-op-info'),
      label: i18n.t('rogue.op.info'),
      icon: Icons.article_outlined,
      height: 44,
      onPressed: _openInfo,
    );
    final difficulty = operation.hasEmergency
        ? RdSegmented<bool>(
            semanticLabel: i18n.t('stages.difficulty'),
            segments: [
              RdSegment(
                false,
                i18n.t('rogue.op.normal'),
                key: const ValueKey('rogue-op-normal'),
              ),
              RdSegment(
                true,
                rogueEmergencyLabel(i18n, widget.guide),
                key: const ValueKey('rogue-op-emergency'),
              ),
            ],
            selected: emergency,
            onChanged: _layout.emergencyId == null
                ? null
                : (value) => setState(() => _emergency = value),
          )
        : null;
    final unreleased = switch (_layout.unreleasedSource) {
      final source? => RogueUnreleasedBadge(source: source, i18n: i18n),
      null => null,
    };
    final layouts = operation.layouts.length < 2
        ? null
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (index, layout) in operation.layouts.indexed) ...[
                  if (index > 0) const SizedBox(width: 6),
                  RdChip(
                    key: ValueKey('rogue-layout-$index'),
                    label: [
                      i18n.t('rogue.op.layout', {'number': index + 1}),
                      if (layout.unreleasedSource case final source?)
                        source.toUpperCase(),
                    ].join(' · '),
                    selected: identical(layout, _layout),
                    onPressed: identical(layout, _layout)
                        ? null
                        : () => setState(() => _layout = layout),
                  ),
                ],
              ],
            ),
          );
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 10, 16, 8)
          : const EdgeInsets.fromLTRB(24, 12, 32, 10),
      color: RdColors.surface1,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (difficulty == null)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: unreleased,
                    ),
                  )
                else if (compact)
                  Expanded(child: difficulty)
                else ...[
                  SizedBox(width: 280, child: difficulty),
                  const SizedBox(width: 16),
                  if (layouts == null) const Spacer(),
                ],
                if (!compact && layouts != null) Expanded(child: layouts),
                const SizedBox(width: 10),
                info,
              ],
            ),
            if (compact && layouts != null) ...[
              const SizedBox(height: 8),
              layouts,
            ],
            if (difficulty != null && unreleased != null) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: unreleased),
            ],
            if (emergency && operation.emergencyText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                roguePlainText(operation.emergencyText),
                maxLines: compact ? 2 : 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: RdColors.dangerText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What a link of the info sheet opens once the sheet is closed.
sealed class _InfoTarget {
  const _InfoTarget();
}

final class _OperationTarget extends _InfoTarget {
  const _OperationTarget(this.id);

  final String id;
}

final class _RelicTarget extends _InfoTarget {
  const _RelicTarget(this.relic);

  final RogueRelic relic;
}

/// What the stage view does not know: the briefing, what the emergency
/// operation adds, the endings and the operations it changes places with.
class _InfoSheet extends StatelessWidget {
  const _InfoSheet({
    required this.guide,
    required this.operation,
    required this.i18n,
  });

  final RogueGuide guide;
  final RogueOperation operation;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final endings = [
      for (final ending in guide.endings)
        if (operation.endings.contains(ending.id)) ending.name,
    ];
    final source = operation.unreleasedSource;
    return RdSheetFrame(
      title: operation.name,
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (source != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: RogueUnreleasedBadge(source: source, i18n: i18n),
            ),
            const SizedBox(height: 10),
          ],
          RogueText(
            operation.text,
            style: const TextStyle(
              fontSize: 14,
              height: 1.65,
              color: RdColors.text,
            ),
          ),
          if (operation.emergencyText.isNotEmpty) ...[
            const SizedBox(height: 18),
            RdHeading(rogueEmergencyLabel(i18n, guide), fontSize: 14),
            const SizedBox(height: 6),
            RogueText(operation.emergencyText),
          ],
          if (endings.isNotEmpty) ...[
            const SizedBox(height: 18),
            RdHeading(i18n.t('rogue.op.endings'), fontSize: 14),
            const SizedBox(height: 6),
            RogueText(endings.join('\n')),
          ],
          for (final isReplacement in [true, false])
            ..._swaps(context, isReplacement: isReplacement),
          if (operation.layouts.length > 1) ...[
            const SizedBox(height: 18),
            RogueNoteLine(
              icon: Icons.info_outline,
              text: i18n.t('rogue.op.layoutNote'),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _swaps(BuildContext context, {required bool isReplacement}) {
    // One row per operation, with every collectible that causes the change.
    final relics = <String, List<RogueRelic>>{};
    for (final swap in operation.swaps) {
      if (swap.isReplacement == isReplacement) {
        final causes = relics[swap.operationId] ??= [];
        if (swap.relicId case final relicId?) {
          if (guide.relic(relicId) case final relic?) {
            causes.add(relic);
          }
        }
      }
    }
    if (relics.isEmpty) {
      return const [];
    }
    return [
      const SizedBox(height: 18),
      RdHeading(
        i18n.t(isReplacement ? 'rogue.op.replacedBy' : 'rogue.op.replaces'),
        fontSize: 14,
      ),
      const SizedBox(height: 8),
      for (final MapEntry(key: id, value: causes) in relics.entries) ...[
        RogueLink(
          key: ValueKey('rogue-swap-$id'),
          leading: const Icon(
            Icons.swap_horiz,
            size: 18,
            color: RdColors.text2,
          ),
          label: guide.operation(id)?.name ?? id,
          badge: RogueUnreleasedBadge.inLine(
            i18n,
            guide.operation(id)?.unreleasedSource,
          ),
          note: [
            rogueBriefingRule(guide.operation(id)?.text ?? ''),
            if (causes.isEmpty) i18n.t('rogue.swap.hidden'),
          ].where((line) => line.isNotEmpty).join('\n'),
          onTap: () => Navigator.of(context).pop(_OperationTarget(id)),
        ),
        const SizedBox(height: 6),
        for (final relic in causes)
          Padding(
            padding: const EdgeInsets.only(left: 20, bottom: 6),
            child: RogueLink(
              key: ValueKey('rogue-swap-relic-${relic.id}'),
              leading: RogueRelicIcon(relic: relic, size: 32),
              label: relic.name,
              badge: RogueUnreleasedBadge.inLine(
                i18n,
                relic.unreleasedSource,
              ),
              note: i18n.t('rogue.swap.cause'),
              onTap: () => Navigator.of(context).pop(_RelicTarget(relic)),
            ),
          ),
      ],
    ];
  }
}
