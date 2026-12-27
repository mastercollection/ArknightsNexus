import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/search_data.dart';
import '../../../services/normalizers/packs/search_index_pack.dart';
import '../../shared/region_async.dart';

/// What the search finds in the tools with packs of their own, from the one
/// pack made for it; null for a site that does not publish it (yet).
final searchDataOfProvider =
    FutureProvider.family<SearchData?, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final packs = ref.watch(packServiceProvider);
  return retriedOnReturn(ref, region, () async {
    try {
      return await packs.load(region, searchIndexPack);
    } on PackUnavailableFailure catch (failure) {
      if (failure.reason == PackUnavailableReason.network) {
        rethrow;
      }
      return null;
    }
  });
});

/// The part [select] picks of the pack of [region]; null when the tool's own
/// packs have to be asked, also while the pack cannot be downloaded: those
/// may be stored on the device.
Future<T?> packedSearchPart<T extends Object>(
  Ref ref,
  RegionCode region,
  T? Function(SearchData data) select,
) async {
  try {
    final data = await ref.watch(searchDataOfProvider(region).future);
    return data == null ? null : select(data);
  } on PackUnavailableFailure {
    return null;
  }
}

/// `SearchSource.loads` of a source that takes [select] from the pack and
/// asks for [own] without it. Of the pack itself nobody has to know while
/// they are there in its place; when one of them fails, both are asked again.
Iterable<FutureProvider<Object?>> packedSearchLoads(
  WidgetRef ref,
  RegionCode region,
  Object? Function(SearchData data) select,
  Iterable<FutureProvider<Object?>> Function() own,
) {
  final pack = searchDataOfProvider(region);
  final state = ref.exists(pack) ? ref.watch(pack) : null;
  if (state?.valueOrNull case final data? when select(data) != null) {
    return const [];
  }
  final loads = [...own()];
  return [
    ...loads,
    if (state != null &&
        state.hasError &&
        loads.any((load) => ref.exists(load) && ref.watch(load).hasError))
      pack,
  ];
}
