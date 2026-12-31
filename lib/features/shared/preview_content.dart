import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/pack_spec.dart';
import '../../domain/packs/preview.dart';
import '../../services/normalizers/packs/preview_pack.dart';
import 'region_async.dart';

/// One shard ([PreviewShard]) of what the regions ahead have and the region
/// lacks.
///
/// Empty for a region nobody is ahead of and for one whose pack is not
/// published. Every other failure to load it is an error: the page can say
/// that something may be missing.
///
/// Not for a region's own lists and counts, and only to be shown while "include
/// unreleased content" is on (`includeUnreleasedProvider`).
final previewShardOfProvider = FutureProvider.autoDispose
    .family<PreviewData, (RegionCode, String)>((ref, key) async {
  final (region, shard) = key;
  if (aheadRegionsOf(region).isEmpty) {
    return const PreviewData();
  }
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => _published(() => service.load(region, previewPack, shard: shard)),
  );
});

/// [previewShardOfProvider] of the selected region, by the shard's name.
final previewShardProvider =
    ofSelectedRegionFamilyAutoDispose(previewShardOfProvider);

Future<PreviewData> _published(Future<PreviewData> Function() load) async {
  try {
    return await load();
  } on PackUnavailableFailure catch (failure) {
    if (failure.reason == PackUnavailableReason.notPublished) {
      return const PreviewData();
    }
    rethrow;
  }
}

/// The enemies the regions ahead already have, which say where each comes
/// from.
final previewEnemiesOfProvider =
    FutureProvider.autoDispose.family<PreviewData, RegionCode>(
  (ref, region) =>
      ref.watch(previewShardOfProvider((region, PreviewShard.enemies)).future),
);

/// [previewEnemiesOfProvider] of the selected region.
final previewEnemiesProvider =
    ofSelectedRegionAutoDispose(previewEnemiesOfProvider);

/// The names of the devices only the regions ahead have.
final previewDevicesOfProvider =
    FutureProvider.autoDispose.family<PreviewData, RegionCode>(
  (ref, region) =>
      ref.watch(previewShardOfProvider((region, PreviewShard.devices)).future),
);

/// [previewDevicesOfProvider] of the selected region.
final previewDevicesProvider =
    ofSelectedRegionAutoDispose(previewDevicesOfProvider);

/// What [entriesOf] takes from every source of [data], each with the region
/// it comes from, in the order of the sources. No entry is in two of them. An
/// item can be in the region's snapshot too: take that one
/// ([PreviewContent.items]).
List<(String source, T entry)> previewEntries<T>(
  PreviewData data,
  List<T> Function(PreviewContent content) entriesOf,
) =>
    [
      for (final MapEntry(key: source, value: content) in data.bySource.entries)
        for (final entry in entriesOf(content)) (source, entry),
    ];
