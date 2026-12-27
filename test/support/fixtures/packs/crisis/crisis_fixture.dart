import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_pack.dart';

const _root = 'test/support/fixtures/packs/crisis';

const _tables = [
  'crisis_v2_table.json',
  'enemy_handbook_table.json',
  'medal_table.json',
];

Map<String, Object?> _read(String region, String name) =>
    jsonDecode(File('$_root/$region/$name').readAsStringSync())
        as Map<String, Object?>;

/// The tables under `test/support/fixtures/packs/crisis/<region>`, trimmed
/// from those of 2026-12 to the fields the pack reads.
///
/// CN has both seasons with the score and the group of every contract; the
/// contracts of `level_recalrune_01-01` and some of `01-02`, `01-04`, `02-02`
/// and `02-04` also have their texts and effects. TW has season 1 only. KR and EN
/// have neither, only the medals of both.
Map<String, Map<String, Object?>> crisisFixtureTables(RegionCode region) => {
      for (final name in _tables) name: _read(region.value, name),
    };

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the pack for [region], with CN as the region
/// ahead unless [withSource] is false.
PackInput crisisFixtureInput(
  RegionCode region, {
  bool withSource = true,
  Map<String, Map<String, Object?>> replaced = const {},
}) =>
    PackInput(
      region: region,
      version: _version,
      tables: {...crisisFixtureTables(region), ...replaced},
      sources: {
        if (withSource && region != RegionCode.cn)
          RegionCode.cn: PackSource(
            version: _version,
            tables: crisisFixtureTables(RegionCode.cn),
          ),
      },
    );

/// The `crisis` pack of the fixture, through its own encoding as the app
/// gets it.
CrisisData crisisFixtureData(RegionCode region) {
  final data = crisisPack.normalize(crisisFixtureInput(region))['']!;
  return crisisPack.decode(
    jsonDecode(jsonEncode(crisisPack.encode(data))) as Map<String, Object?>,
  );
}

/// The levels of `kr/levels.json` (`01-01`, `01-02`, `02-02` and `02-04`): the KR
/// values of their enemies and their entry in the level index.
final _levels = _read('kr', 'levels.json');

Map<String, Object?> _level(String stageId) =>
    _levels['obt/recalrune/$stageId']! as Map<String, Object?>;

bool hasFixtureLevel(String stageId) =>
    _levels.containsKey('obt/recalrune/$stageId');

LevelIndexEntry crisisFixtureIndex(String stageId) {
  final level = _level(stageId);
  return LevelIndexEntry.fromJson('obt/recalrune/$stageId', {
    'enemies': level['index'],
    'groups': level['groups'],
  });
}

/// The battle of [stageId], with its enemies and an empty map.
StageDetail crisisFixtureDetail(String stageId) => StageDetail(
      stageId: stageId,
      options: const StageOptions(
        characterLimit: 8,
        maxLifePoint: 3,
        initialCost: 10,
        maxCost: 99,
        costIncreaseTime: 1,
      ),
      map: const StageMap(width: 0, height: 0),
      enemies: [
        for (final enemy in _level(stageId)['enemies']! as List<Object?>)
          _enemy(enemy! as Map<String, Object?>),
      ],
    );

StageEnemy _enemy(Map<String, Object?> json) {
  final stats = [
    for (final value in json['stats']! as List<Object?>)
      (value! as num).toDouble(),
  ];
  return StageEnemy(
    enemyId: json['id']! as String,
    name: json['name']! as String,
    levelType: json['type']! as String,
    count: 0,
    stats: EnemyStats(
      maxHp: stats[0].toInt(),
      atk: stats[1].toInt(),
      def: stats[2].toInt(),
      magicResistance: stats[3],
      moveSpeed: stats[4],
      attackSpeed: stats[5],
      massLevel: stats[6].toInt(),
      rangeRadius: stats[7],
      baseAttackTime: 2,
      blockCnt: 1,
      lifePointReduce: 1,
      hpRecoveryPerSec: 0,
      applyWay: stats[7] > 0 ? 'RANGED' : 'MELEE',
      motion: 'WALK',
      immunities: const [],
      talents: [
        for (final key in json['talents']! as List<Object?>)
          EnemyValue(key: key! as String, value: 1),
      ],
    ),
  );
}
