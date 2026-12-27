import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/rogue.dart';
import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../domain/packs/rogue_mechanics.dart';
import '../../services/rogue_service.dart';
import '../shared/app_prefs.dart';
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

/// [rogueGuideOfProvider] of the selected region: everything, for the pages
/// of one entry, which a link may open whatever the lists show.
final rogueGuideProvider = ofSelectedRegionFamily(rogueGuideOfProvider);

/// What the lists show of [rogueGuideProvider]: without the entries only a
/// region ahead has while the "include unreleased" preference is off.
final visibleRogueGuideProvider =
    Provider.family<AsyncValue<RogueGuide>, String>((ref, topicId) {
  final guide = ref.watch(rogueGuideProvider(topicId));
  return ref.watch(includeUnreleasedProvider)
      ? guide
      : guide.whenData((guide) => guide.released());
});

/// The encounters of a theme, by theme id; read by the pages that show them.
final rogueEventsOfProvider =
    FutureProvider.family<RogueEvents, (RegionCode, String)>((ref, key) {
  final (region, topicId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(rogueServiceProvider);
  return retriedOnReturn(ref, region, () => service.events(region, topicId));
});

/// [rogueEventsOfProvider] of the selected region, with everything.
final rogueEventsProvider = ofSelectedRegionFamily(rogueEventsOfProvider);

/// [visibleRogueGuideProvider] for the encounters.
final visibleRogueEventsProvider =
    Provider.family<AsyncValue<RogueEvents>, String>((ref, topicId) {
  final events = ref.watch(rogueEventsProvider(topicId));
  return ref.watch(includeUnreleasedProvider)
      ? events
      : events.whenData((events) => events.released());
});

/// The mechanics of a theme, by theme id; read by their tab alone.
final rogueMechanicsOfProvider =
    FutureProvider.family<RogueMechanics, (RegionCode, String)>((ref, key) {
  final (region, topicId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(rogueServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => service.mechanics(region, topicId),
  );
});

/// [rogueMechanicsOfProvider] of the selected region, with everything.
final rogueMechanicsProvider = ofSelectedRegionFamily(rogueMechanicsOfProvider);

/// [visibleRogueGuideProvider] for the mechanics.
final visibleRogueMechanicsProvider =
    Provider.family<AsyncValue<RogueMechanics>, String>((ref, topicId) {
  final mechanics = ref.watch(rogueMechanicsProvider(topicId));
  return ref.watch(includeUnreleasedProvider)
      ? mechanics
      : mechanics.whenData((mechanics) => mechanics.released());
});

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

final rogueMechanicFilterProvider =
    StateProvider.autoDispose.family<RogueMechanicFilter, String>(
  (ref, topicId) => const RogueMechanicFilter(),
);
