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

import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';

import 'io_level_directory.dart';
import 'pack_builder.dart';

/// The regions of [regions] for which a build would read level files: those
/// with an enabled pack of [specs] that needs them and whose copy in the
/// previous manifest is not what the build would write (see
/// [PackBuilder.isCurrent]). Without a readable previous manifest that is
/// every region.
///
/// A region whose data version cannot be read is left out: its packs fail
/// before any level file is opened.
Future<List<RegionCode>> levelRegionsToCheckOut({
  required NexusHttpClient httpClient,
  required List<RegionCode> regions,
  required List<PackSpec<Object?>> specs,
  Uri? previousManifestUri,
  void Function(String line)? log,
}) async {
  final report = log ?? stderr.writeln;
  final levelSpecs = [
    for (final spec in specs)
      if (spec.enabled && spec.needsLevels) spec,
  ];
  if (levelSpecs.isEmpty) {
    return const [];
  }

  PublishedManifest? previous;
  if (previousManifestUri != null) {
    try {
      previous = PublishedManifest.fromJson(
        jsonDecode(await httpClient.getText(previousManifestUri))
            as Map<String, Object?>,
      );
    } catch (error) {
      report('No usable previous manifest at $previousManifestUri ($error); '
          'every region needs its level files');
    }
  }

  final versions = <RegionCode, Future<String>>{};
  Future<String> versionOf(RegionCode region) => versions.putIfAbsent(
        region,
        () async => DataVersion.parse(
          await httpClient.getText(region.descriptor.dataVersionUri),
        ).versionControl,
      );

  final needed = <RegionCode>[];
  for (final region in regions) {
    try {
      final versionControl = await versionOf(region);
      for (final spec in levelSpecs) {
        final current = PackBuilder.isCurrent(
          region,
          spec,
          previous?.packs[region]?[spec.id],
          versionControl: versionControl,
          sourceVersions: {
            for (final source in spec.sourceRegions(region))
              source.value: await versionOf(source),
          },
        );
        if (!current) {
          report('${region.value}: ${spec.id} is not current; '
              'level files needed');
          needed.add(region);
          break;
        }
      }
    } catch (error) {
      report('${region.value}: data version unavailable ($error); '
          'no level files');
    }
  }
  return needed;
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
