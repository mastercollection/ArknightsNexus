import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';

const _root = 'test/support/fixtures/packs/stories';

/// The KR tables of 2026-12, trimmed to the fields the pack reads: twelve
/// sets with one to five episodes each and four storylines. The storyline
/// `ssLine_1` has a set (`act18d0`) whose stories were left out.
///
/// The EN and CN tables have some sets that KR has as well, one EN has
/// first (`act21mini`, which was left out of the KR ones) and three only CN
/// has: `act52side`, `act53side`, whose storyline was left out of the KR
/// ones, and the story of an operator.
Map<String, Map<String, Object?>> storiesFixtureTables([
  RegionCode region = RegionCode.kr,
]) =>
    {
      for (final name in storiesPack.tables)
        name: jsonDecode(
          File('$_root/${region.value}/$name').readAsStringSync(),
        ) as Map<String, Object?>,
    };

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// With the tables of the regions [ahead], in this order.
PackInput storiesFixtureInput([
  Map<String, Map<String, Object?>>? tables,
  List<RegionCode> ahead = const [],
]) =>
    PackInput(
      region: RegionCode.kr,
      version: _version,
      tables: tables ?? storiesFixtureTables(),
      sources: {
        for (final region in ahead)
          region: PackSource(
            version: _version,
            tables: storiesFixtureTables(region),
          ),
      },
    );

/// The `stories` pack of the fixture, through its own encoding as the app
/// gets it.
StoriesData storiesFixtureData() => _pack(storiesFixtureInput());

/// [storiesFixtureData] with what EN and CN have ahead of KR.
StoriesData storiesAheadFixtureData() => _pack(
      storiesFixtureInput(null, const [RegionCode.en, RegionCode.cn]),
    );

StoriesData _pack(PackInput input) {
  final data = storiesPack.normalize(input)['']!;
  return storiesPack.decode(
    jsonDecode(jsonEncode(storiesPack.encode(data))) as Map<String, Object?>,
  );
}
