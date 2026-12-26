import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/operator_facets.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';

/// Eleven operators of the KR server's data (December 2026), cut down to
/// what the account page reads, in the order of the data: newest first.
final accountOperators = <OperatorDetail>[
  _operator(
    'char_4241_renatu', '初旬', 5, 'Medic', '주술 메딕', 'incantationmedic', //
    caps: [50, 70, 80], skills: [10, 10], modules: {'uniequip_002_renatu': 'X'},
    order: 451, source: 'cn',
  ),
  _operator(
    'char_4067_lolxh', '나소흑', 4, 'Guard', '로드', 'lord', //
    caps: [45, 60, 70], skills: [10, 10], modules: {'uniequip_002_lolxh': 'Y'},
    order: 252, potentials: 0, limited: true,
  ),
  _operator(
    'char_350_surtr', '수르트', 6, 'Guard', '아츠 파이터', 'artsfghter', //
    caps: [50, 80, 90], skills: [10, 10, 10],
    modules: {'uniequip_002_surtr': 'X', 'uniequip_003_surtr': 'Y'},
    order: 166, recruit: true, kernel: true,
  ),
  _operator(
    'char_151_myrtle', '머틀', 4, 'Vanguard', '기수', 'bearer', //
    caps: [45, 60, 70], skills: [10, 10], modules: {'uniequip_002_myrtle': 'X'},
    order: 101, recruit: true, kernel: true,
  ),
  _operator(
    'char_286_cast3', 'Castle-3', 1, 'Guard', '드레드노트', 'fearless', //
    caps: [30], order: 73, recruit: true,
  ),
  _operator(
    'char_002_amiya', '아미야', 5, 'Caster', '코어 캐스터', 'corecaster', //
    caps: [50, 70, 80], skills: [10, 10, 10],
    modules: {
      'uniequip_002_amiya2': 'X',
      'uniequip_002_amiya3': 'X',
      'uniequip_002_amiya': 'Y',
    },
    order: 67,
  ),
  _operator(
    'char_143_ghost', '스펙터', 5, 'Guard', '공격수', 'centurion', //
    caps: [50, 70, 80], skills: [10, 10], modules: {'uniequip_002_ghost': 'X'},
    order: 49, recruit: true, kernel: true,
  ),
  _operator(
    'char_103_angel', '엑시아', 6, 'Sniper', '명사수', 'fastshot', //
    caps: [50, 80, 90], skills: [10, 10, 10],
    modules: {'uniequip_002_angel': 'X', 'uniequip_003_angel': 'Y'},
    order: 40, recruit: true, kernel: true,
  ),
  _operator(
    'char_172_svrash', '실버애쉬', 6, 'Guard', '로드', 'lord', //
    caps: [50, 80, 90], skills: [10, 10, 10],
    modules: {'uniequip_002_svrash': 'X'},
    order: 23, recruit: true, kernel: true,
  ),
  _operator(
    'char_123_fang', '팽', 3, 'Vanguard', '척후병', 'pioneer', //
    caps: [40, 55], skills: [7], order: 6, recruit: true, kernel: true,
  ),
  _operator(
    'char_502_nblade', '야토', 2, 'Vanguard', '척후병', 'pioneer', //
    caps: [30], order: 3, recruit: true,
  ),
];

/// [accountOperators] with two specialists: one of the CN server, whose branch
/// the KR server does not have yet, and one the KR server has.
final accountOperatorsAhead = <OperatorDetail>[
  _operator(
    'char_4170_hdbell', '行铃', 4, 'Specialist', '调度者', 'dispatcher', //
    caps: [45, 60, 70], skills: [10, 10], order: 448, source: 'cn',
  ),
  _operator(
    'char_236_rope', '로프', 4, 'Specialist', '후크마스터', 'hookmaster', //
    caps: [45, 60, 70], skills: [10, 10], modules: {'uniequip_002_rope': 'X'},
    order: 71, recruit: true, kernel: true,
  ),
  ...accountOperators,
];

OperatorDetail _operator(
  String id,
  String name,
  int rarity,
  String profession,
  String branch,
  String branchId, {
  required List<int> caps,
  required int order,
  List<int> skills = const [],
  Map<String, String> modules = const {},
  int potentials = 5,
  bool recruit = false,
  bool kernel = false,
  bool limited = false,
  String? source,
}) {
  final tail = id.split('_').skip(2).join('_');
  return OperatorDetail(
    id: id,
    name: name,
    codename: tail,
    rarity: rarity,
    profession: profession,
    branch: branch,
    thumbnailHue: 0,
    releaseOrder: order,
    unreleasedSource: source,
    quote: '',
    archetypeDescription: '',
    eliteCaps: caps,
    potentials: [
      for (var rank = 2; rank < potentials + 2; rank++)
        OperatorPotential.fromJson({'rank': rank, 'description': ''}),
    ],
    skills: [
      for (final (index, levels) in skills.indexed)
        OperatorSkill.fromJson({
          'id': 'skchr_${tail}_${index + 1}',
          'name': '',
          'recoveryType': '',
          'activationType': '',
          'description': '',
          'upgradeCosts': const <Object?>[],
          'levels': [
            for (var level = 1; level <= levels; level++)
              {
                'level': level,
                'spCost': 0,
                'initialSp': 0,
                'duration': 0,
                'description': '',
                'blackboard': const <Object?>[],
              },
          ],
        }),
    ],
    modules: [
      // The badge of the branch, which cannot be raised.
      if (modules.isNotEmpty) _module('uniequip_001_$tail', '', id, 0),
      for (final MapEntry(:key, :value) in modules.entries)
        _module(key, value, id, 3),
    ],
    facets: OperatorFacets.fromJson({
      'subProfessionId': branchId,
      'moduleTypes': modules.values.toSet().toList()..sort(),
      'recruitable': recruit,
      'kernel': kernel,
      'limited': limited,
    }),
  );
}

OperatorModule _module(String id, String type, String charId, int stages) =>
    OperatorModule.fromJson({
      'uniEquipId': id,
      'uniEquipName': id,
      'uniEquipIcon': 'original',
      'typeIcon': 'original',
      'typeName2': type,
      'unlockEvolvePhase': 'PHASE_2',
      'charId': charId,
      'unlockLevel': 0,
      'isSpecialEquip': false,
      'battlePhases': [
        for (var stage = 1; stage <= stages; stage++) {'equipLevel': stage},
      ],
    });

/// Items of the same data.
final accountItems = <ItemEntry>[
  _item(
    'act34side_token_chip_rep_1',
    "'응급물자' 블루프린트 칩",
    -10000,
    'NONE',
    'ACTIVITY_ITEM',
  ),
  _item('p_char_103_angel', '엑시아의 증표', 600001, 'MATERIAL', 'MATERIAL'),
  _item(
    'class_p_char_103_angel',
    '엑시아의 커널 증표',
    1200001,
    'MATERIAL',
    'MATERIAL',
  ),
  _item('4003', '합성옥', 10002, 'NORMAL', 'DIAMOND_SHD'),
  _item('4002', '순오리지늄', 10001, 'NORMAL', 'DIAMOND'),
  _item('4001', '용문폐', 10201, 'NORMAL', 'GOLD'),
  _item('3003', '순금', 10202, 'NORMAL', 'MATERIAL'),
  _item('4006', '구매증명서', 10205, 'NORMAL', 'MATERIAL'),
  _item('7001', '모집 허가증', 40012, 'NORMAL', 'TKT_RECRUIT'),
  _item('2001', '기초작전기록', 70004, 'MATERIAL', 'CARD_EXP'),
  _item('30012', '원암 큐브', 100039, 'MATERIAL', 'MATERIAL'),
  _item('tier6_sniper', '스나이퍼 로열 증표', 450004, 'MATERIAL', 'MATERIAL'),
];

ItemEntry _item(
  String id,
  String name,
  int sortId,
  String classifyType,
  String itemType,
) =>
    ItemEntry.fromJson({
      'itemId': id,
      'name': name,
      'description': '',
      'rarity': 'TIER_4',
      'iconId': id,
      'sortId': sortId,
      'usage': '',
      'obtainApproach': '',
      'classifyType': classifyType,
      'itemType': itemType,
      'ownedCount': 0,
      'stageDropList': const <Object?>[],
      'buildingProductList': const <Object?>[],
    });

final accountRecruit = RecruitData(
  tags: const [RecruitTag(id: 1, name: '가드', group: 1)],
  pool: [
    for (final operator in accountOperators)
      if (operator.facets.recruitable)
        RecruitPoolEntry(operatorId: operator.id, rarity: operator.rarity),
  ],
);

RegionSnapshot accountSnapshot({
  RegionCode region = RegionCode.kr,
  List<OperatorDetail>? operators,
}) =>
    RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: region,
      sourceRevision: 'test',
      sourceVersion: const DataVersion(versionControl: 'test'),
      fetchedAt: DateTime.utc(2026, 12),
      operators: operators ?? accountOperators,
      items: accountItems,
      recruit: accountRecruit,
    );

/// An account with six operators of [accountOperators] (Amiya in two
/// classes), one the data does not have, and the depot's currencies.
final accountProfile = AccountProfile(
  region: 'kr',
  uid: '12345678',
  nickName: '박사',
  nickNumber: '1234',
  level: 120,
  syncedAt: DateTime(2026, 12, 20, 9, 30),
  registeredAt: DateTime(2020, 1, 16),
  ap: 80,
  maxAp: 135,
  gold: 1234567,
  orundum: 6000,
  originium: 42,
  inventoryKinds: 5,
  operators: const [
    AccountOperator(
      operatorId: 'char_103_angel',
      elite: 2,
      level: 90,
      potential: 5,
      skillLevels: [7, 7, 10],
      modules: {'uniequip_002_angel': 3},
    ),
    AccountOperator(
      operatorId: 'char_350_surtr',
      elite: 2,
      level: 60,
      skillLevels: [8, 9, 10],
      modules: {'uniequip_002_surtr': 1, 'uniequip_003_surtr': 2},
    ),
    AccountOperator(
      operatorId: 'char_002_amiya',
      elite: 2,
      level: 80,
      potential: 5,
      skillLevels: [7, 7, 10],
      modules: {'uniequip_002_amiya': 3},
    ),
    AccountOperator(
      operatorId: 'char_1001_amiya2',
      elite: 2,
      level: 80,
      potential: 5,
      skillLevels: [8, 10],
      modules: {'uniequip_002_amiya2': 1},
    ),
    AccountOperator(
      operatorId: 'char_4067_lolxh',
      elite: 1,
      level: 60,
      skillLevels: [4, 4],
    ),
    AccountOperator(
      operatorId: 'char_123_fang',
      elite: 1,
      level: 55,
      potential: 5,
      skillLevels: [7],
    ),
    AccountOperator(
      operatorId: 'char_286_cast3',
      elite: 0,
      level: 30,
      potential: 2,
    ),
    AccountOperator(operatorId: 'char_9999_newone', elite: 0, level: 1),
  ],
);

const accountItemCounts = {
  '4003': 5400,
  '4006': 210,
  '7001': 31,
  '2001': 12,
  '30012': 345,
  'p_char_103_angel': 1,
  'act34side_token_chip_rep_1': 7,
  'not_in_the_data': 3,
};

/// A cache with [accountSnapshot] and the operator list made of it.
Future<MemoryRegionCacheRepository> accountCache({
  RegionCode region = RegionCode.kr,
  RegionSnapshot? data,
}) async {
  final snapshot = data ?? accountSnapshot(region: region);
  final cache = MemoryRegionCacheRepository();
  await cache.writeSnapshot(snapshot);
  await cache.writeSummary(
    RegionSummarySnapshot(
      schemaVersionValue: snapshot.schemaVersionValue,
      region: snapshot.region,
      sourceRevision: snapshot.sourceRevision,
      sourceVersion: snapshot.sourceVersion,
      fetchedAt: snapshot.fetchedAt,
      operators: [
        for (final operator in snapshot.operators)
          OperatorSummary(
            id: operator.id,
            name: operator.name,
            rarity: operator.rarity,
            profession: operator.profession,
            branch: operator.branch,
            thumbnailHue: operator.thumbnailHue,
            releaseOrder: operator.releaseOrder,
            unreleasedSource: operator.unreleasedSource,
            codename: operator.codename,
            facets: operator.facets,
          ),
      ],
    ),
  );
  return cache;
}
