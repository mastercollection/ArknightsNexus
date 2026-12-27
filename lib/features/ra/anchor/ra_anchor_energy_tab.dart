import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/operator.dart' show OperatorRange, OperatorRangeGrid;
import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../operators/operator_detail_view_model.dart' show buildRangeMatrix;
import '../../operators/operator_detail_widgets.dart' show RangeGrid;
import '../../shared/number_format.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// The production line of the base: what makes energy, what raises it, and
/// what it is turned into.
class RaAnchorEnergyTab extends ConsumerWidget {
  const RaAnchorEnergyTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final chains =
        index.search(index.energyChains, ref.watch(raAnchorQueryProvider));
    return RaAnchorList(
      name: 'energy',
      i18n: i18n,
      groups: [
        for (final role in RaAnchorEnergyRole.values)
          if ([
            for (final chain in chains)
              if (chain.first.role == role) chain,
          ]
              case final group)
            RaAnchorGroup(
              title: i18n.t('ra_anchor.energy.${role.name}'),
              note: i18n.t('ra_anchor.energy.${role.name}Note'),
              count: group.length,
              minTileWidth: 380,
              builder: (place) => _EnergyCard(index, group[place], i18n),
            ),
      ],
    );
  }
}

/// A building with the numbers of all its levels.
class _EnergyCard extends StatelessWidget {
  const _EnergyCard(this.index, this.chain, this.i18n);

  final RaAnchorIndex index;
  final List<RaAnchorEnergy> chain;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final first = chain.first;
    final item = index.item(first.itemId);
    return RaAnchorTapCard(
      key: ValueKey('ra-anchor-energy-${first.itemId}'),
      onTap:
          item == null ? null : () => openRaAnchorItem(context, first.itemId),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              RaAnchorItemIcon(item: item),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  index.nameOf(first.itemId),
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (first.role != RaAnchorEnergyRole.supply) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (place, level) in chain.indexed)
                  RdPill(
                    label: 'Lv.${place + 1}  '
                        '${raAnchorEnergyText(index, level)}',
                  ),
              ],
            ),
          ],
          RaAnchorEnergyLinks(index: index, energy: first, i18n: i18n),
        ],
      ),
    );
  }
}

/// The number of one level: what a refiner gives, an amplifier's factor, or
/// what a station makes of energy.
String raAnchorEnergyText(RaAnchorIndex index, RaAnchorEnergy energy) =>
    switch (energy.role) {
      RaAnchorEnergyRole.refiner => '+${energy.energy}',
      RaAnchorEnergyRole.amplifier => '×${formatPlanNumber(energy.factor)}',
      RaAnchorEnergyRole.station => [
          for (final output in energy.outputs)
            '${index.nameOf(output.itemId)} ×'
                '${formatPlanNumber(output.factor)}',
        ].join(', '),
      RaAnchorEnergyRole.supply => '',
    };

/// What a refiner needs around it and how far it reaches; nothing for a
/// building without either.
class RaAnchorEnergyLinks extends StatelessWidget {
  const RaAnchorEnergyLinks({
    required this.index,
    required this.energy,
    required this.i18n,
    super.key,
  });

  final RaAnchorIndex index;
  final RaAnchorEnergy energy;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final needs = energy.role == RaAnchorEnergyRole.refiner
        ? {
            for (final material in energy.materials)
              ...index.suppliersOf(material),
          }
        : const <String>{};
    final range = energy.range.isEmpty
        ? null
        : buildRangeMatrix(
            OperatorRange(
              id: energy.rangeId,
              grids: [
                for (final (row, column) in energy.range)
                  OperatorRangeGrid(row: row, col: column),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (needs.isNotEmpty) ...[
          RaAnchorCaption(i18n.t('ra_anchor.energy.needs')),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in needs)
                RaAnchorItemChip(index: index, itemId: id),
            ],
          ),
        ],
        if (range != null) ...[
          RaAnchorCaption(i18n.t('ra_anchor.energy.range')),
          RangeGrid(range, cell: 18, shrinkWrap: true),
        ],
      ],
    );
  }
}
