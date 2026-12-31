import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/recruit_data.dart';
import '../../domain/region_reference.dart';
import '../../domain/region_snapshot.dart';
import 'region_async.dart';

/// The selected region's cached snapshot after the session's readiness
/// check; null when the region has no data. Reloads when the region or
/// `dataRevisionProvider` changes.
///
/// For the blocks no service exposes (recruitment, reference names, enemies,
/// stages). The repository keeps the decoded snapshot in memory, so reading
/// it here next to the services costs no second parse.
///
/// A null is kept like any result, and nothing retries by itself: without a
/// cache a check is a whole download. After a check that failed (a first
/// start offline) the null goes when a later check of the region goes
/// through, whoever asked for it: `regionReadinessProvider` then bumps the
/// revision, which reloads this provider, the two below and everything else
/// that reads the region's data. The retry of an empty state is
/// `ref.invalidate(regionSnapshotOfProvider)`, which is such a check.
final regionSnapshotOfProvider =
    FutureProvider.family<RegionSnapshot?, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final readiness = ref.watch(regionReadinessProvider);
  final cache = ref.watch(regionCacheRepositoryProvider);
  return retriedOnReturn(ref, region, () async {
    try {
      await readiness.ensure(region);
    } catch (_) {
      // Logged by RegionReadiness. It only throws when nothing usable is
      // cached, which the read below reports as null (and keeps; see above).
    }
    return cache.readSnapshot(region);
  });
});

/// [regionSnapshotOfProvider] of the selected region.
final regionSnapshotProvider = ofSelectedRegion(regionSnapshotOfProvider);

/// Empty until the region has data.
final regionReferenceOfProvider =
    FutureProvider.family<RegionReference, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot?.reference ?? const RegionReference();
});

/// [regionReferenceOfProvider] of the selected region.
final regionReferenceProvider = ofSelectedRegion(regionReferenceOfProvider);

/// Empty until the region has data.
final recruitDataOfProvider =
    FutureProvider.family<RecruitData, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot?.recruit ?? const RecruitData();
});

/// [recruitDataOfProvider] of the selected region.
final recruitDataProvider = ofSelectedRegion(recruitDataOfProvider);
