import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';

const _root = 'test/support/fixtures/packs/gacha';

/// The nine tables under `test/support/fixtures/packs/gacha/<region>`: those
/// of 2026-12 trimmed to 21 KR and 16 CN banners, the operators they name,
/// the ones who got a module on their opening days and the recruit-only ones.
/// The long choice lists are cut, and only the fields the pack reads are
/// left. The income tables have the newest mission and sign-in lists and the
/// Annihilation operations that raise the weekly limit. The events are the
/// twelve newest with stages both regions had.
Map<String, Map<String, Object?>> gachaFixtureTables(String region) => {
      for (final name in gachaPack.tables)
        name: jsonDecode(File('$_root/$region/$name').readAsStringSync())
            as Map<String, Object?>,
    };

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the pack for KR, with CN as the source unless
/// [withSource] is false.
PackInput gachaFixtureInput({
  bool withSource = true,
  Map<String, Map<String, Object?>>? tables,
  Map<String, Map<String, Object?>>? sourceTables,
}) {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: tables ?? gachaFixtureTables('kr'),
    sources: {
      if (withSource)
        RegionCode.cn: PackSource(
          version: _version,
          tables: sourceTables ?? gachaFixtureTables('cn'),
        ),
    },
  );
}

/// The pack of the fixture, through its own encoding as the app gets it.
GachaData gachaFixtureData({bool withSource = true}) {
  final data =
      gachaPack.normalize(gachaFixtureInput(withSource: withSource))['']!;
  return gachaPack.decode(
    jsonDecode(jsonEncode(gachaPack.encode(data))) as Map<String, Object?>,
  );
}
