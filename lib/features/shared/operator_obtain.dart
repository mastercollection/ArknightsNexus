import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_service.dart';

/// The selected region's banners. Reloads with the region and after a sync,
/// which may have seen a newer pack.
final gachaDataProvider = FutureProvider<GachaData>((ref) {
  final region = ref.watch(regionProvider);
  ref.watch(dataRevisionProvider);
  return ref.watch(gachaServiceProvider).load(region);
});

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
  final data = ref.watch(gachaDataProvider);
  // While a changed region loads, the value is still the last region's.
  final pack = data.isLoading ? null : data.valueOrNull;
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
