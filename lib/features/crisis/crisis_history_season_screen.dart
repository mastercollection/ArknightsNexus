import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/crisis_history.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../events/events_providers.dart';
import '../events/events_widgets.dart';
import '../medals/medals_tool.dart';
import '../shared/region_async.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'crisis_history_providers.dart';
import 'crisis_history_widgets.dart';
import 'crisis_tool.dart';

/// `/tools/crisis/history/:seasonId`: the maps, ratings and medals of a
/// season; under [crisisLooseSeasonId] the maps that belong to none.
class CrisisHistorySeasonScreen extends ConsumerWidget {
  const CrisisHistorySeasonScreen({required this.seasonId, super.key});

  static const routeName = 'crisis-history-season';

  final String seasonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    if (seasonId == crisisLooseSeasonId) {
      return RdToolPage(
        title: i18n.t('crisis.history.loose'),
        subtitle: i18n.t('crisis.history.title'),
        backTooltip: i18n.t('kit.back'),
        backFallback: crisisHistoryPath,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RdNotice(text: i18n.t('crisis.history.loose.note')),
            const SizedBox(height: 14),
            const RdCard.tile(child: LooseContractMaps()),
          ],
        ),
      );
    }
    final data = ref.watch(crisisHistoryProvider).orLoading;
    final history = data.valueOrNull;
    final season = history?.season(seasonId);
    if (history == null || season == null) {
      return RdToolPage(
        title: i18n.t('crisis.history.title'),
        backTooltip: i18n.t('kit.back'),
        backFallback: crisisHistoryPath,
        child: CrisisHistoryState(
          data: data,
          onRetry: () => ref.invalidate(
            crisisHistoryOfProvider(ref.read(regionProvider)),
          ),
          missing: ToolMissingView(
            title: i18n.t('crisis.history.missing.title'),
            message: i18n.t('crisis.history.missing.message'),
            label: i18n.t('crisis.missing.action'),
            path: crisisHistoryPath,
          ),
        ),
      );
    }
    final dates = contractSeasonDates(season);
    final status =
        contractSeasonStatus(i18n, season, ref.watch(eventsClockProvider));
    const gap = SizedBox(height: 14);
    return RdToolPage(
      title: season.name,
      subtitle: contractSeasonLabel(i18n, season),
      backTooltip: i18n.t('kit.back'),
      backFallback: crisisHistoryPath,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Phones show no subtitle.
              if (context.rdLayout == RdLayout.compact)
                Text(contractSeasonLabel(i18n, season), style: RdText.body),
              if (dates.isNotEmpty) Text(dates, style: RdText.muted),
              if (status != null) status,
            ],
          ),
          const SizedBox(height: 12),
          RdNotice(text: i18n.t('crisis.history.note')),
          gap,
          EventSection(
            title: i18n.t('crisis.history.maps'),
            note:
                season.maps.isEmpty ? null : i18n.t('crisis.history.maps.note'),
            child: season.maps.isEmpty
                ? Text(
                    i18n.t('crisis.history.maps.none'),
                    style: RdText.secondary.copyWith(height: 1.5),
                  )
                : _Maps(history: history, season: season),
          ),
          if (season.kind == ContractSeriesKind.scored &&
              history.ratings.length > 1) ...[
            gap,
            EventSection(
              title: i18n.t('crisis.history.ratings'),
              note: i18n.t('crisis.history.ratings.note'),
              child: _Ratings(ratings: history.ratings),
            ),
          ],
          if (season.medals.isNotEmpty) ...[
            gap,
            EventSection(
              title: i18n.t('crisis.medals'),
              child: RdAutoGrid(
                minTileWidth: 420,
                maxColumns: 2,
                equalHeight: true,
                gap: 10,
                children: [
                  for (final medal in season.medals) _Medal(medal: medal),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Maps extends ConsumerWidget {
  const _Maps({required this.history, required this.season});

  final CrisisHistoryData history;
  final ContractSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdAutoGrid(
      minTileWidth: 260,
      maxColumns: 4,
      equalHeight: true,
      children: [
        for (final map in season.maps)
          ContractTile(
            key: ValueKey('crisis-map-${map.id}'),
            code: map.code,
            title: i18n.t(
              'crisis.history.map.${map.isMain ? 'main' : 'rotating'}'
              '.${season.kind.name}',
            ),
            subtitle: !map.returns
                ? ''
                : switch (history.originOf(map)) {
                    final origin? => i18n.t(
                        'crisis.history.map.returns',
                        {'season': origin.name},
                      ),
                    null => i18n.t('crisis.history.map.returnsUnknown'),
                  },
            highlighted: map.isMain,
            path: crisisHistoryMapPath(season.id, map.id),
          ),
      ],
    );
  }
}

/// The ratings, the best first.
class _Ratings extends ConsumerWidget {
  const _Ratings({required this.ratings});

  /// The lowest first.
  final List<ContractRating> ratings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdAutoGrid(
      minTileWidth: 104,
      maxColumns: 7,
      equalHeight: true,
      gap: 8,
      children: [
        for (final (index, rating) in ratings.indexed.toList().reversed)
          RdInset(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Column(
              children: [
                Text(
                  rating.name,
                  style: RdText.mono(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: RdColors.accentText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  // The lowest has no score it starts at.
                  rating.from < 0
                      ? i18n.t(
                          'crisis.history.rating.below',
                          {'score': ratings[index + 1].from},
                        )
                      : i18n.t(
                          'crisis.history.rating.from',
                          {'score': rating.from},
                        ),
                  textAlign: TextAlign.center,
                  style: RdText.small,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A medal; it opens in the medal codex.
class _Medal extends ConsumerWidget {
  const _Medal({required this.medal});

  final ContractMedal medal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final obtain = medal.obtain.isNotEmpty
        ? medal.obtain
        // The game shows this medal without a word on how to get it; its
        // table lists the medals that have to be there first.
        : medal.needs > 0
            ? i18n.t('crisis.history.medal.all', {'count': medal.needs})
            : '';
    final opens = ref.watch(nexusToolsProvider).offers(medalsTool);
    final row = Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CachedImage(
            kind: CachedImageKind.medalIcon,
            id: medal.id,
            size: 52,
            shape: BoxShape.rectangle,
            fit: BoxFit.contain,
            placeholder: const Center(
              child: Icon(
                Icons.military_tech_outlined,
                size: 28,
                color: RdColors.text3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      medal.name,
                      style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    // It has the name of the medal it betters.
                    if (medal.advanced)
                      RdPill(
                        label: i18n.t('crisis.history.medal.advanced'),
                        color: RdColors.warningFill,
                        textColor: RdColors.warningText,
                        fontSize: 11,
                      ),
                    if (medal.riskLevel case final level?)
                      RdPill(
                        label: i18n.t(
                          'crisis.history.medal.risk',
                          {'level': level},
                        ),
                        color: RdColors.surface2,
                        fontSize: 11,
                      ),
                  ],
                ),
                if (obtain.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    obtain,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: RdColors.text2,
                    ),
                  ),
                ],
                if (medal.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    medal.description,
                    style: RdText.small.copyWith(height: 1.5),
                  ),
                ],
              ],
            ),
          ),
          if (opens) ...[
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 20, color: RdColors.text3),
          ],
        ],
      ),
    );
    return Semantics(
      button: opens,
      child: Material(
        key: ValueKey('crisis-medal-${medal.id}'),
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: opens ? () => context.push(medalPath(medal.id)) : null,
          child: row,
        ),
      ),
    );
  }
}
