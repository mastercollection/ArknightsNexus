import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/arknights_data_source.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:path/path.dart' as p;

import 'pack_builder.dart';

/// A region's `gamedata/levels` folder on disk: what a pack with
/// `needsLevels` reads its level files from.
///
/// The folder is listed once, on first use. A level id is its file's path
/// below [root] in lower case without `.json`, whatever the case of the file
/// name is on disk.
class IoLevelDirectory implements VersionedLevelDirectory {
  IoLevelDirectory(this.root, {this.versionControl});

  /// The `levels` folder itself.
  final Directory root;

  /// The `VersionControl` of the checkout the folder is part of; null when
  /// it says none.
  @override
  final String? versionControl;

  /// The levels folder of [region] in a checkout of the upstream repository
  /// at [checkout] (`{checkout}/{region}/gamedata/levels`), with the data
  /// version of the `data_version.txt` checked out beside it. Null when the
  /// checkout has no such folder.
  static IoLevelDirectory? ofCheckout(Directory checkout, RegionCode region) {
    final gamedata = p.join(checkout.path, region.value, 'gamedata');
    final root = Directory(p.join(gamedata, 'levels'));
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
    return IoLevelDirectory(root, versionControl: versionControl);
  }

  /// Level id to file, in the order of the ids.
  late final Map<String, File> _files = _list();

  Map<String, File> _list() {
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
      if (relative.endsWith(_extension)) {
        files[relative.substring(0, relative.length - _extension.length)] =
            entity;
      }
    }
    return {for (final id in files.keys.toList()..sort()) id: files[id]!};
  }

  static const _extension = '.json';

  @override
  Iterable<String> levelIds([String folder = '']) {
    final normalized = folder
        .toLowerCase()
        .split('/')
        .where((part) => part.isNotEmpty)
        .join('/');
    if (normalized.isEmpty) {
      return _files.keys;
    }
    return _files.keys.where((id) => id.startsWith('$normalized/'));
  }

  /// The decoded level file; null when it is absent or is not a JSON object.
  ///
  /// Throws a [FormatException] for a file that is not JSON at all: a
  /// checkout cut short must fail the pack, not thin it out.
  @override
  Map<String, Object?>? read(String levelId) {
    final file = _files[levelId.toLowerCase()];
    if (file == null) {
      return null;
    }
    final Object? json;
    try {
      json = jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      throw FormatException('$levelId is not JSON: ${error.message}');
    }
    return json is Map<String, Object?> ? json : null;
  }
}
