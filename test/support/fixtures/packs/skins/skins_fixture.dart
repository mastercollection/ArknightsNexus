import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';

const _root = 'test/support/fixtures/packs/skins';

/// The tables under `test/support/fixtures/packs/skins/<region>`: the KR and
/// CN tables of 2026-12 trimmed to the outfits of Amiya, Dusk and Skyfire
/// and a few others, one token and one device, and the sales of those
/// outfits, with only the fields the packs read.
Map<String, Map<String, Object?>> skinsFixtureTables(String region) {
  final directory = Directory('$_root/$region');
  return {
    for (final file in directory.listSync().whereType<File>())
      if (file.path.endsWith('.json'))
        file.uri.pathSegments.last:
            jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };
}

final skinsFixtureVersion = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the outfit packs for KR, with CN as the region
/// ahead unless [withSource] is false.
PackInput skinsFixtureInput({bool withSource = true}) {
  return PackInput(
    region: RegionCode.kr,
    version: skinsFixtureVersion,
    tables: skinsFixtureTables('kr'),
    sources: {
      if (withSource)
        RegionCode.cn: PackSource(
          version: skinsFixtureVersion,
          tables: skinsFixtureTables('cn'),
        ),
    },
  );
}

/// The `skins` pack of the fixture, through its own encoding as the app gets
/// it.
SkinsData skinsFixtureData({bool withSource = true}) {
  final data =
      skinsPack.normalize(skinsFixtureInput(withSource: withSource))['']!;
  return skinsPack.decode(_throughJson(skinsPack.encode(data)));
}

/// The `skins_text` pack of the fixture.
SkinTextsData skinTextsFixtureData() {
  final data = skinsTextPack.normalize(skinsFixtureInput())['']!;
  return skinsTextPack.decode(_throughJson(skinsTextPack.encode(data)));
}

Map<String, Object?> _throughJson(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;
