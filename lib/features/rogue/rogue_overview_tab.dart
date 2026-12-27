import 'package:flutter/material.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_filter.dart';
import 'rogue_widgets.dart';

/// The floors in order and what the nodes on them are.
class RogueOverviewTab extends StatelessWidget {
  const RogueOverviewTab({required this.guide, required this.i18n, super.key});

  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RogueTabScroll(
      name: 'overview',
      children: [
        RogueSectionHeader(
          title: i18n.t('rogue.overview.floors'),
          count: guide.floors.length,
        ),
        RdAutoGrid(
          minTileWidth: 420,
          children: [
            for (final floor in guide.floors)
              _FloorCard(floor: floor, guide: guide, i18n: i18n),
          ],
        ),
        const SizedBox(height: 26),
        RogueSectionHeader(
          title: i18n.t('rogue.overview.nodes'),
          count: guide.nodeTypes.length,
        ),
        RdAutoGrid(
          minTileWidth: 320,
          equalHeight: true,
          children: [
            for (final type in guide.nodeTypes)
              RdCard.tile(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(type.name, style: RdText.sectionTitle),
                    if (type.text.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      RogueText(type.text),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _FloorCard extends StatelessWidget {
  const _FloorCard({
    required this.floor,
    required this.guide,
    required this.i18n,
  });

  final RogueFloor floor;
  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final (shared, variants) = splitSharedFirstLine(floor.texts);
    return RdCard.tile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (rogueFloorLabel(i18n, floor.number) case final label?)
                RdPill(
                  label: label,
                  color: RdColors.accentSoft,
                  textColor: RdColors.accentText,
                ),
              Text(floor.name, style: RdText.sectionTitle),
              if (floor.unreleasedSource case final source?)
                RogueUnreleasedBadge(source: source, i18n: i18n),
              if (floor.isHidden)
                RdPill(
                  label: i18n.t('rogue.floor.hidden'),
                  color: RdColors.warningFill,
                  textColor: RdColors.warningText,
                ),
            ],
          ),
          if (shared.isNotEmpty) ...[
            const SizedBox(height: 8),
            RogueText(shared),
          ],
          for (final variant in variants) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: RdInset(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: RogueText(variant),
              ),
            ),
          ],
          if (floor.nodeTypes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(i18n.t('rogue.floor.random'), style: RdText.small),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final id in floor.nodeTypes)
                  if (rogueNodeName(guide, id) case final name?)
                    RdPill(label: name),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
