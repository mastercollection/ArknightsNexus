import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'bond_sheet.dart';
import 'guide_filter.dart';
import 'guide_labels.dart';
import 'guide_lookup.dart';
import 'guide_page.dart';
import 'guide_widgets.dart';

/// The bonds of a season, those the game calls core ones first.
class AutochessBondsPage extends ConsumerWidget {
  const AutochessBondsPage({required this.seasonId, this.bondId, super.key});

  final String seasonId;

  /// The bond the address names.
  final String? bondId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return GuideSeason(
      seasonId: seasonId,
      linkedId: bondId,
      open: (context, season, id) => switch (season.bondById(id)) {
        final bond? => () =>
            showAutochessBondSheet(context, season: season, bond: bond),
        null => null,
      },
      builder: (season, {required isLinkUnknown}) => GuideList<AutochessBond>(
        listId: '$seasonId/bonds',
        entries: season.bonds,
        facets: [
          GuideFacet(
            id: 'kind',
            label: i18n.t('autochess.facet.kind'),
            options: [
              for (final kind in AutochessBondKind.values)
                if (season.bonds.any((bond) => bond.kind == kind))
                  (kind.name, i18n.t('autochess.bond.kind.${kind.name}')),
            ],
            valuesOf: (bond) => [bond.kind.name],
          ),
        ],
        textOf: (bond) => '${bond.name}\n${bond.textAt(0)}',
        searchHint: i18n.t('autochess.bond.search'),
        maxTileWidth: 480,
        tileHeight: _BondTile.heightOf,
        tileBuilder: (context, bond) => _BondTile(
          bond: bond,
          i18n: i18n,
          onTap: () =>
              showAutochessBondSheet(context, season: season, bond: bond),
        ),
        isLinkUnknown: isLinkUnknown,
      ),
    );
  }
}

class _BondTile extends StatelessWidget {
  const _BondTile({
    required this.bond,
    required this.i18n,
    required this.onTap,
  });

  final AutochessBond bond;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static double heightOf(BuildContext context) =>
      GuideTile.padding.vertical +
      2 +
      guideLines(context, GuideTileText.title) +
      4 +
      guideLines(context, GuideTileText.line) * 2 +
      6 +
      guideLines(context, GuideTileText.body, 3);

  @override
  Widget build(BuildContext context) {
    final steps = autochessBondSteps(i18n, bond);
    return GuideTile(
      key: ValueKey('autochess-bond-${bond.id}'),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: GuideTileText(bond.name, style: GuideTileText.title),
              ),
              if (bond.kind == AutochessBondKind.core)
                Text(
                  i18n.t('autochess.bond.kind.core'),
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: RdColors.gold,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GuideTileText(
            autochessBondCondition(i18n, bond),
            style: GuideTileText.line,
          ),
          GuideTileText(
            [
              if (steps.isNotEmpty)
                i18n.t('autochess.bond.stepsLine', {'steps': steps}),
              if (bond.pieceIds.isNotEmpty)
                i18n.t(
                  'autochess.bond.pieceCount',
                  {'count': bond.pieceIds.length},
                ),
            ].join(' · '),
            style: GuideTileText.line,
          ),
          const SizedBox(height: 6),
          GuideTileText(
            autochessPlainText(bond.textAt(0)),
            style: GuideTileText.body,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
