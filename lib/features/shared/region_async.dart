import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../i18n/nexus_i18n.dart';

/// What [load] gives, asked for again the next time [region] is selected
/// after it failed or gave null. The entry of a region stays while another
/// one is selected, so without this a failure would still be there when the
/// user comes back.
///
/// For the loaders that download something; what is computed from their
/// entries follows them.
Future<T> retriedOnReturn<T>(
  Ref ref,
  RegionCode region,
  Future<T> Function() load,
) async {
  var empty = false;
  ref.listen(regionProvider, (_, selected) {
    if (empty && selected == region) {
      ref.invalidateSelf();
    }
  });
  try {
    final value = await load();
    empty = value == null;
    return value;
  } catch (_) {
    empty = true;
    rethrow;
  }
}

/// The state of the selected region's entry of [entries].
///
/// Data that is loaded per region is a family by region (`eventsDataOfProvider`)
/// with this next to it (`eventsDataProvider`), which the pages watch. A
/// `FutureProvider` that watched `regionProvider` itself would keep the
/// region before as its value while the new one loads, and for good when
/// that one cannot be loaded; here another region's value never appears.
/// The value of the same region is still kept while it loads again after a
/// sync.
///
/// Also for whatever is computed from such data: a loader takes the region
/// from its argument, never from `regionProvider`, and awaits the entries of
/// that region (`eventsDataOfProvider(region).future`).
///
/// To load again (a retry, changed counts), invalidate the family.
/// Invalidating the provider made here does nothing.
Provider<AsyncValue<T>> ofSelectedRegion<T>(
  FutureProviderFamily<T, RegionCode> entries,
) =>
    Provider((ref) => ref.watch(entries(ref.watch(regionProvider))));

/// [ofSelectedRegion] of a family whose entries go when nothing watches
/// them.
AutoDisposeProvider<AsyncValue<T>> ofSelectedRegionAutoDispose<T>(
  AutoDisposeFutureProviderFamily<T, RegionCode> entries,
) =>
    Provider.autoDispose(
        (ref) => ref.watch(entries(ref.watch(regionProvider))));

/// [ofSelectedRegion] of data that has an argument besides the region.
ProviderFamily<AsyncValue<T>, A> ofSelectedRegionFamily<T, A>(
  FutureProviderFamily<T, (RegionCode, A)> entries,
) =>
    Provider.family(
      (ref, arg) => ref.watch(entries((ref.watch(regionProvider), arg))),
    );

/// [ofSelectedRegionFamily] of a family whose entries go when nothing
/// watches them.
AutoDisposeProviderFamily<AsyncValue<T>, A>
    ofSelectedRegionFamilyAutoDispose<T, A>(
  AutoDisposeFutureProviderFamily<T, (RegionCode, A)> entries,
) =>
        Provider.autoDispose.family(
          (ref, arg) => ref.watch(entries((ref.watch(regionProvider), arg))),
        );

extension RegionAsyncValue<T> on AsyncValue<T> {
  /// This, but loading while a load runs and there is nothing to show
  /// meanwhile: after a failure or without data, a retry then shows that it
  /// works. A value stays while it loads again.
  AsyncValue<T> get orLoading =>
      isLoading && (hasError || valueOrNull == null) ? AsyncLoading<T>() : this;
}
