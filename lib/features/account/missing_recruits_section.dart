import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/recruit_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../recruit/recruit_tool.dart';
import '../shared/operator_obtain.dart';
import '../shared/region_snapshot_providers.dart';
import '../tools/tool_registry.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'roster.dart';

/// Operators of the recruitment pool the account lacks, highest rarity first;
/// within one rarity in the order of the pool. An operator the region's data
/// does not have is left out: there would be no name for it.
List<RosterOperator> missingRecruits(Roster roster, RecruitData recruit) {
  final missing = <RosterOperator>[];
  final seen = <String>{};
  for (final entry in recruit.pool) {
    final operator = roster.operator(entry.operatorId);
    if (operator != null && !operator.isOwned && seen.add(entry.operatorId)) {
      missing.add(operator);
    }
  }
  return [
    for (var rarity = 6; rarity >= 1; rarity--)
      ...missing.where((operator) => operator.detail.rarity == rarity),
  ];
}

/// "Recruitable and missing".
class MissingRecruitsSection extends ConsumerStatefulWidget {
  const MissingRecruitsSection({required this.compact, super.key});

  final bool compact;

  @override
  ConsumerState<MissingRecruitsSection> createState() =>
      _MissingRecruitsSectionState();
}

class _MissingRecruitsSectionState
    extends ConsumerState<MissingRecruitsSection> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = widget.compact;
    final roster = ref.watch(accountRosterProvider).valueOrNull;
    final recruit = ref.watch(recruitDataProvider).valueOrNull;
    // Without a usable pool there is nothing true to say here; the
    // recruitment page explains what is wrong with it.
    if (roster == null || recruit == null || !recruit.isUsable) {
      return const SizedBox.shrink();
    }
    final recruitOnly = ref.watch(operatorObtainFlagsProvider).recruitOnly;
    final hasTool = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == recruitTool.id && tool.available);
    final missing = missingRecruits(roster, recruit);
    final limit = compact ? 12 : 20;
    final shown = _all ? missing : missing.take(limit).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 16),
      child: AccountCard(
        compact: compact,
        title: i18n.t('account.recruit.title'),
        description: missing.isEmpty
            ? null
            : i18n.t('account.recruit.count', {'count': missing.length}),
        children: [
          if (missing.isEmpty)
            Text(i18n.t('account.recruit.none'), style: RdText.muted)
          else ...[
            RdAutoGrid(
              minTileWidth: compact ? 148 : 200,
              gap: compact ? 6 : 8,
              equalHeight: true,
              children: [
                for (final operator in shown)
                  _Recruit(
                    key: ValueKey('account-recruit-${operator.detail.id}'),
                    operator: operator,
                    badge: recruitOnly.contains(operator.detail.id)
                        ? i18n.t('account.recruit.only')
                        : null,
                    onTap: () => context.push(
                      hasTool
                          ? recruitLookupPath(operator.detail.id)
                          : '/operators/'
                              '${Uri.encodeComponent(operator.detail.id)}',
                    ),
                  ),
              ],
            ),
            if (missing.length > limit) ...[
              const SizedBox(height: 10),
              ShowAllButton(
                key: const Key('account-recruit-all'),
                i18n: i18n,
                compact: compact,
                open: _all,
                count: missing.length,
                onPressed: () => setState(() => _all = !_all),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _Recruit extends StatelessWidget {
  const _Recruit({
    required this.operator,
    required this.badge,
    required this.onTap,
    super.key,
  });

  final RosterOperator operator;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = operator.detail;
    final badge = this.badge;
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                RdPortrait(
                  charId: detail.id,
                  name: detail.name,
                  size: 40,
                  radius: RdRadii.control,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        detail.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${detail.rarity}★',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RdColors.rarity,
                            ),
                          ),
                          if (badge != null)
                            RdPill(
                              label: badge,
                              fontSize: 11,
                              color: RdColors.accentSoft,
                              textColor: RdColors.accentText,
                            ),
                        ],
                      ),
                    ],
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
