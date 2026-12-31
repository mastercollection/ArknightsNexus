import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/ra_sand.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_sand_pack.dart';

import '../../../fake_pack_service.dart';

const raSandTable = 'sandbox_perm_table.json';

/// The KR `sandbox_perm_table.json` of 2026-12, trimmed: of every section of
/// Tales Within the Sand a few rows that refer to each other, and only the
/// fields the pack reads. One item of the other season is left in.
Map<String, Object?> raSandFixtureTable() => jsonDecode(
      File('test/support/fixtures/packs/ra_sand/kr/$raSandTable')
          .readAsStringSync(),
    ) as Map<String, Object?>;

/// The sections of the season in [table].
Map<String, Object?> raSandSeasonOf(Map<String, Object?> table) =>
    (((table['detail']! as Map)['SANDBOX_V2'] as Map)['sandbox_1'] as Map)
        .cast();

/// What the generator hands the pack for KR; [table] replaces the fixture.
PackInput raSandFixtureInput([Map<String, Object?>? table]) => PackInput(
      region: RegionCode.kr,
      version: DataVersion.parse('VersionControl:68.2.0\n'),
      tables: {raSandTable: table ?? raSandFixtureTable()},
    );

/// The shards of [input], through the pack's own encoding as the app gets
/// them.
Map<String, RaSandPart> raSandParts(PackInput input) => {
      for (final MapEntry(:key, :value) in raSandPack.normalize(input).entries)
        key: raSandPack.decode(
          jsonDecode(jsonEncode(raSandPack.encode(value)))
              as Map<String, Object?>,
        ),
    };

final Map<String, RaSandPart> raSandFixtureParts =
    raSandParts(raSandFixtureInput());

final raSandFixtureCatalogue = raSandFixtureParts['items']! as RaSandCatalogue;
final raSandFixtureRegions = raSandFixtureParts['regions']! as RaSandRegions;
final raSandFixtureEvents = raSandFixtureParts['events']! as RaSandEvents;
final raSandFixtureRift = raSandFixtureParts['rift']! as RaSandRift;

/// A pack service that has the fixture published for [region].
FakePackService raSandFixturePacks({RegionCode region = RegionCode.kr}) {
  final packs = FakePackService();
  for (final MapEntry(key: shard, :value) in raSandFixtureParts.entries) {
    packs.put<RaSandPart>(region, raSandPack, value, shard: shard);
  }
  return packs;
}
