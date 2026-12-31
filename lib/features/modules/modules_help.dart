import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';

/// The topics of the help sheet, in order: `modules.help.<name>.title` and
/// `.body`.
const _topics = ['runs', 'slots', 'kills', 'account'];

/// Explains how the planner reads the missions.
Future<void> showModulesHelp(BuildContext context, NexusI18n i18n) {
  return showRdSheet<void>(
    context: context,
    builder: (sheetContext) => RdSheetFrame(
      title: i18n.t('modules.help.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          for (final topic in _topics)
            RdHeading(
              i18n.t('modules.help.$topic.title'),
              fontSize: 14,
              description: i18n.t('modules.help.$topic.body'),
              descriptionStyle: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: RdColors.text2,
              ),
            ),
        ],
      ),
    ),
  );
}
