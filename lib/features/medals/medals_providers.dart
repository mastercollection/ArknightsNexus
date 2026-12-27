import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/medal_service.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import 'medals_catalog.dart';

/// The medal book of a region. Reloads after a sync, which may have seen a
/// newer pack.
final medalsDataOfProvider =
    FutureProvider.family<MedalsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(medalServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [medalsDataOfProvider] of the selected region.
final medalsDataProvider = ofSelectedRegion(medalsDataOfProvider);

/// What the pages show of [medalsDataProvider]: without the unreleased medals
/// while the user leaves out unreleased content.
final medalsCatalogProvider = Provider<AsyncValue<MedalsCatalog>>((ref) {
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  return ref.watch(medalsDataProvider).whenData(
        (data) => MedalsCatalog(
          data: data,
          includeUnreleased: includeUnreleased,
        ),
      );
});

/// The time the pages compare dates with; a test pins it.
final medalsClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// [medalsClockProvider] in seconds since 1970.
int medalsNow(DateTime Function() clock) =>
    clock().millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;

/// The search and the filters of the codex. They last for the session and
/// start over with another region, whose pages and texts differ.
final medalsFilterProvider = StateProvider<MedalsFilter>((ref) {
  ref.watch(regionProvider);
  return const MedalsFilter();
});
