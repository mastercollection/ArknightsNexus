import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/sim/sim_drawing.dart';
import '../../ui/redesign/rd_widgets.dart';

/// What a tap on the map does while the player draws.
enum SimDrawTool { arrow, label, erase }

/// The tools for arrows and labels. It stands in the place of the squad
/// while the player draws.
class SimDrawBar extends StatelessWidget {
  const SimDrawBar({
    required this.i18n,
    required this.tool,
    required this.count,
    required this.status,
    required this.onTool,
    required this.onUndo,
    required this.onClear,
    required this.onDone,
    super.key,
  });

  final NexusI18n i18n;
  final SimDrawTool tool;

  /// How many drawings the map has.
  final int count;
  final Widget status;
  final ValueChanged<SimDrawTool> onTool;

  /// Null when there is nothing to undo or to clear.
  final VoidCallback? onUndo;
  final VoidCallback? onClear;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(i18n.t('sim.draw'))),
              Semantics(
                label: i18n.t('sim.layouts.drawings', {'count': count}),
                excludeSemantics: true,
                child: Text(
                  '$count/$simMaxDrawings',
                  key: const Key('sim-draw-count'),
                  style: RdText.mono(
                    fontSize: 13,
                    color: count < simMaxDrawings
                        ? RdColors.muted
                        : RdColors.warningText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          RdSegmented<SimDrawTool>(
            semanticLabel: i18n.t('sim.draw'),
            segments: [
              for (final tool in SimDrawTool.values)
                RdSegment(
                  tool,
                  i18n.t('sim.draw.${tool.name}'),
                  key: ValueKey('sim-draw-${tool.name}'),
                ),
            ],
            selected: tool,
            onChanged: onTool,
          ),
          const SizedBox(height: 10),
          status,
          const SizedBox(height: 10),
          Row(
            spacing: 8,
            children: [
              RdIconButton(
                key: const Key('sim-draw-undo'),
                icon: Icons.undo,
                tooltip: i18n.t('sim.draw.undo'),
                onPressed: onUndo,
              ),
              RdIconButton(
                key: const Key('sim-draw-clear'),
                icon: Icons.delete_sweep_outlined,
                tooltip: i18n.t('sim.draw.clear'),
                onPressed: onClear,
              ),
              const Spacer(),
              RdButton(
                key: const Key('sim-draw-done'),
                label: i18n.t('sim.draw.done'),
                variant: RdButtonVariant.primary,
                onPressed: onDone,
              ),
            ],
          ),
        ],
      );
}
