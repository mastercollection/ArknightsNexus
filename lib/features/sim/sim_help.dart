import 'dart:async';

import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_saved_layouts.dart';
import '../../services/sim/sim_summons.dart';
import '../../ui/redesign/rd_widgets.dart';

/// Opens the simulator's help: how to place, draw and save, what the
/// ranges are made of, and what is left out.
class SimHelpButton extends StatelessWidget {
  const SimHelpButton({required this.i18n, super.key});

  final NexusI18n i18n;

  static const _topics = [
    'place',
    'keys',
    'tiles',
    'limit',
    'summons',
    'training',
    'range',
    'routes',
    'draw',
    'layouts',
  ];

  static void open(BuildContext context, NexusI18n i18n) => unawaited(
        showRdSheet<void>(
          context: context,
          builder: (_) => RdSheetFrame(
            title: i18n.t('sim.help'),
            closeLabel: i18n.t('sim.close'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final topic in _topics) ...[
                  Text(
                    i18n.t('sim.help.$topic.title'),
                    style: RdText.sectionTitle,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    i18n.t('sim.help.$topic', _limits),
                    style: RdText.secondary.copyWith(height: 1.5),
                  ),
                  if (topic != _topics.last) const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      );

  /// The app's own limits the texts name.
  static const _limits = {
    'drawings': simMaxDrawings,
    'length': simMaxLabelLength,
    'layouts': simMaxLayouts,
    'summons': simSummonsEach,
  };

  @override
  Widget build(BuildContext context) => RdIconButton(
        key: const Key('sim-help'),
        icon: Icons.help_outline,
        tooltip: i18n.t('sim.help'),
        onPressed: () => open(context, i18n),
      );
}
