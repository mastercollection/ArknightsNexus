import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/arknights_data_source.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:path/path.dart' as p;

import 'pack_builder.dart';

/// The regions of [regions] for which a build would read [files] (what the
/// log calls them: `level files`): those whose copy of one of [specs], the
/// packs that need these files, in the previous manifest is not what the
/// build would write (see [PackBuilder.isCurrent]). Without a readable
/// previous manifest that is every region. A disabled spec needs nothing.
///
/// A region whose data version cannot be read is left out: its packs fail
/// before any of the files is opened.
Future<List<RegionCode>> regionsToCheckOut({
  required String files,
  required NexusHttpClient httpClient,
  required List<RegionCode> regions,
  required Iterable<PackSpec<Object?>> specs,
  Uri? previousManifestUri,
  void Function(String line)? log,
}) async {
  final report = log ?? stderr.writeln;
  final enabled = [
    for (final spec in specs)
      if (spec.enabled) spec,
  ];
  if (enabled.isEmpty) {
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
          'every region needs its $files');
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
      for (final spec in enabled) {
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
          report('${region.value}: ${spec.id} is not current; $files needed');
          needed.add(region);
          break;
        }
      }
    } catch (error) {
      report('${region.value}: data version unavailable ($error); no $files');
    }
  }
  return needed;
}

/// The [folder] (`levels`, `story`) of [region] in [checkout], a (sparse)
/// checkout of the upstream repository: `{checkout}/{region}/gamedata/`
/// followed by its name. Null when the checkout has no such folder.
///
/// `versionControl` is that of the `data_version.txt` checked out beside it;
/// null when it says none.
({Directory root, String? versionControl})? gamedataFolderIn(
  Directory checkout,
  RegionCode region,
  String folder,
) {
  final gamedata = p.join(checkout.path, region.value, 'gamedata');
  final root = Directory(p.join(gamedata, folder));
  if (!root.existsSync()) {
    return null;
  }
  final versionFile = File(
    p.joinAll([
      gamedata,
      ...ArknightsDataSource.tablePath(ArknightsDataSource.dataVersionFile)
          .split('/'),
    ]),
  );
  String? versionControl;
  if (versionFile.existsSync()) {
    try {
      versionControl =
          DataVersion.parse(versionFile.readAsStringSync()).versionControl;
    } catch (_) {
      // A version file nobody can read says nothing.
    }
  }
  return (root: root, versionControl: versionControl);
}

/// The files below [root] whose names end in [extension], by their path in
/// lower case and '/'-separated without it, sorted by that path. Empty when
/// there is no such folder.
Map<String, File> filesBelow(Directory root, String extension) {
  final files = <String, File>{};
  if (!root.existsSync()) {
    return files;
  }
  for (final entity in root.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) {
      continue;
    }
    final relative = p
        .split(p.relative(entity.path, from: root.path))
        .join('/')
        .toLowerCase();
    if (relative.endsWith(extension)) {
      files[relative.substring(0, relative.length - extension.length)] = entity;
    }
  }
  return {for (final id in files.keys.toList()..sort()) id: files[id]!};
}
