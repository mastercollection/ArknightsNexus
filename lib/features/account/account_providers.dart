import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../services/operator_service.dart';
import '../shared/app_prefs.dart';
import '../shared/operator_obtain.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'depot.dart';
import 'roster.dart';
import 'stat_tile.dart';

/// The imported account's operators next to the region's; null without an
/// account or without data of the region.
final accountRosterOfProvider =
    FutureProvider.autoDispose.family<Roster?, RegionCode>((ref, region) async {
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final account = await ref.watch(accountProfileProvider.future);
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return account == null || snapshot == null
      ? null
      : Roster.of(
          snapshot.operators,
          account.operators,
          includeUnreleased: includeUnreleased,
        );
});

/// [accountRosterOfProvider] of the selected region.
final accountRosterProvider =
    ofSelectedRegionAutoDispose(accountRosterOfProvider);

/// The region's operators as the operator list gets them.
final _operatorListProvider = FutureProvider.autoDispose
    .family<List<OperatorSummary>, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  return ref
      .watch(operatorServiceProvider)
      .listOperators(OperatorQuery(region: region));
});

/// Null without an account or without data of the region.
final statTileMatcherOfProvider = FutureProvider.autoDispose
    .family<StatTileMatcher?, RegionCode>((ref, region) async {
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  final obtain = ref.watch(operatorObtainFlagsProvider);
  final roster = await ref.watch(accountRosterOfProvider(region).future);
  final operators = await ref.watch(_operatorListProvider(region).future);
  return roster == null
      ? null
      : StatTileMatcher(
          roster: roster,
          operators: operators,
          obtain: obtain,
          includeUnreleased: includeUnreleased,
        );
});

/// [statTileMatcherOfProvider] of the selected region.
final statTileMatcherProvider =
    ofSelectedRegionAutoDispose(statTileMatcherOfProvider);

/// The stored item amounts: the account's depot and what was typed in since.
///
/// The item pages change them without bumping a revision, so whoever comes
/// back from one invalidates this.
final storedItemCountsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  ref.watch(dataRevisionProvider);
  return (await ref.watch(userDataRepositoryProvider).read()).itemCounts;
});

/// Null without data of the region.
final depotOfProvider =
    FutureProvider.autoDispose.family<Depot?, RegionCode>((ref, region) async {
  final counts = await ref.watch(storedItemCountsProvider.future);
  final account = await ref.watch(accountProfileProvider.future);
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot == null
      ? null
      : Depot.of(snapshot.items, counts, profile: account);
});

/// [depotOfProvider] of the selected region.
final depotProvider = ofSelectedRegionAutoDispose(depotOfProvider);
