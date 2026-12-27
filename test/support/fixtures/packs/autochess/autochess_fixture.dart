import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';

const act1 = 'act1autochess';
const act2 = 'act2autochess';
const act3 = 'act3autochess';

const autochessActivityTable = 'activity_table.json';

/// The tables of [region] of 2026-12, trimmed to a few rows of each and to
/// the fields the pack reads. KR has the first two seasons, CN the third one
/// in its two versions, the later one first.
Map<String, Map<String, Object?>> autochessFixtureTables(RegionCode region) => {
      for (final table in autochessPack.tables)
        table: jsonDecode(
          File(
            'test/support/fixtures/packs/autochess/${region.value}/$table',
          ).readAsStringSync(),
        ) as Map<String, Object?>,
    };

/// The data of the season [id] in the tables of a region, to change it for a
/// test of odd data.
Map<String, Object?> autochessFixtureBlock(
  Map<String, Map<String, Object?>> tables,
  String id,
) {
  final activity = tables[autochessActivityTable]!['activity']! as Map;
  final block = id == act3
      ? ((activity['AUTOCHESS'] as Map)[act3] as Map)['V3_1_1']
      : (activity['AUTOCHESS_SEASON'] as Map)[id];
  return block as Map<String, Object?>;
}

final _version = DataVersion.parse('VersionControl:68.2.0\n');

/// What the generator hands the pack for [region]. [tables] and [source]
/// replace the region's and CN's fixture.
PackInput autochessFixtureInput(
  RegionCode region, {
  Map<String, Map<String, Object?>>? tables,
  Map<String, Map<String, Object?>>? source,
}) =>
    PackInput(
      region: region,
      version: _version,
      tables: tables ?? autochessFixtureTables(region),
      sources: {
        if (autochessPack.sourceRegions(region).contains(RegionCode.cn))
          RegionCode.cn: PackSource(
            version: _version,
            tables: source ?? autochessFixtureTables(RegionCode.cn),
          ),
      },
    );

/// The shards of [region], each through its own encoding as the app gets it.
Map<String, AutochessData> autochessFixtureShards(
  RegionCode region, {
  Map<String, Map<String, Object?>>? tables,
  Map<String, Map<String, Object?>>? source,
}) =>
    autochessPack
        .normalize(
          autochessFixtureInput(region, tables: tables, source: source),
        )
        .map(
          (name, data) => MapEntry(
            name,
            autochessPack.decode(
              jsonDecode(jsonEncode(autochessPack.encode(data)))
                  as Map<String, Object?>,
            ),
          ),
        );
