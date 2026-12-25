import 'dart:io';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';

/// What happened to one pack of one region during a build.
enum PackBuildOutcome {
  /// Built from the upstream tables.
  generated,

  /// Copied from the previous site: same spec versions and same upstream
  /// versions of the region and of the pack's source regions.
  reused,

  /// Generation failed; the previous site's copy was kept instead.
  keptPrevious,

  /// Not built because the builder has no level files for the region.
  skipped,

  /// Generation failed and there was no previous copy in the spec's format.
  failed,
}

class PackBuildReport {
  const PackBuildReport({
    required this.region,
    required this.packId,
    required this.outcome,
    this.entry,
    this.message,
  });

  final RegionCode region;
  final String packId;
  final PackBuildOutcome outcome;

  /// The manifest entry; null when the pack is not published for the region.
  final PublishedPack? entry;
  final String? message;
}

/// Builds the data packs of the published `data/` directory, one region at
/// a time.
class PackBuilder {
  PackBuilder({
    required NexusHttpClient httpClient,
    required Directory outDir,
    required List<PackSpec<Object?>> specs,
    void Function(String line)? log,
    LevelDirectory? Function(RegionCode region)? levels,
  });

  /// Builds or reuses every enabled spec for [region]. Never throws.
  /// [tableBodies] are tables the caller already downloaded for the region
  /// (file name to JSON text).
  Future<List<PackBuildReport>> buildRegion(
    RegionCode region, {
    required Future<DataVersion> Function(RegionCode region) versionOf,
    Map<String, PublishedPack> previous = const {},
    Uri? previousBaseUri,
    Map<String, String> tableBodies = const {},
  }) {
    throw UnimplementedError();
  }
}
