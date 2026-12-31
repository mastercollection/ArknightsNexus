import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis_history.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';

const _root = 'test/support/fixtures/packs/crisis_history';

const _tables = [
  'crisis_table.json',
  'crisis_v2_table.json',
  'medal_table.json',
];

/// The tables under [_root], trimmed from those of 2026-12.
///
/// KR has the seasons #0, #1 and #12 of the first kind and #1, #3, #4 and #5
/// of the second. #1 and the later #3 have all their medals, the others those
/// that name their maps; `medal_table.json` has one more medal, of no season.
/// CN has #0, #1, the later #3 and #4 with the medals that name their maps:
/// its later #4 has other maps than KR's.
Map<String, Map<String, Object?>> crisisHistoryFixtureTables(
  RegionCode region,
) =>
    {
      for (final name in _tables)
        name: jsonDecode(
          File('$_root/${region.value}/$name').readAsStringSync(),
        ) as Map<String, Object?>,
    };

PackInput crisisHistoryFixtureInput(
  RegionCode region, {
  Map<String, Map<String, Object?>> replaced = const {},
}) =>
    PackInput(
      region: region,
      version: DataVersion.parse('VersionControl:68.2.0\n'),
      tables: {...crisisHistoryFixtureTables(region), ...replaced},
    );

/// The `crisis_history` pack of the fixture, through its own encoding as the
/// app gets it.
CrisisHistoryData crisisHistoryFixtureData(RegionCode region) {
  final data =
      crisisHistoryPack.normalize(crisisHistoryFixtureInput(region))['']!;
  return crisisHistoryPack.decode(
    jsonDecode(jsonEncode(crisisHistoryPack.encode(data)))
        as Map<String, Object?>,
  );
}

/// The shards of the level index the contract maps are in, by name, with the
/// levels of [files] and one of another folder.
Map<String, LevelIndexShard> crisisHistoryFixtureLevels(
  Iterable<String> files,
) {
  LevelIndexShard shard(String folder, bool Function(String) isIn) =>
      LevelIndexShard(
        levels: {
          for (final file in files)
            if (isIn(file))
              '$folder/$file': LevelIndexEntry(levelId: '$folder/$file'),
        },
      );
  return {
    'obt_rune': shard('obt/rune', (file) => file.startsWith('level_rune_')),
    'obt_crisis': LevelIndexShard(
      levels: {
        ...shard('obt/crisis/v2', (file) => file.startsWith('level_crisis_'))
            .levels,
        'obt/crisis/other/level_x':
            const LevelIndexEntry(levelId: 'obt/crisis/other/level_x'),
      },
    ),
  };
}
