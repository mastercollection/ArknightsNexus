import 'dart:async';

import 'package:flutter/material.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../services/autochess_deck_code.dart';
import '../../../services/autochess_deck_rules.dart';
import '../../../ui/redesign/rd_widgets.dart';

/// What the builder counts by the season's tables and what is our own
/// reading or limit.
void openAutochessDeckHelp(BuildContext context, NexusI18n i18n) {
  const topics = [
    'build',
    'count',
    'harmony',
    'slots',
    'damazti',
    'effects',
    'saved',
  ];
  const numbers = {
    'slots': autochessAssumedEquipSlots,
    'decks': autochessMaxDecks,
  };
  unawaited(
    showRdSheet<void>(
      context: context,
      builder: (_) => RdSheetFrame(
        title: i18n.t('autochess_deck.help'),
        closeLabel: i18n.t('kit.viewer.close'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final topic in topics) ...[
              Text(
                i18n.t('autochess_deck.help.$topic.title'),
                style: RdText.sectionTitle,
              ),
              const SizedBox(height: 4),
              Text(
                i18n.t('autochess_deck.help.$topic', numbers),
                style: RdText.secondary.copyWith(height: 1.5),
              ),
              if (topic != topics.last) const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    ),
  );
}
