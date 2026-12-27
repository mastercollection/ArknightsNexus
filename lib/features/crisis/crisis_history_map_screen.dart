import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/crisis_history.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../stages/stage_detail_body.dart';
import '../stages/stage_map_preview.dart';
import 'crisis_history_providers.dart';
import 'crisis_history_widgets.dart';
import 'crisis_tool.dart';

/// `/tools/crisis/history/:seasonId/:mapId`: a map of a season, or one that
/// belongs to none, in the shared stage view, with the enemies its level file
/// has before any contract.
class CrisisHistoryMapScreen extends ConsumerWidget {
  const CrisisHistoryMapScreen({
    required this.seasonId,
    required this.mapId,
    super.key,
  });

  static const routeName = 'crisis-history-map';

  final String seasonId;

  /// As the season has it: with the `_b` of a map that comes back.
  final String mapId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final isLoose = seasonId == crisisLooseSeasonId;
    final data = ref.watch(crisisHistoryProvider).orLoading;
    final loose = isLoose ? ref.watch(crisisLooseMapsProvider).orLoading : null;
    final history = data.valueOrNull;
    final season = history?.season(seasonId);
    final map = isLoose
        ? loose?.valueOrNull?.where((map) => map.id == mapId).firstOrNull
        : season?.map(mapId);
    final fallback = crisisHistorySeasonPath(seasonId);
    if (history == null || map == null) {
      return RdToolPage(
        title: season?.name ?? i18n.t('crisis.history.title'),
        backTooltip: i18n.t('kit.back'),
        backFallback: fallback,
        child: CrisisHistoryState(
          data: loose ?? data,
          onRetry: () {
            final region = ref.read(regionProvider);
            // The maps without a season are found by leaving out the others.
            if (data.hasError || !isLoose) {
              ref.invalidate(crisisHistoryOfProvider(region));
            } else {
              ref.invalidate(crisisLooseMapsOfProvider(region));
            }
          },
          missing: ToolMissingView(
            title: i18n.t('crisis.history.map.missing.title'),
            message: i18n.t('crisis.history.map.missing.message'),
            label: i18n.t('crisis.history.map.missing.action'),
            path: fallback,
          ),
        ),
      );
    }
    return ToolBackScope(
      fallback: fallback,
      child: Scaffold(
        backgroundColor: RdColors.bg,
        body: StageDetailBody(
          source: LevelSource(contractLevelRef(map, season: season)),
          onBack: () => toolBack(context, fallback: fallback),
          lead: _Lead(map: map, origin: history.originOf(map)),
        ),
      ),
    );
  }
}

/// What the numbers are, whose map it is, and the game's picture of it.
class _Lead extends ConsumerWidget {
  const _Lead({required this.map, required this.origin});

  final ContractMap map;
  final ContractSeason? origin;

  static const _pictureWidth = 232.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final notices = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RdNotice(text: i18n.t('crisis.history.map.note')),
        if (map.returns) ...[
          const SizedBox(height: 8),
          RdNotice(
            key: const Key('crisis-map-returns'),
            text: switch (origin) {
              final origin? => i18n.t(
                  'crisis.history.map.returnNote',
                  {'season': origin.name},
                ),
              null => i18n.t('crisis.history.map.returnNoteUnknown'),
            },
          ),
        ],
      ],
    );
    // Takes no room when there is none.
    final picture = StageMapPreview(
      i18n: i18n,
      previewId: map.previewId,
      code: map.code,
      margin: compact
          ? const EdgeInsets.only(top: 12)
          : const EdgeInsetsDirectional.only(end: 14).resolve(
              Directionality.of(context),
            ),
    );
    return compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [notices, picture],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _pictureWidth),
                child: picture,
              ),
              Expanded(child: notices),
            ],
          );
  }
}
