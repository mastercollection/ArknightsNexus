import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stage_format.dart';

/// The switch between the groups of stages: the stage list's, and that of
/// every tool that starts with a stage.
class StageCategoryChips extends StatelessWidget {
  const StageCategoryChips({
    required this.i18n,
    required this.categories,
    required this.selected,
    required this.onSelect,
    this.onComing,
    super.key,
  });

  final NexusI18n i18n;
  final List<StageCategory> categories;

  /// Null while the stages to come are selected.
  final StageCategory? selected;
  final ValueChanged<StageCategory> onSelect;

  /// Shows the stages the region does not have yet, which are a group of
  /// their own at the end; null leaves it out.
  final VoidCallback? onComing;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Semantics(
      container: true,
      label: i18n.t('stages.category'),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final category in categories)
            RdChip(
              label: i18n.t(category.labelKey),
              selected: category == selected,
              height: compact ? 38 : 32,
              onPressed: () => onSelect(category),
            ),
          if (onComing != null)
            RdChip(
              label: i18n.t('events.upcoming.title'),
              selected: selected == null,
              height: compact ? 38 : 32,
              onPressed: onComing,
            ),
        ],
      ),
    );
  }
}
