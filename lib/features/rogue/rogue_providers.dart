import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/rogue.dart';
import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../services/rogue_service.dart';
import '../shared/region_async.dart';
import 'rogue_filter.dart';

/// The selected region's themes. Like the other two, reloads with the region
/// and after a sync, which may have seen a newer pack.
final rogueIndexOfProvider =
    FutureProvider.family<RogueIndex, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(rogueServiceProvider);
  return retriedOnReturn(ref, region, () => service.index(region));
});

/// [rogueIndexOfProvider] of the selected region.
final rogueIndexProvider = ofSelectedRegion(rogueIndexOfProvider);

/// The guide of a theme, by theme id.
final rogueGuideOfProvider =
    FutureProvider.family<RogueGuide, (RegionCode, String)>((ref, key) {
  final (region, topicId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(rogueServiceProvider);
  return retriedOnReturn(ref, region, () => service.guide(region, topicId));
});

/// [rogueGuideOfProvider] of the selected region.
final rogueGuideProvider = ofSelectedRegionFamily(rogueGuideOfProvider);

/// The encounters of a theme, by theme id; read by the pages that show them.
final rogueEventsOfProvider =
    FutureProvider.family<RogueEvents, (RegionCode, String)>((ref, key) {
  final (region, topicId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(rogueServiceProvider);
  return retriedOnReturn(ref, region, () => service.events(region, topicId));
});

/// [rogueEventsOfProvider] of the selected region.
final rogueEventsProvider = ofSelectedRegionFamily(rogueEventsOfProvider);

/// The filters of a theme's page, by theme id. The page watches them, so
/// they last across its tabs and go with the page.
final rogueRelicFilterProvider =
    StateProvider.autoDispose.family<RogueRelicFilter, String>(
  (ref, topicId) => const RogueRelicFilter(),
);

final rogueEventFilterProvider =
    StateProvider.autoDispose.family<RogueEventFilter, String>(
  (ref, topicId) => const RogueEventFilter(),
);
