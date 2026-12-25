import '../core/http/http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/pack_spec.dart';
import '../repositories/blob_store.dart';
import 'published_manifest_source.dart';

/// Loads data packs: feature data the site publishes per region next to the
/// snapshot (see [PackSpec]).
abstract interface class PackService {
  /// The pack's data for [region]. Throws [PackUnavailableFailure].
  Future<T> load<T>(RegionCode region, PackSpec<T> spec, {String shard = ''});

  /// Shard names the site publishes for this pack in the spec's format; empty
  /// when it publishes none or the manifest cannot be read.
  Future<List<String>> shards(RegionCode region, PackSpec<Object?> spec);
}

/// [PackService] over the published site, a [BlobStore] copy of what was
/// downloaded and a session cache of what was decoded.
class CachedPackService implements PackService {
  CachedPackService({
    required NexusHttpClient httpClient,
    required PublishedManifestSource manifest,
    required BlobStore store,
    required AppLogger logger,
    int maxSessionBytes = 16 * 1024 * 1024,
  });

  @override
  Future<T> load<T>(RegionCode region, PackSpec<T> spec, {String shard = ''}) {
    throw UnimplementedError();
  }

  @override
  Future<List<String>> shards(RegionCode region, PackSpec<Object?> spec) {
    throw UnimplementedError();
  }
}
