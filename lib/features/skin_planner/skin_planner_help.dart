import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'skin_planner_controller.dart';

/// Where the dates and prices come from, and how the planner counts.
Future<void> showSkinPlannerHelp(BuildContext context) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    dialogMaxHeight: 760,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final i18n = ref.watch(i18nProvider);
        final calendar = ref.watch(skinPlannerCalendarProvider).valueOrNull;
        final parts = [
          (
            'dates',
            [
              i18n.t('skin_planner.help.dates.exact'),
              if (ref.watch(regionProvider) == RegionCode.cn)
                i18n.t('skin_planner.help.dates.cn')
              else
                i18n.t('skin_planner.help.dates.estimate'),
              if (calendar != null)
                for (final source in calendar.ahead.keys)
                  if (calendar.delayAfter(source) case final delay?)
                    i18n.t('skin_planner.help.dates.delay', {
                      'region': source.toUpperCase(),
                      'days': (delay / Duration.secondsPerDay).round(),
                    }),
            ]
          ),
          ('price', [i18n.t('skin_planner.help.price.text')]),
          ('income', [i18n.t('skin_planner.help.income.text')]),
        ];
        return RdSheetFrame(
          title: i18n.t('skin_planner.help.title'),
          closeLabel: i18n.t('kit.viewer.close'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              for (final (index, (id, texts)) in parts.indexed) ...[
                if (index > 0) const SizedBox(height: 8),
                RdHeading(i18n.t('skin_planner.help.$id'), fontSize: 14),
                for (final text in texts)
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.55,
                      color: RdColors.text2,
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
