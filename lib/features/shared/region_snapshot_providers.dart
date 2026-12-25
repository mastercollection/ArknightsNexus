import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/recruit_data.dart';
import '../../domain/region_reference.dart';
import '../../domain/region_snapshot.dart';
import '../../i18n/nexus_i18n.dart';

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
/// `ref.invalidate(regionSnapshotProvider)`, which is such a check.
final regionSnapshotProvider = FutureProvider<RegionSnapshot?>((ref) async {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  try {
    await ref.watch(regionReadinessProvider).ensure(region);
  } catch (_) {
    // Logged by RegionReadiness. It only throws when nothing usable is
    // cached, which the read below reports as null (and keeps; see above).
  }
  return ref.watch(regionCacheRepositoryProvider).readSnapshot(region);
});

/// Empty until the region has data.
final regionReferenceProvider = FutureProvider<RegionReference>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return snapshot?.reference ?? const RegionReference();
});

/// Empty until the region has data.
final recruitDataProvider = FutureProvider<RecruitData>((ref) async {
  final snapshot = await ref.watch(regionSnapshotProvider.future);
  return snapshot?.recruit ?? const RecruitData();
});
