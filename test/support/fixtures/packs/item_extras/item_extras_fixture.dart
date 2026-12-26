import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/item_extras.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/item_extras_pack.dart';

const _root = 'test/support/fixtures/packs/item_extras';

Map<String, Object?> _table(String name) =>
    jsonDecode(File('$_root/kr/$name').readAsStringSync())
        as Map<String, Object?>;

/// What the generator hands the pack for KR: the tables of 2026-12 trimmed
/// to some thirty items and the fields the pack reads, with a guitar set of
/// three pieces (the real one has 21).
PackInput itemExtrasFixtureInput() {
  return PackInput(
    region: RegionCode.kr,
    version: DataVersion.parse(
      'Stream://torappu-data/v068/rel68.0\n'
      'Change:100033 on 2026/12/09\n'
      'VersionControl:68.2.0\n',
    ),
    tables: {
      for (final name in itemExtrasPack.tables) name: _table(name),
    },
  );
}

/// The pack of the fixture, through its own encoding as the app gets it.
ItemExtras itemExtrasFixtureData() {
  final data = itemExtrasPack.normalize(itemExtrasFixtureInput())['']!;
  return itemExtrasPack.decode(
    jsonDecode(jsonEncode(itemExtrasPack.encode(data))) as Map<String, Object?>,
  );
}
