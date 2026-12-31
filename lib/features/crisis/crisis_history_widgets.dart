import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/crisis_history.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../shared/region_async.dart';
import 'crisis_history_providers.dart';
import 'crisis_tool.dart';

/// What a page shows while it has no season or map: the pack loads, could not
/// be loaded, or does not have what the address names ([missing]).
class CrisisHistoryState extends ConsumerWidget {
  const CrisisHistoryState({
    required this.data,
    required this.onRetry,
    required this.missing,
    super.key,
  });

  final AsyncValue<Object?> data;
  final VoidCallback onRetry;
  final Widget missing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return data.when(
      skipLoadingOnReload: true,
      loading: () => RdToolLoading(i18n: i18n),
      error: (error, _) =>
          ToolFailureView(i18n: i18n, error: error, onRetry: onRetry),
      data: (_) => missing,
    );
  }
}

/// `위기 협약 #5`. The names of the seasons do not say which mode they are of.
String contractSeasonLabel(NexusI18n i18n, ContractSeason season) =>
    contractCodeLabel(i18n, season.code);

String contractCodeLabel(NexusI18n i18n, String code) =>
    i18n.t('crisis.search.contract', {'code': code});

/// The dates of [season] in the reader's region, or nothing.
String contractSeasonDates(ContractSeason season) => season.start <= 0
    ? ''
    : season.end <= 0
        ? formatEventDate(season.start)
        : formatEventDateRange(season.start, season.end);

/// A countdown for a season that runs or is still to come; null for one that
/// is over. The tables of a region can have a season before it starts.
Widget? contractSeasonStatus(
  NexusI18n i18n,
  ContractSeason season,
  DateTime Function() clock,
) {
  final now = EventService.epochSecondsOf(clock());
  if (season.start <= 0 || season.end < now) {
    return null;
  }
  return now < season.start
      ? RdCountdownChip(
          until: EventService.dateTimeOf(season.start),
          i18n: i18n,
          prefix: i18n.t('events.status.startsIn'),
          endedLabel: i18n.t('events.period.running'),
          now: clock,
        )
      : RdCountdownChip(
          // The end is the last second.
          until: EventService.dateTimeOf(season.end + 1),
          i18n: i18n,
          prefix: i18n.t('events.status.endsIn'),
          now: clock,
        );
}

/// A tile that opens a page: a number in the monospace face, what it is and
/// a line under it.
class ContractTile extends StatelessWidget {
  const ContractTile({
    required this.code,
    required this.title,
    required this.path,
    this.subtitle = '',
    this.status,
    this.highlighted = false,
    super.key,
  });

  final String code;
  final String title;
  final String subtitle;

  /// Under the texts (a countdown). The tile is tinted with one: the chip has
  /// the color of the plain tile.
  final Widget? status;

  /// Marks the main map of a season.
  final bool highlighted;

  /// What it opens.
  final String path;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: status == null ? RdColors.surface3 : RdColors.accentSoft,
      borderRadius: BorderRadius.circular(RdRadii.inner),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(path),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 40),
                child: Text(
                  code,
                  style: RdText.mono(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: highlighted ? RdColors.accentText : RdColors.text2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(subtitle, style: RdText.small),
                    ],
                    if (status case final status?) ...[
                      const SizedBox(height: 6),
                      status,
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, size: 20, color: RdColors.text3),
            ],
          ),
        ),
      ),
    );
  }
}

/// Loads the maps that belong to no season again. They are found by leaving
/// out those of the seasons, so the seasons come first when they are what
/// could not be loaded: the maps would only get the same failure again.
void retryLooseContractMaps(WidgetRef ref) {
  final region = ref.read(regionProvider);
  if (ref.read(crisisHistoryOfProvider(region)).hasError) {
    ref.invalidate(crisisHistoryOfProvider(region));
  } else {
    ref.invalidate(crisisLooseMapsOfProvider(region));
  }
}

/// The maps that belong to no season.
class LooseContractMaps extends ConsumerWidget {
  const LooseContractMaps({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final maps = ref.watch(crisisLooseMapsProvider).orLoading;
    if (maps.valueOrNull case final maps? when maps.isNotEmpty) {
      return RdAutoGrid(
        minTileWidth: 260,
        maxColumns: 4,
        equalHeight: true,
        children: [
          for (final map in maps)
            ContractTile(
              key: ValueKey('crisis-map-${map.id}'),
              code: map.code,
              // Both kinds of seasons have a map 01-01.
              title: i18n.t('crisis.history.${map.kind.name}'),
              path: crisisHistoryMapPath(crisisLooseSeasonId, map.id),
            ),
        ],
      );
    }
    return CrisisHistoryState(
      data: maps,
      onRetry: () => retryLooseContractMaps(ref),
      missing: Text(
        i18n.t('crisis.history.loose.none'),
        style: RdText.secondary,
      ),
    );
  }
}
