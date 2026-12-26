import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/rogue.dart';
import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rogue_service.dart';
import 'rogue_filter.dart';

/// The selected region's themes. Like the other two, reloads with the region
/// and after a sync, which may have seen a newer pack.
final rogueIndexProvider = FutureProvider<RogueIndex>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(rogueServiceProvider).index(region);
});

/// The guide of a theme, by theme id.
final rogueGuideProvider =
    FutureProvider.family<RogueGuide, String>((ref, topicId) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(rogueServiceProvider).guide(region, topicId);
});

/// The encounters of a theme, by theme id; read by the pages that show them.
final rogueEventsProvider =
    FutureProvider.family<RogueEvents, String>((ref, topicId) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(rogueServiceProvider).events(region, topicId);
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
