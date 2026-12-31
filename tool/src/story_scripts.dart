/// The story scripts side of a build: which regions need a checkout of their
/// `gamedata/story` folder, and how the builder reads one.
///
/// The cast of the stories (`story_cast_pack.dart`) reads every script of a
/// region, some 2,000 files of 60 to 76 MB in a folder of 3,500. It works as
/// with the level files (`level_index_builder.dart`): the workflow asks which
/// regions need them ([scriptRegionsToCheckOut]), checks out the folders of
/// just those, and hands the checkout to the build ([scriptDirectoriesIn]).
library;

import 'dart:io';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';

import 'checkout_regions.dart';
import 'pack_builder.dart';

/// The regions of [regions] for which a build would read story scripts; see
/// [regionsToCheckOut].
Future<List<RegionCode>> scriptRegionsToCheckOut({
  required NexusHttpClient httpClient,
  required List<RegionCode> regions,
  required List<PackSpec<Object?>> specs,
  Uri? previousManifestUri,
  void Function(String line)? log,
}) {
  return regionsToCheckOut(
    files: 'story scripts',
    httpClient: httpClient,
    regions: regions,
    specs: specs.where((spec) => spec.needsScripts),
    previousManifestUri: previousManifestUri,
    log: log,
  );
}

/// The `scripts` argument of a build over [checkout], a (sparse) checkout of
/// the upstream repository: each region's `gamedata/story` folder when the
/// checkout has it, else null, which skips the region's packs that need it.
ScriptDirectory? Function(RegionCode region) scriptDirectoriesIn(
  Directory checkout,
) {
  final directories = <RegionCode, IoScriptDirectory?>{};
  return (region) => directories.putIfAbsent(
        region,
        () => switch (gamedataFolderIn(checkout, region, 'story')) {
          (:final root, :final versionControl) =>
            IoScriptDirectory(root, versionControl: versionControl),
          null => null,
        },
      );
}

/// A region's `gamedata/story` folder on disk. It is listed once, on first
/// use; the tables may write a path in another case than its file has.
class IoScriptDirectory implements VersionedScriptDirectory {
  IoScriptDirectory(this.root, {this.versionControl});

  /// The `story` folder itself.
  final Directory root;

  @override
  final String? versionControl;

  late final Map<String, File> _files = filesBelow(root, '.txt');

  /// The text of the script; null when there is none.
  ///
  /// Throws a [FileSystemException] for a file that is not UTF-8: it must
  /// fail the pack, not thin it out.
  @override
  String? read(String path) => _files[path.toLowerCase()]?.readAsStringSync();
}
