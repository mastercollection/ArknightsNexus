import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'guide_filter.dart';
import 'guide_lookup.dart';
import 'guide_page.dart';
import 'guide_widgets.dart';
import 'own_choice_sheet.dart';
import 'piece_sheet.dart';

/// The operators of a season, by tier. The slots for an operator of the
/// player's choice are behind a line of their own.
class AutochessOperatorsPage extends ConsumerWidget {
  const AutochessOperatorsPage({
    required this.seasonId,
    this.pieceId,
    super.key,
  });

  final String seasonId;

  /// The piece the address names.
  final String? pieceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return GuideSeason(
      seasonId: seasonId,
      linkedId: pieceId,
      open: (context, season, id) => switch (season.pieceById(id)) {
        AutochessPiece(kind: AutochessPieceKind.diy) => () =>
            showOwnChoiceSheet(context, season: season),
        final piece? => () =>
            showAutochessPieceSheet(context, season: season, piece: piece),
        null => null,
      },
      builder: (season, {required isLinkUnknown}) {
        final pieces = season.operatorPieces;
        final bondNames = {for (final bond in season.bonds) bond.id: bond.name};
        final classes = {
          for (final piece in pieces)
            if (piece.profession case final profession?) profession,
        };
        return GuideList<AutochessPiece>(
          listId: '$seasonId/operators',
          entries: pieces,
          facets: [
            GuideFacet(
              id: 'tier',
              label: i18n.t('autochess.facet.tier'),
              options: guideTierOptions(i18n, pieces.map((e) => e.tier)),
              valuesOf: (piece) => ['${piece.tier}'],
            ),
            GuideFacet(
              id: 'bond',
              label: i18n.t('autochess.page.bonds'),
              options: [
                for (final bond in season.bonds)
                  if (bond.pieceIds.isNotEmpty) (bond.id, bond.name),
              ],
              valuesOf: (piece) => piece.bondIds,
            ),
            GuideFacet(
              id: 'class',
              label: i18n.t('autochess.facet.class'),
              options: [
                for (final profession in _classOrder)
                  if (classes.contains(profession))
                    (profession, i18n.profession(profession)),
              ],
              valuesOf: (piece) => [
                if (piece.profession case final profession?) profession,
              ],
            ),
            GuideFacet(
              id: 'kind',
              label: i18n.t('autochess.facet.kind'),
              options: [
                for (final kind in const [
                  AutochessPieceKind.preset,
                  AutochessPieceKind.normal,
                ])
                  if (pieces.any((piece) => piece.kind == kind))
                    (kind.name, i18n.t('autochess.piece.kind.${kind.name}')),
              ],
              valuesOf: (piece) => [piece.kind.name],
            ),
          ],
          textOf: (piece) => [
            piece.name,
            for (final id in piece.bondIds) bondNames[id] ?? '',
            for (final form in [piece.normal, piece.golden])
              for (final trait in form.traits) trait.text,
          ].join('\n'),
          searchHint: i18n.t('autochess.piece.search'),
          maxTileWidth: 380,
          tileHeight: _PieceTile.heightOf,
          tileBuilder: (context, piece) => _PieceTile(
            piece: piece,
            bondNames: bondNames,
            i18n: i18n,
            onTap: () =>
                showAutochessPieceSheet(context, season: season, piece: piece),
          ),
          isLinkUnknown: isLinkUnknown,
          header: season.ownChoicePieces.isEmpty
              ? null
              : GuideLink(
                  key: const ValueKey('autochess-own-choice'),
                  leading: const Icon(
                    Icons.person_add_alt_outlined,
                    size: 22,
                    color: RdColors.gold,
                  ),
                  label: i18n.t('autochess.piece.kind.diy'),
                  note: ownChoiceLimits(i18n, season),
                  onTap: () => showOwnChoiceSheet(context, season: season),
                ),
        );
      },
    );
  }
}

/// The game's order of the classes.
const _classOrder = [
  'Vanguard',
  'Guard',
  'Defender',
  'Sniper',
  'Caster',
  'Medic',
  'Supporter',
  'Specialist',
];

class _PieceTile extends StatelessWidget {
  const _PieceTile({
    required this.piece,
    required this.bondNames,
    required this.i18n,
    required this.onTap,
  });

  static const _portrait = 48.0;

  final AutochessPiece piece;
  final Map<String, String> bondNames;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static double heightOf(BuildContext context) =>
      GuideTile.padding.vertical +
      2 +
      guideLines(context, GuideTileText.title) +
      4 +
      guideLines(context, GuideTileText.body) +
      guideLines(context, GuideTileText.line, 2);

  @override
  Widget build(BuildContext context) => GuideTile(
        key: ValueKey('autochess-piece-${piece.id}'),
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GuidePortrait(piece: piece, size: _portrait),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GuideTileText(
                          piece.name,
                          style: GuideTileText.title,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GuideTierBadge(tier: piece.tier, i18n: i18n),
                    ],
                  ),
                  const SizedBox(height: 4),
                  GuideTileText(
                    [
                      for (final id in piece.bondIds)
                        if (bondNames[id] case final name?) name,
                    ].join(' · '),
                    style: GuideTileText.body,
                  ),
                  GuideTileText(
                    [
                      for (final trait in piece.normal.traits)
                        autochessPlainText(trait.text),
                    ].join(' '),
                    style: GuideTileText.line,
                    maxLines: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}
