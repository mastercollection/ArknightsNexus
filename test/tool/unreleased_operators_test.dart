import 'dart:convert';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/unreleased_operators.dart';

void main() {
  group('mergeUnreleasedOperators', () {
    test('keeps every field of the region\'s snapshot', () {
      final native = _native();
      final merged = _json(mergeUnreleasedOperators(native, const []));
      final json = _json(native);

      // Nothing of the snapshot under test is at its default.
      for (final MapEntry(:key, :value) in json.entries) {
        if (key == 'unreleasedSourceVersions') {
          continue;
        }
        expect(
          value,
          isNot(anyOf(isNull, <Object?>[], <String, Object?>{})),
          reason: key,
        );
      }
      expect(json.keys, containsAll(['recruit', 'reference']));

      expect(merged.keys, json.keys);
      for (final key in json.keys) {
        expect(merged[key], json[key], reason: key);
      }
    });

    test('keeps every field when it adds operators', () {
      final native = _native();
      final merged = _json(
        mergeUnreleasedOperators(native, [_source(RegionCode.en)]),
      );
      final json = _json(native);

      expect(merged.keys, json.keys);
      for (final key in json.keys) {
        if (const {
          // What the merge adds to on purpose.
          'operators',
          'unreleasedSourceVersions',
          'reference',
        }.contains(key)) {
          continue;
        }
        expect(merged[key], json[key], reason: key);
      }
      expect(merged['unreleasedSourceVersions'], {'en': '70.0.0'});
      expect(merged['recruit'], json['recruit']);
    });

    test('adds the faction, branch and room names only a source has', () {
      final native = _native();
      final merged = mergeUnreleasedOperators(
        native,
        [_source(RegionCode.en), _source(RegionCode.cn)],
      ).reference;

      // The region's own names stay; a missing id gets the name of the
      // first source that has it, in that source's language.
      expect(
        {
          for (final MapEntry(:key, :value) in merged.powers.entries)
            key: value.toJson(),
        },
        {
          'rhodes': {'name': '로도스 아일랜드', 'level': 1, 'order': 3},
          'new_nation': {'name': 'en nation', 'order': 9},
          'only_cn': {'name': 'cn only', 'level': 2},
        },
      );
      expect(
        {
          for (final MapEntry(:key, :value) in merged.subProfessions.entries)
            key: value.toJson(),
        },
        {
          'corecaster': {'name': '코어 캐스터', 'damageKind': 'MAGICAL'},
          'newbranch': {'name': 'en branch', 'damageKind': 'PHYSICAL'},
        },
      );

      expect(merged.rooms, {
        'CONTROL': '제어 센터',
        'NEW_ROOM': 'en room',
        'ONLY_CN': 'cn only room',
      });

      // The rest of the block is the region's own.
      final own = native.reference;
      final mergedJson = merged.toJson();
      final ownJson = own.toJson();
      expect(mergedJson.keys, ownJson.keys);
      for (final key in ownJson.keys) {
        if (const {'powers', 'subProfessions', 'rooms'}.contains(key)) {
          continue;
        }
        expect(
          jsonEncode(mergedJson[key]),
          jsonEncode(ownJson[key]),
          reason: key,
        );
      }
    });

    test('borrowed operators keep their facets but are not recruitable', () {
      final native = _native();
      final merged = mergeUnreleasedOperators(native, [_source(RegionCode.en)]);

      expect(merged.operators.map((operator) => operator.id), [
        'char_900_new',
        'char_002_amiya',
      ]);
      final borrowed = merged.operators.first;
      expect(borrowed.unreleasedSource, 'en');
      expect(borrowed.facets.toJson(), {
        'position': 'MELEE',
        'subProfessionId': 'newbranch',
        'nationId': 'new_nation',
        'damageKind': 'PHYSICAL',
        'maxHp': 2000,
        'kernel': true,
      });
      expect(borrowed.baseSkills.single.buffId, 'buff_en');
      expect(borrowed.trustBonus!.atk, 30);
      // Every faction, branch and room they name by id has a name.
      final reference = merged.reference;
      expect(reference.powers, contains(borrowed.facets.nationId));
      expect(
        reference.subProfessions,
        contains(borrowed.facets.subProfessionId),
      );
      expect(borrowed.baseSkills.single.roomType, 'NEW_ROOM');
      expect(reference.rooms['NEW_ROOM'], 'en room');

      // The region's own operators and its pool are untouched.
      expect(merged.operators.last.facets.recruitable, isTrue);
      expect(merged.recruit.toJson(), native.recruit.toJson());
      expect(
        merged.recruit.pool.map((entry) => entry.operatorId),
        isNot(contains('char_900_new')),
      );
    });
  });
}

Map<String, Object?> _json(RegionSnapshot snapshot) =>
    jsonDecode(jsonEncode(snapshot.toJson())) as Map<String, Object?>;

const _stats = EnemyStats(
  maxHp: 1000,
  atk: 100,
  def: 50,
  magicResistance: 10,
  moveSpeed: 1,
  attackSpeed: 100,
  baseAttackTime: 2,
  blockCnt: 1,
  massLevel: 1,
  rangeRadius: 0,
  lifePointReduce: 1,
  hpRecoveryPerSec: 0,
  applyWay: 'MELEE',
  motion: 'WALK',
  enemyTags: ['drone'],
  sp: EnemySp(type: 'INCREASE_WITH_TIME', max: 20, initial: 5),
  definedAttributes: ['maxHp'],
);

/// A KR snapshot with something in every field.
RegionSnapshot _native() {
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: RegionCode.kr,
    sourceRevision: 'etag',
    sourceVersion: const DataVersion(versionControl: '68.2.0'),
    fetchedAt: DateTime.utc(2026, 5, 17),
    stageCodeMap: const {'main_01-07': '1-7'},
    terms: const {'ba.stun': '기절'},
    items: const [
      ItemEntry(
        itemId: '2004',
        name: '고급작전기록',
        description: '',
        rarity: 'TIER_5',
        iconId: 'sprite_exp_card_t4',
        sortId: 1,
        usage: '',
        obtainApproach: '',
        classifyType: 'NORMAL',
        itemType: 'CARD_EXP',
        expValue: 2000,
      ),
    ],
    buildingFormulas: const BuildingFormulaBundle(
      manufactFormulas: [
        ManufacturingFormula(
          formulaId: '1',
          itemId: '2004',
          count: 1,
          weight: 1,
          costPoint: 1,
          formulaType: 'F_EXP',
          buffType: 'F_EXP',
        ),
      ],
    ),
    operators: const [
      OperatorDetail(
        id: 'char_002_amiya',
        name: '아미야',
        codename: 'Amiya',
        rarity: 5,
        profession: 'Caster',
        branch: '코어 캐스터',
        thumbnailHue: 210,
        quote: '',
        archetypeDescription: '',
        facets: OperatorFacets(
          position: 'RANGED',
          subProfessionId: 'corecaster',
          nationId: 'rhodes',
          recruitable: true,
        ),
      ),
    ],
    stages: const [
      StageSummary(
        stageId: 'main_01-07',
        code: '1-7',
        name: 'Stage',
        zoneId: 'main_1',
        stageType: 'MAIN',
        difficulty: 'NORMAL',
        diffGroup: 'NONE',
        apCost: 6,
        expGain: 60,
        goldGain: 60,
        hardStageId: 'main_01-07#f#',
      ),
    ],
    enemies: const [
      EnemyEntry(
        enemyId: 'enemy_1007_slime_2',
        name: 'Slug',
        levelType: 'NORMAL',
        levels: {0: _stats},
        sortId: 2,
        abilityLines: [EnemyAbilityLine(text: 'Explodes')],
      ),
    ],
    termNames: const {'ba.stun': '기절'},
    recruit: const RecruitData(
      tags: [RecruitTag(id: 6, name: '캐스터')],
      pool: [
        RecruitPoolEntry(operatorId: 'char_002_amiya', rarity: 5, tagIds: [6]),
      ],
      bands: [
        RecruitBand(
          minMinutes: 60,
          maxMinutes: 540,
          minRarity: 1,
          maxRarity: 5,
        ),
      ],
      specialTagRarities: {
        11: [6],
      },
      problem: '1 pool name matches no operator: 누군가',
    ),
    reference: const RegionReference(
      powers: {'rhodes': PowerInfo(name: '로도스 아일랜드', level: 1, order: 3)},
      subProfessions: {
        'corecaster': SubProfessionInfo(name: '코어 캐스터', damageKind: 'MAGICAL'),
      },
      rooms: {'CONTROL': '제어 센터'},
      races: {'drone': '드론'},
      enemyGrades: [
        EnemyGradeRow(
          grade: 'S',
          ranges: {'maxHP': EnemyGradeRange(min: 50000, max: -1)},
        ),
      ],
      tiles: {'tile_road': TileInfo(name: '도로', isFunctional: true)},
      traps: {'trap_001_crate': '장애물'},
      trapDescriptions: {'trap_001_crate': '지상 유닛의 이동을 막습니다.'},
      zoneOpenDays: {
        'weekly_1': [1, 4, 5, 7],
      },
      forcedOpen: [
        ForcedOpenPeriod(
          id: '1',
          startTime: 1577818800,
          endTime: 1579287599,
          zoneIds: ['weekly_1'],
        ),
      ],
    ),
  );
}

/// A source with one operator KR lacks and names for ids KR partly lacks.
RegionSnapshot _source(RegionCode region) {
  final code = region.value;
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: region,
    sourceRevision: 'etag-$code',
    sourceVersion: const DataVersion(versionControl: '70.0.0'),
    fetchedAt: DateTime.utc(2026, 5, 18),
    operators: [
      OperatorDetail(
        id: 'char_900_new',
        name: 'New ($code)',
        codename: 'New',
        rarity: 6,
        profession: 'Guard',
        branch: '$code branch',
        thumbnailHue: 1,
        quote: '',
        archetypeDescription: '',
        facets: const OperatorFacets(
          position: 'MELEE',
          subProfessionId: 'newbranch',
          nationId: 'new_nation',
          damageKind: 'PHYSICAL',
          maxHp: 2000,
          recruitable: true,
          kernel: true,
        ),
        baseSkills: [
          OperatorBaseSkill(
            buffId: 'buff_$code',
            name: 'Base skill',
            roomType: 'NEW_ROOM',
          ),
        ],
        trustBonus: const OperatorTrustBonus(atk: 30),
      ),
      const OperatorDetail(
        id: 'char_002_amiya',
        name: 'Amiya',
        codename: 'Amiya',
        rarity: 5,
        profession: 'Caster',
        branch: 'Core Caster',
        thumbnailHue: 210,
        quote: '',
        archetypeDescription: '',
      ),
    ],
    recruit: RecruitData(
      tags: [RecruitTag(id: 1, name: '$code guard')],
      pool: const [
        RecruitPoolEntry(operatorId: 'char_900_new', rarity: 6, tagIds: [1]),
      ],
    ),
    reference: RegionReference(
      powers: {
        'rhodes': PowerInfo(name: '$code rhodes', level: 1, order: 3),
        'new_nation': PowerInfo(name: '$code nation', order: 9),
        if (region == RegionCode.cn)
          'only_cn': const PowerInfo(name: 'cn only', level: 2),
      },
      subProfessions: {
        'corecaster': SubProfessionInfo(name: '$code core'),
        'newbranch':
            SubProfessionInfo(name: '$code branch', damageKind: 'PHYSICAL'),
      },
      rooms: {
        'CONTROL': '$code control',
        'NEW_ROOM': '$code room',
        if (region == RegionCode.cn) 'ONLY_CN': 'cn only room',
      },
      // Not names the operators point at: not copied.
      races: {'newrace': '$code race'},
      traps: {'trap_900_new': '$code trap'},
    ),
  );
}
