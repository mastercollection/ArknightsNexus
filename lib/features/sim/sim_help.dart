import 'dart:async';

import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';

/// Opens the simulator's help: how to place, what the colours mean and what
/// it leaves out.
class SimHelpButton extends StatelessWidget {
  const SimHelpButton({required this.i18n, super.key});

  final NexusI18n i18n;

  static const _topics = [
    'place',
    'tiles',
    'limit',
    'training',
    'range',
    'routes',
  ];

  @override
  Widget build(BuildContext context) {
    return RdIconButton(
      key: const Key('sim-help'),
      icon: Icons.help_outline,
      tooltip: i18n.t('sim.help'),
      onPressed: () => unawaited(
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
                    i18n.t('sim.help.$topic'),
                    style: RdText.secondary.copyWith(height: 1.5),
                  ),
                  if (topic != _topics.last) const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
