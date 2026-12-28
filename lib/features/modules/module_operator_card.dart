import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/module_mission_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedContentDescription, unreleasedLabel;
import 'module_widgets.dart';
import 'modules_data.dart';

/// One operator of the planner: each module behind missions, with both of
/// them.
class ModuleOperatorCard extends StatelessWidget {
  const ModuleOperatorCard({
    required this.i18n,
    required this.group,
    required this.accessOf,
    required this.stageCodeOf,
    required this.onOpenOperator,
    required this.onOpenStage,
    required this.onShowRuns,
    required this.onOpenPlan,
    super.key,
  });

  final NexusI18n i18n;
  final ModuleOperatorGroup group;
  final ModuleAccess Function(ModuleEntry entry) accessOf;

  /// Null for a stage the region does not have.
  final String? Function(String stageId) stageCodeOf;
  final ValueChanged<String> onOpenOperator;
  final ValueChanged<String> onOpenStage;

  /// Opens the runs of a stage in the planner.
  final ValueChanged<String> onShowRuns;

  /// Opens the training plan of an operator or a form.
  final ValueChanged<String> onOpenPlan;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      key: ValueKey('module-operator-${group.operator.id}'),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          _header(),
          for (final entry in group.modules) _module(entry),
        ],
      ),
    );
  }

  Widget _header() {
    final operator = group.operator;
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('module-operator-open-${operator.id}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => onOpenOperator(operator.id),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            children: [
              ExcludeSemantics(
                child: RdPortrait(
                  charId: operator.id,
                  name: operator.name,
                  size: 48,
                  radius: RdRadii.chip,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      operator.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '★' * operator.rarity,
                          semanticsLabel: '${operator.rarity}★',
                          style: const TextStyle(
                            fontSize: 12,
                            color: RdColors.rarity,
                          ),
                        ),
                        Text(
                          i18n.profession(operator.profession),
                          style: RdText.small,
                        ),
                        if (operator.unreleasedSource case final source?)
                          UnreleasedBadge(
                            label: unreleasedLabel(i18n, source),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: RdColors.text3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _module(ModuleEntry entry) {
    final module = entry.module;
    final isForm = entry.planId != group.operator.id;
    return RdInset(
      key: ValueKey('module-entry-${module.uniEquipId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ModuleTypeBadge(module),
              Text(
                module.uniEquipName,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              Text(
                i18n.t('modules.unlock', {
                  'elite': moduleUnlockElite(module),
                  'level': module.unlockLevel,
                }),
                style: RdText.small,
              ),
              // The game files the modules of all her classes under Amiya.
              if (isForm)
                Text(
                  i18n.profession(entry.missions.first.profession),
                  style: RdText.small,
                ),
              ModuleAccessPill(i18n: i18n, access: accessOf(entry)),
              // The operator's own badge is in the header.
              if (module.unreleasedSource case final source?
                  when !group.operator.isUnreleased)
                UnreleasedBadge(
                  key: ValueKey('module-unreleased-${module.uniEquipId}'),
                  label: unreleasedLabel(i18n, source),
                  tooltip: unreleasedContentDescription(i18n, source),
                ),
            ],
          ),
          for (final (index, mission) in entry.missions.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _mission(index + 1, mission),
            ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdChip(
              key: ValueKey('module-open-plan-${module.uniEquipId}'),
              label: i18n.t('modules.openPlan'),
              leading: const Icon(
                Icons.trending_up,
                size: 14,
                color: RdColors.text2,
              ),
              onPressed: () => onOpenPlan(entry.planId),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mission(int number, ModuleStageMission mission) {
    final stageId = mission.mission.jumpStageId;
    final code = stageId == null ? null : stageCodeOf(stageId);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 18,
          child: Text(
            '$number',
            style: RdText.mono(fontSize: 13, color: RdColors.text3),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                mission.mission.description,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: RdColors.text2,
                ),
              ),
              if (stageId != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (code != null)
                      RdChip(
                        key:
                            ValueKey('module-open-stage-${mission.mission.id}'),
                        label: code,
                        trailing: const Icon(
                          Icons.arrow_forward,
                          size: 14,
                          color: RdColors.text2,
                        ),
                        onPressed: () => onOpenStage(stageId),
                      ),
                    RdChip(
                      key: ValueKey('module-show-runs-${mission.mission.id}'),
                      label: i18n.t('modules.showRuns'),
                      leading: const Icon(
                        Icons.format_list_numbered,
                        size: 14,
                        color: RdColors.text2,
                      ),
                      onPressed: () => onShowRuns(stageId),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
