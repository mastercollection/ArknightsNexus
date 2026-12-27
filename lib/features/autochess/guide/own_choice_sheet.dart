import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import 'guide_lookup.dart';
import 'guide_widgets.dart';
import 'piece_forms.dart';

/// How many slots for an own operator a deck can have, by tier; the tiers
/// alone where the season sets no limit.
String ownChoiceLimits(
  NexusI18n i18n,
  AutochessSeason season, {
  String separator = ' · ',
}) =>
    [
      for (final tier
          in season.ownChoicePieces.map((piece) => piece.tier).toSet())
        switch (season.rules.diyLimits[tier]) {
          final limit? =>
            i18n.t('autochess.diy.limit', {'tier': tier, 'count': limit}),
          null => i18n.t('autochess.tier', {'tier': tier}),
        },
    ].join(separator);

/// The free slots of a season: no operators, but what level an operator the
/// player puts in one has.
Future<void> showOwnChoiceSheet(
  BuildContext context, {
  required AutochessSeason season,
}) =>
    showGuideSheet(context, builder: (_) => _OwnChoiceSheet(season: season));

class _OwnChoiceSheet extends ConsumerWidget {
  const _OwnChoiceSheet({required this.season});

  final AutochessSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // The slots of a tier are alike.
    final byTier = {
      for (final piece in season.ownChoicePieces.reversed) piece.tier: piece,
    };
    return GuideSheet(
      title: i18n.t('autochess.piece.kind.diy'),
      season: season,
      i18n: i18n,
      children: [
        GuideNote(i18n.t('autochess.diy.note')),
        for (final tier in byTier.keys.toList()..sort())
          GuideBlock(
            title: switch (season.rules.diyLimits[tier]) {
              final limit? =>
                i18n.t('autochess.diy.limit', {'tier': tier, 'count': limit}),
              null => i18n.t('autochess.tier', {'tier': tier}),
            },
            children: [
              PieceForms(piece: byTier[tier]!, i18n: i18n),
              if (byTier[tier]!.upgradeCount case final count when count > 0)
                GuideNote(i18n.t('autochess.piece.upgrade', {'count': count})),
            ],
          ),
      ],
    );
  }
}
