import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'farm_providers.dart';

/// The topics of the help sheet, in order: `farm.help.<name>.title` and
/// `.body`.
const _topics = [
  'sanity',
  'samples',
  'stages',
  'weekly',
  'recipe',
  'needed',
  'events',
  'source',
];

/// Explains how the farming page reads its numbers.
Future<void> showFarmHelp(BuildContext context, NexusI18n i18n) {
  return showRdSheet<void>(
    context: context,
    builder: (sheetContext) => RdSheetFrame(
      title: i18n.t('farm.help.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, topic) in _topics.indexed) ...[
            if (index > 0) const SizedBox(height: 16),
            RdHeading(
              i18n.t('farm.help.$topic.title'),
              fontSize: 14,
              description: i18n.t(
                'farm.help.$topic.body',
                {'samples': FarmFilters.defaultMinSamples},
              ),
              descriptionStyle: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: RdColors.text2,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
