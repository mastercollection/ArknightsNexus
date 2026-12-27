/// The level files side of a build: which regions need a checkout of their
/// `gamedata/levels` folder, and how the builder reads one.
///
/// The level index (`level_index_pack.dart`) reads every level file of a
/// region, some 300 MB in 3,500 files. Like any pack it is copied from the
/// published site while its upstream version is unchanged, and only a
/// region whose copy cannot be reused needs its level files. So the
/// workflow asks first ([levelRegionsToCheckOut]), checks out the folders of
/// just those regions, and hands the checkout to the build
/// ([levelDirectoriesIn]).
library;

import 'dart:io';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';

import 'checkout_regions.dart';
import 'io_level_directory.dart';

/// The regions of [regions] for which a build would read level files; see
/// [regionsToCheckOut].
Future<List<RegionCode>> levelRegionsToCheckOut({
  required NexusHttpClient httpClient,
  required List<RegionCode> regions,
  required List<PackSpec<Object?>> specs,
  Uri? previousManifestUri,
  void Function(String line)? log,
}) {
  return regionsToCheckOut(
    files: 'level files',
    httpClient: httpClient,
    regions: regions,
    specs: specs.where((spec) => spec.needsLevels),
    previousManifestUri: previousManifestUri,
    log: log,
  );
}

/// The `levels` argument of a build over [checkout], a (sparse) checkout of
/// the upstream repository: each region's `gamedata/levels` folder when the
/// checkout has it, else null, which skips the region's level packs.
LevelDirectory? Function(RegionCode region) levelDirectoriesIn(
  Directory checkout,
) {
  final directories = <RegionCode, IoLevelDirectory?>{};
  return (region) => directories.putIfAbsent(
        region,
        () => IoLevelDirectory.ofCheckout(checkout, region),
      );
}
