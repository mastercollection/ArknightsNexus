import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/tower.dart';
import 'package:arknight_nexus/services/normalizers/packs/tower_pack.dart';

const _root = 'test/support/fixtures/packs/tower';

/// The tables under `test/support/fixtures/packs/tower/<region>`, trimmed
/// from those of 2026-12 to the fields the pack reads. KR: one training
/// ground, three areas (`tower_n_05`, `_09`, `_11`), seasons 1, 3 and 11 with
/// three missions each, and the medals of `tower_n_01`, which the table no
/// longer has. CN: `tower_n_09` and `tower_n_21`, which KR lacks, and seasons
/// 11 and 12.
Map<String, Map<String, Object?>> towerFixtureTables(String region) {
  final directory = Directory('$_root/$region');
  return {
    for (final file in directory.listSync().whereType<File>())
      if (file.path.endsWith('.json'))
        file.uri.pathSegments.last:
            jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };
}

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the pack for KR, with CN as the region ahead
/// unless [withSource] is false.
PackInput towerFixtureInput({bool withSource = true}) {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: towerFixtureTables('kr'),
    sources: {
      if (withSource)
        RegionCode.cn: PackSource(
          version: _version,
          tables: towerFixtureTables('cn'),
        ),
    },
  );
}

/// The `tower` pack of the fixture, through its own encoding as the app gets
/// it.
TowerData towerFixtureData({bool withSource = true}) {
  final data =
      towerPack.normalize(towerFixtureInput(withSource: withSource))['']!;
  return towerPack.decode(
    jsonDecode(jsonEncode(towerPack.encode(data))) as Map<String, Object?>,
  );
}
