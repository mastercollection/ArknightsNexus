import 'package:flutter/material.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/module_mission_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'modules_data.dart';

/// `PHASE_2` → 2.
int moduleUnlockElite(OperatorModule module) =>
    int.tryParse(module.unlockEvolvePhase.split('_').last) ?? 0;

/// The type of a module as the operator page writes it (`SPC-X`).
class ModuleTypeBadge extends StatelessWidget {
  const ModuleTypeBadge(this.module, {super.key});

  final OperatorModule module;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: RdColors.accentSoft,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Text(
        module.typeIcon.isEmpty
            ? module.typeName2
            : module.typeIcon.toUpperCase(),
        style: RdText.mono(
          fontSize: 12,
          color: RdColors.accentText,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// What the imported account can do with a module. Nothing without an
/// account.
class ModuleAccessPill extends StatelessWidget {
  const ModuleAccessPill({
    required this.i18n,
    required this.access,
    super.key,
  });

  final NexusI18n i18n;
  final ModuleAccess access;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color text) = switch (access) {
      ModuleAccess.unlocked => (RdColors.successFill, RdColors.success),
      ModuleAccess.ready => (RdColors.accentSoft, RdColors.accentText),
      _ => (RdColors.white5, RdColors.text3),
    };
    return access == ModuleAccess.unknown
        ? const SizedBox.shrink()
        : RdPill(
            label: i18n.t('modules.access.${access.name}'),
            color: fill,
            textColor: text,
          );
  }
}

/// One mission inside a run: who has to do it, for which module, and the
/// game's own sentence. A tap opens the operator.
class ModuleMissionTile extends StatelessWidget {
  const ModuleMissionTile({
    required this.i18n,
    required this.mission,
    required this.access,
    required this.onOpenOperator,
    super.key,
  });

  final NexusI18n i18n;
  final ModuleStageMission mission;
  final ModuleAccess access;
  final ValueChanged<String> onOpenOperator;

  @override
  Widget build(BuildContext context) {
    final operator = mission.operator;
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('module-mission-${mission.mission.id}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => onOpenOperator(operator.id),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: RdPortrait(
                  charId: operator.id,
                  name: operator.name,
                  size: 40,
                  radius: RdRadii.chip,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          operator.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: RdColors.text,
                          ),
                        ),
                        ModuleTypeBadge(mission.module),
                        ModuleAccessPill(i18n: i18n, access: access),
                        if (moduleUnreleasedSource(operator, mission.module)
                            case final source?)
                          UnreleasedBadge(
                            label: unreleasedLabel(i18n, source),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mission.mission.description,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        color: RdColors.text2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A line with an icon: a squad condition or a kill count of a run.
class ModuleFactRow extends StatelessWidget {
  const ModuleFactRow({
    required this.icon,
    required this.text,
    this.color = RdColors.text2,
    super.key,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, height: 1.45, color: color),
          ),
        ),
      ],
    );
  }
}
