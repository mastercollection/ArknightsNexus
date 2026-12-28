import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/level_ref.dart';
import '../../domain/packs/crisis_history.dart';
import '../../services/crisis_history_service.dart';
import '../shared/region_async.dart';

final crisisHistoryOfProvider =
    FutureProvider.family<CrisisHistoryData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(crisisHistoryServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [crisisHistoryOfProvider] of the selected region.
final crisisHistoryProvider = ofSelectedRegion(crisisHistoryOfProvider);

/// The season that gives the medal of this id, for the pages of the medals.
/// Null while the history is not loaded and for any other medal.
final contractSeasonOfMedalProvider = Provider.family<ContractSeason?, String>(
  (ref, medalId) => ref
      .watch(crisisHistoryProvider)
      .valueOrNull
      ?.seasons
      .where((season) => season.medals.any((medal) => medal.id == medalId))
      .firstOrNull,
);

/// The maps the region has a level of but no season names. They need the
/// level index, which is not published everywhere: the seasons do without.
final crisisLooseMapsOfProvider =
    FutureProvider.family<List<ContractMap>, RegionCode>((ref, region) {
  final service = ref.watch(crisisHistoryServiceProvider);
  final history = ref.watch(crisisHistoryOfProvider(region).future);
  return retriedOnReturn(
    ref,
    region,
    () async => service.mapsWithoutSeason(region, await history),
  );
});

/// [crisisLooseMapsOfProvider] of the selected region.
final crisisLooseMapsProvider = ofSelectedRegion(crisisLooseMapsOfProvider);

/// The level of [map], under the name of the [season] it is opened from:
/// it has none of its own.
LevelRef contractLevelRef(ContractMap map, {ContractSeason? season}) =>
    LevelRef(levelId: map.levelId, code: map.code, title: season?.name);
