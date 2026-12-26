import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../events/events_providers.dart';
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
    // While another region loads, the value is still the old region's.
    events: events.isReloading ? null : events.valueOrNull,
    nowSeconds: now.millisecondsSinceEpoch ~/ 1000,
  );
});
