import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/voice.dart';
import 'package:arknight_nexus/services/normalizers/packs/voice_pack.dart';

const _root = 'test/support/fixtures/packs/voice';

/// The operator only the CN tables have.
const voiceUnreleasedId = 'char_4241_renatu';

/// The tables under [_root]: the KR tables of 2026-12 trimmed to a few
/// lines per set of seven operators, and the CN ones trimmed to an operator KR
/// has and one it lacks.
Map<String, Map<String, Object?>> voiceFixtureTables(String region) {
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

/// What the generator hands the voice pack for KR, with CN as the region
/// ahead.
PackInput voiceFixtureInput() {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: voiceFixtureTables('kr'),
    sources: {
      RegionCode.cn: PackSource(
        version: _version,
        tables: voiceFixtureTables('cn'),
      ),
    },
  );
}

/// The KR shards by name.
Map<String, OperatorVoiceShard> voiceFixtureShards() =>
    voicePack.normalize(voiceFixtureInput());
