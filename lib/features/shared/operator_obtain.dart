import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/gacha.dart';
import '../../services/gacha_service.dart';
import 'region_async.dart';

/// The selected region's banners. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final gachaDataOfProvider =
    FutureProvider.family<GachaData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(gachaServiceProvider);
  return retriedOnReturn(ref, region, () => service.load(region));
});

/// [gachaDataOfProvider] of the selected region.
final gachaDataProvider = ofSelectedRegion(gachaDataOfProvider);

/// What the headhunting data says about how operators are obtained.
class OperatorObtainFlags {
  const OperatorObtainFlags({
    this.recruitOnly = const {},
    this.limited = const {},
  });

  /// Operators only public recruitment gives.
  final Set<String> recruitOnly;

  /// Operators that only limited or collaboration banners give.
  final Set<String> limited;
}

/// Empty while the pack is loading or not available.
final operatorObtainFlagsProvider = Provider<OperatorObtainFlags>((ref) {
  final pack = ref.watch(gachaDataProvider).valueOrNull;
  return pack == null
      ? const OperatorObtainFlags()
      : OperatorObtainFlags(
          recruitOnly: pack.recruitOnlyIds,
          limited: pack.limitedIds,
        );
});

/// Whether [operatorObtainFlagsProvider] is empty only because the pack is
/// still loading: a filter that needs it waits instead of being dropped.
final operatorObtainPendingProvider = Provider<bool>(
  (ref) => ref.watch(gachaDataProvider).isLoading,
);
