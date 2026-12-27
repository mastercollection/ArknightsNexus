import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/operator.dart';
import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/app_prefs.dart';
import '../../shared/operator_lookup.dart';
import 'guide_lookup.dart';
import 'guide_widgets.dart';
import 'piece_forms.dart';

Future<void> showAutochessPieceSheet(
  BuildContext context, {
  required AutochessSeason season,
  required AutochessPiece piece,
}) =>
    showGuideSheet(
      context,
      maxWidth: 680,
      builder: (_) => _PieceSheet(season: season, piece: piece),
    );

class _PieceSheet extends ConsumerWidget {
  const _PieceSheet({required this.season, required this.piece});

  final AutochessSeason season;
  final AutochessPiece piece;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    void open(String location) => Navigator.of(context).pop(location);
    final operatorId = piece.tmplId ?? piece.charId;
    final lookup = operatorId == null
        ? null
        : ref.watch(operatorLookupProvider(operatorId)).valueOrNull;
    final detail = lookup?.detail;
    final skill = detail?.skills.elementAtOrNull(piece.skillIndex)?.name;
    final OperatorModule? module = detail?.modules
        .where((module) => module.uniEquipId == piece.moduleId)
        .firstOrNull;
    // One the user does not want to see has no page for them.
    final hasPage = detail != null &&
        (detail.unreleasedSource == null ||
            ref.watch(includeUnreleasedProvider));
    final price = season.rules.piecePrices[piece.tier];

    return GuideSheet(
      title: piece.name,
      season: season,
      i18n: i18n,
      leading: GuidePortrait(piece: piece, size: 56),
      pills: [
        GuideTierBadge(tier: piece.tier, i18n: i18n),
        Text(
          [
            if (piece.profession case final profession?)
              i18n.profession(profession),
            i18n.t('autochess.piece.kind.${piece.kind.name}'),
          ].join(' · '),
          style: RdText.small,
        ),
      ],
      children: [
        if (piece.bondIds.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in piece.bondIds)
                if (season.bondById(id) case final bond?)
                  RdChip(
                    key: ValueKey('autochess-piece-bond-$id'),
                    label: bond.name,
                    onPressed: () =>
                        open(autochessBondPath(season.info.id, bond.id)),
                  ),
            ],
          ),
        const SizedBox(height: 14),
        PieceForms(
          piece: piece,
          i18n: i18n,
          skillName: skill,
          moduleName: module?.uniEquipName,
        ),
        const SizedBox(height: 14),
        for (final line in [
          if (piece.upgradeCount > 0)
            i18n.t(
              'autochess.piece.upgrade',
              {'count': piece.upgradeCount},
            ),
          if (price != null) i18n.t('autochess.piece.price', {'price': price}),
          if (piece.backupName.isNotEmpty)
            i18n.t('autochess.piece.backup', {'name': piece.backupName}),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: GuideNote(line),
          ),
        if (hasPage) ...[
          const SizedBox(height: 10),
          GuideLink(
            key: const ValueKey('autochess-operator-page'),
            leading: const Icon(
              Icons.person_outline,
              size: 20,
              color: RdColors.text2,
            ),
            label: i18n.t('autochess.piece.page', {'name': detail.name}),
            onTap: () => open('/operators/${Uri.encodeComponent(detail.id)}'),
          ),
        ],
      ],
    );
  }
}
