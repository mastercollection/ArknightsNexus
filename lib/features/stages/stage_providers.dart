import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/preview.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../enemies/enemy_immunity.dart';
import '../events/events_providers.dart';
import '../shared/app_prefs.dart';
import '../shared/preview_content.dart';
import '../shared/region_async.dart';
import 'stage_ahead.dart';
import 'stage_format.dart';

/// The names the stage pages give zones and events in the selected region.
///
/// Usable at once: zones without a name of their own show their id until
/// the `events` pack is there, and stay that way when it cannot be loaded.
final stageZoneNamesProvider = Provider<StageZoneNames>((ref) {
  final events = ref.watch(eventsDataProvider);
  final now = ref.watch(eventsClockProvider)();
  return StageZoneNames(
    ref.watch(i18nProvider),
    events: events.valueOrNull,
    nowSeconds: now.millisecondsSinceEpoch ~/ 1000,
  );
});

/// The stages only the regions ahead of the selected one have. None, and
/// nothing is downloaded, while the user leaves out unreleased content.
final stagesAheadProvider =
    Provider.autoDispose<AsyncValue<StagesAhead>>((ref) {
  final names = ref.watch(stageZoneNamesProvider);
  if (!ref.watch(includeUnreleasedProvider)) {
    return AsyncData(StagesAhead(const PreviewData(), names));
  }
  return ref
      .watch(previewShardProvider(PreviewShard.stages))
      .whenData((data) => StagesAhead(data, names));
});

/// The game's names of the statuses an enemy can be immune to, and the
/// operators that apply each. Operators the region has not released are
/// listed only while the "include unreleased" preference is on.
final stageImmunityInfoOfProvider = FutureProvider.autoDispose
    .family<StageImmunityInfo, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final operatorService = ref.watch(operatorServiceProvider);
  final termNames = await ref.watch(stageServiceProvider).termNames(region);
  final operators =
      await operatorService.listOperators(OperatorQuery(region: region));
  return StageImmunityInfo.build(termNames, [
    for (final operator in operators)
      if (includeUnreleased || !operator.isUnreleased) operator,
  ]);
});

/// [stageImmunityInfoOfProvider] of the selected region.
final stageImmunityInfoProvider =
    ofSelectedRegionAutoDispose(stageImmunityInfoOfProvider);
