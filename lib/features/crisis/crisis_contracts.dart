import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/crisis.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/hologram_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_widgets.dart';
import 'crisis_widgets.dart';

/// The contracts of a stage, grouped by how they are picked.
class CrisisContracts extends ConsumerWidget {
  const CrisisContracts({
    required this.stage,
    required this.active,
    required this.onToggle,
    super.key,
  });

  final HologramStage stage;
  final List<HologramContract> active;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final groups = hologramGroups(stage);
    final on = {for (final contract in active) contract.id};

    Widget tiles(HologramContractGroup group) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, contract) in group.contracts.indexed) ...[
              if (index > 0) const SizedBox(height: 8),
              _ContractTile(
                contract: contract,
                kind: group.kind,
                on: on.contains(contract.id),
                onTap: group.kind == HologramGroupKind.fixed
                    ? null
                    : () => onToggle(contract.id),
              ),
            ],
          ],
        );

    final sections = <Widget>[];
    for (final kind in HologramGroupKind.values) {
      final ofKind = [
        for (final group in groups)
          if (group.kind == kind) group,
      ];
      if (ofKind.isEmpty) {
        continue;
      }
      sections.add(
        EventSection(
          title: i18n.t('crisis.group.${kind.name}'),
          note: i18n.t('crisis.group.${kind.name}.note'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, group) in ofKind.indexed) ...[
                if (index > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1, color: RdColors.border),
                  ),
                tiles(group),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, section) in sections.indexed) ...[
          if (index > 0) const SizedBox(height: 14),
          section,
        ],
      ],
    );
  }
}

class _ContractTile extends StatelessWidget {
  const _ContractTile({
    required this.contract,
    required this.kind,
    required this.on,
    required this.onTap,
  });

  final HologramContract contract;
  final HologramGroupKind kind;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final exclusive = kind == HologramGroupKind.chooseOne ||
        kind == HologramGroupKind.exclusive;
    final icon = switch (kind) {
      HologramGroupKind.fixed => Icons.lock_outline,
      HologramGroupKind.free =>
        on ? Icons.check_box : Icons.check_box_outline_blank,
      _ => on ? Icons.radio_button_checked : Icons.radio_button_unchecked,
    };
    final radius = BorderRadius.circular(RdRadii.inner);
    return Semantics(
      container: true,
      button: onTap != null,
      checked: on,
      inMutuallyExclusiveGroup: exclusive,
      child: Material(
        color: on ? RdColors.accentSoft : RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: on ? RdColors.accentLine : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('crisis-contract-${contract.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CrisisScoreMark(score: contract.score, on: on),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: CrisisText(
                      contract.description,
                      values: contract.values,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Icon(
                    icon,
                    size: 20,
                    color: on ? RdColors.accentHover : RdColors.text3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
