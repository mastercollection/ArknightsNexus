import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/crisis_history.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../events/events_widgets.dart';
import '../shared/region_async.dart';
import 'crisis_history_providers.dart';
import 'crisis_history_widgets.dart';
import 'crisis_tabs.dart';
import 'crisis_tool.dart';

/// `/tools/crisis/history`: the seasons of the Contingency Contract, newest
/// first, and the maps no season names.
class CrisisHistoryScreen extends ConsumerWidget {
  const CrisisHistoryScreen({super.key});

  static const routeName = 'crisis-history';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(crisisHistoryProvider).orLoading;
    final history = data.valueOrNull;
    return RdToolPage(
      title: i18n.t('crisis.history.title'),
      backTooltip: i18n.t('kit.back'),
      headerBottom: const CrisisTabs(current: CrisisTab.history),
      child: history == null
          ? CrisisHistoryState(
              data: data,
              onRetry: () => ref.invalidate(
                crisisHistoryOfProvider(ref.read(regionProvider)),
              ),
              missing: const SizedBox.shrink(),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RdNotice(text: i18n.t('crisis.history.note')),
                for (final kind in const [
                  ContractSeriesKind.scored,
                  ContractSeriesKind.risk,
                ])
                  if ([
                    for (final season in history.seasons)
                      if (season.kind == kind) season,
                  ]
                      case final seasons when seasons.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _Series(kind: kind, seasons: seasons),
                  ],
                const SizedBox(height: 14),
                EventSection(
                  title: i18n.t('crisis.history.loose'),
                  note: i18n.t('crisis.history.loose.note'),
                  child: const LooseContractMaps(),
                ),
              ],
            ),
    );
  }
}

class _Series extends ConsumerWidget {
  const _Series({required this.kind, required this.seasons});

  final ContractSeriesKind kind;
  final List<ContractSeason> seasons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final clock = ref.watch(eventsClockProvider);
    return EventSection(
      title: i18n.t('crisis.history.${kind.name}'),
      note: i18n.t('crisis.history.${kind.name}.note'),
      child: RdAutoGrid(
        minTileWidth: 260,
        maxColumns: 4,
        equalHeight: true,
        children: [
          for (final season in seasons)
            ContractTile(
              key: ValueKey('crisis-season-${season.id}'),
              code: season.code,
              title: season.name,
              subtitle: contractSeasonDates(season),
              status: contractSeasonStatus(i18n, season, clock),
              path: crisisHistorySeasonPath(season.id),
            ),
        ],
      ),
    );
  }
}
