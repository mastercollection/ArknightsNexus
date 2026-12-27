import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/story_cast_pack.dart';

const _root = 'test/support/fixtures/packs/story_cast';

/// The folder with the scripts of [region], KR or CN: a few lines of four
/// stories of 2026-12, each cut to its first words. `act13mini` has no
/// script, as in every region.
Directory storyCastScripts(RegionCode region) =>
    Directory('$_root/${region.value}/story');

/// The tables of KR or CN, trimmed to what the pack reads.
PackInput storyCastInput(RegionCode region, {ScriptDirectory? scripts}) =>
    PackInput(
      region: region,
      version: DataVersion.parse('VersionControl:68.2.0\n'),
      tables: {
        for (final name in storyCastPack.tables)
          name: jsonDecode(
            File('$_root/${region.value}/$name').readAsStringSync(),
          ) as Map<String, Object?>,
      },
      scripts: scripts ?? _Scripts(storyCastScripts(region)),
    );

final class _Scripts implements ScriptDirectory {
  const _Scripts(this.root);

  final Directory root;

  @override
  String? read(String path) {
    final file = File('${root.path}/$path.txt');
    return file.existsSync() ? file.readAsStringSync() : null;
  }
}

/// Scripts held in memory, by path.
final class MemoryScripts implements ScriptDirectory {
  const MemoryScripts([this.scripts = const {}]);

  final Map<String, String> scripts;

  @override
  String? read(String path) => scripts[path];
}
