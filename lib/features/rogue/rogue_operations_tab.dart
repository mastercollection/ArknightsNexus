import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import 'rogue_filter.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// A heading of the operations tab with its operations.
typedef RogueOperationSection = ({
  String id,
  String title,
  String shortTitle,
  List<RogueOperation> operations,
});

/// The operations by floor, then the bosses, the ones encounters start and
/// the rest. Sections without an operation are left out.
List<RogueOperationSection> rogueOperationSections(
  RogueGuide guide,
  NexusI18n i18n,
) {
  final byFloor = <int, List<RogueOperation>>{};
  for (final operation in guide.operations) {
    if (operation.floor case final floor?) {
      (byFloor[floor] ??= []).add(operation);
    }
  }
  final names = {
    for (final floor in guide.floors)
      if (floor.number case final number?) number: floor.name,
  };
  return [
    for (final floor in byFloor.keys.toList()..sort())
      (
        id: 'floor$floor',
        title: [
          if (rogueFloorLabel(i18n, floor) case final label?) label,
          if (names[floor] case final name?) name,
        ].join(' · '),
        shortTitle: rogueFloorLabel(i18n, floor) ?? names[floor] ?? '$floor',
        operations: byFloor[floor]!,
      ),
    for (final (group, title) in [
      (
        RogueOperationGroup.boss,
        rogueNodeName(guide, 'BATTLE_BOSS') ?? i18n.t('rogue.op.group.boss'),
      ),
      (
        RogueOperationGroup.encounter,
        i18n.t('rogue.op.group.encounter'),
      ),
      (RogueOperationGroup.other, i18n.t('rogue.op.group.other')),
    ])
      if ([
        for (final operation in guide.operations)
          if (operation.group == group) operation,
      ]
          case final operations when operations.isNotEmpty)
        (
          id: group.name,
          title: title,
          shortTitle: title,
          operations: operations,
        ),
  ];
}

class RogueOperationsTab extends StatefulWidget {
  const RogueOperationsTab({
    required this.topicId,
    required this.guide,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  State<RogueOperationsTab> createState() => _RogueOperationsTabState();
}

class _RogueOperationsTabState extends State<RogueOperationsTab> {
  /// The section shown alone; null shows all.
  String? _section;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final sections = rogueOperationSections(widget.guide, i18n);
    final selected =
        sections.any((section) => section.id == _section) ? _section : null;
    return CustomScrollView(
      key: const PageStorageKey('rogue-operations'),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: RdFacetChips<String>(
              compact: true,
              facet: RdFacet(
                label: '',
                single: true,
                selected: {if (selected != null) selected},
                onChanged: (picked) =>
                    setState(() => _section = picked.firstOrNull),
                options: [
                  for (final section in sections)
                    RdFacetOption(
                      value: section.id,
                      label: section.shortTitle,
                      count: section.operations.length,
                    ),
                ],
              ),
            ),
          ),
        ),
        for (final section in sections)
          if (selected == null || section.id == selected) ...[
            SliverToBoxAdapter(
              child: RogueSectionHeader(
                title: section.title,
                count: section.operations.length,
              ),
            ),
            SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 520,
                mainAxisExtent: _OperationCard.heightOf(context),
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: section.operations.length,
              itemBuilder: (context, index) => _OperationCard(
                key: ValueKey('rogue-op-${section.operations[index].id}'),
                topicId: widget.topicId,
                guide: widget.guide,
                operation: section.operations[index],
                i18n: i18n,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 22)),
          ],
        SliverToBoxAdapter(child: SizedBox(height: rogueListEnd(context))),
      ],
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({
    required this.topicId,
    required this.guide,
    required this.operation,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;
  final RogueOperation operation;
  final NexusI18n i18n;

  static const _textLines = 2;

  /// More than the map needs beside it.
  static double heightOf(BuildContext context) =>
      RogueTapCard.defaultPadding.vertical +
      rogueCardLines(context, RogueCardText.title) +
      6 +
      _Badges.heightOf(context) +
      6 +
      rogueCardLines(context, RogueCardText.body, _textLines);

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final rule = rogueBriefingRule(operation.text);
    // Map previews are 512 x 286.
    final width = compact ? 104.0 : 138.0;
    return RogueTapCard(
      onTap: () => context.push(rogueOperationPath(topicId, operation.id)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RogueMapThumbnail(stageId: operation.layouts.first.id, width: width),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RogueCardText(operation.name, style: RogueCardText.title),
                const SizedBox(height: 6),
                _Badges(guide: guide, operation: operation, i18n: i18n),
                const SizedBox(height: 6),
                RogueCardText(
                  rule.isEmpty ? roguePlainText(operation.text) : rule,
                  style: RogueCardText.body,
                  maxLines: _textLines,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One line of badges; what does not fit is cut off, since the cards of the
/// grid have one height.
class _Badges extends StatelessWidget {
  const _Badges({
    required this.guide,
    required this.operation,
    required this.i18n,
  });

  final RogueGuide guide;
  final RogueOperation operation;
  final NexusI18n i18n;

  static double heightOf(BuildContext context) => 22 * rogueTextScale(context);

  @override
  Widget build(BuildContext context) {
    final height = heightOf(context);
    final endings = [
      for (final ending in guide.endings)
        if (operation.endings.contains(ending.id)) ending.name,
    ];
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Wrap(
          spacing: 6,
          runSpacing: height,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (operation.unreleasedSource case final source?)
              RogueUnreleasedBadge(source: source, i18n: i18n, small: true),
            if (operation.code.isNotEmpty)
              Text(
                operation.code,
                style: RdText.mono(fontSize: 12, color: RdColors.text3),
              ),
            if (operation.hasEmergency)
              RdPill(
                label: rogueEmergencyLabel(i18n, guide),
                color: RdColors.dangerFill,
                textColor: RdColors.dangerText,
                fontSize: 11,
              ),
            if (endings.isNotEmpty)
              RdPill(
                label: i18n.t('rogue.op.ending', {'name': endings.first}),
                color: RdColors.warningFill,
                textColor: RdColors.warningText,
                fontSize: 11,
              ),
            if (operation.layouts.length > 1)
              RdPill(
                label: i18n.t(
                  'rogue.op.layouts',
                  {'count': operation.layouts.length},
                ),
                fontSize: 11,
              ),
          ],
        ),
      ),
    );
  }
}

/// The map picture of an operation, at the pictures' own 512 x 286.
class RogueMapThumbnail extends StatelessWidget {
  const RogueMapThumbnail({
    required this.stageId,
    required this.width,
    super.key,
  });

  final String stageId;
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = (width * 286 / 512).roundToDouble();
    return ClipRRect(
      borderRadius: BorderRadius.circular(RdRadii.chip),
      child: ColoredBox(
        color: RdColors.surface3,
        child: CachedImage(
          kind: CachedImageKind.mapPreview,
          id: stageId,
          width: width,
          height: height,
          shape: BoxShape.rectangle,
          placeholder: const Center(
            child: Icon(Icons.map_outlined, color: RdColors.text3),
          ),
        ),
      ),
    );
  }
}
