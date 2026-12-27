import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/medals.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/medals_pack.dart';

const _root = 'test/support/fixtures/packs/medals';

/// The tables under `test/support/fixtures/packs/medals/<region>`: those of
/// 2026-12 trimmed to a few medals of every page, some sets and the events
/// that give them.
///
/// KR has the set of `act43side` whole, with its advanced medals and its
/// rerun, a set of a contract season without an event, and medals with event
/// names in angle brackets. CN divides the book otherwise and has the sets of
/// `act55side` and `act56side` that KR lacks. EN has the texts with `<i>`.
Map<String, Map<String, Object?>> medalsFixtureTables(RegionCode region) => {
      for (final name in medalsPack.tables)
        name: jsonDecode(
          File('$_root/${region.value}/$name').readAsStringSync(),
        ) as Map<String, Object?>,
    };

PackInput medalsInput(
  Map<String, Map<String, Object?>> tables, {
  RegionCode region = RegionCode.kr,
  Map<RegionCode, Map<String, Map<String, Object?>>> sources = const {},
}) {
  final version = DataVersion.parse('VersionControl:53.2.0\n');
  return PackInput(
    region: region,
    version: version,
    tables: tables,
    sources: {
      for (final MapEntry(:key, :value) in sources.entries)
        key: PackSource(version: version, tables: value),
    },
  );
}

/// The pack of the fixture, through its own encoding as the app gets it. KR
/// has CN ahead of it.
MedalsData medalsFixtureData([RegionCode region = RegionCode.kr]) {
  final data = medalsPack.normalize(
    medalsInput(
      medalsFixtureTables(region),
      region: region,
      sources: {
        if (region == RegionCode.kr)
          RegionCode.cn: medalsFixtureTables(RegionCode.cn),
      },
    ),
  )['']!;
  return medalsPack.decode(
    jsonDecode(jsonEncode(medalsPack.encode(data))) as Map<String, Object?>,
  );
}
