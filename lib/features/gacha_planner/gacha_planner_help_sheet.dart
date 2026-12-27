import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_odds.dart';
import '../../ui/redesign/rd_widgets.dart';

/// What the planner takes from the game's tables and what it assumes.
Future<void> showGachaPlannerHelpSheet(
  BuildContext context,
  GachaIncome costs,
) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    dialogMaxHeight: 760,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final i18n = ref.watch(i18nProvider);
        final values = {
          'pull': costs.pullOrundum,
          'prime': costs.primeOrundum,
          'selection': gachaSelectionPulls,
          'mean': gachaMeanPullsPerSix().toStringAsFixed(1),
        };
        return RdSheetFrame(
          title: i18n.t('gacha_planner.help.title'),
          closeLabel: i18n.t('kit.viewer.close'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, section) in const [
                ('tables', ['costs', 'income', 'signIn', 'tickets']),
                (
                  'assumed',
                  [
                    'days',
                    'own',
                    'free',
                    'selection',
                    'pity',
                    'carry',
                    'records',
                    'sixDay',
                    'estimate',
                  ]
                ),
                ('odds', ['exact', 'mean', 'left']),
                ('missing', ['permits']),
              ].indexed) ...[
                if (index > 0) const SizedBox(height: 18),
                RdHeading(
                  i18n.t('gacha_planner.help.${section.$1}'),
                  fontSize: 14,
                ),
                for (final line in section.$2)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '·  ',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.55,
                            color: RdColors.text3,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            i18n.t(
                              'gacha_planner.help.${section.$1}.$line',
                              values,
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.55,
                              color: RdColors.text2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    ),
  );
}
