import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/archive.dart';
import 'package:arknight_nexus/services/normalizers/packs/archive_pack.dart';

const _root = 'test/support/fixtures/packs/archive';

/// The operator only the CN tables have.
const archiveUnreleasedId = 'char_4241_renatu';

/// The tables under [_root]: the KR tables of 2026-12 trimmed to nine
/// operators and one other character, with only the first paragraph of the long
/// texts, and the CN ones trimmed to an operator KR has and one it lacks.
Map<String, Map<String, Object?>> archiveFixtureTables(String region) {
  return {
    for (final file in Directory('$_root/$region').listSync().whereType<File>())
      file.uri.pathSegments.last:
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };
}

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the archive pack for KR, with CN as the region
/// ahead.
PackInput archiveFixtureInput() {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: archiveFixtureTables('kr'),
    sources: {
      RegionCode.cn: PackSource(
        version: _version,
        tables: archiveFixtureTables('cn'),
      ),
    },
  );
}

/// The KR shards by name.
Map<String, OperatorArchiveShard> archiveFixtureShards() =>
    archivePack.normalize(archiveFixtureInput());
