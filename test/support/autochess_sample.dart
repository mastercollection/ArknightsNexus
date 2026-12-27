import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';

import 'fake_pack_service.dart';

/// A small season of the Stronghold Protocol, written by hand: what the
/// pages and the deck rules are tested with, whatever the real pack has.
/// Shared by both owners of the tool, so names and data stay as they are.
///
/// | Bond | Pieces | On |
/// |---|---|---|
/// | [sampleCoreBond] | six, `sample_yan_1_a` to `_6_a` | from 3, steps 3 and 6 |
/// | [sampleTextStepsBond] | `sample_vic_1_a`, `sample_vic_2_a` | from 3; only the text names the step |
/// | [sampleHarmonyBond] | `sample_mani_a` | from 1 |
/// | [sampleDeckBond] | `sample_yan_5_a`, `sample_visi_a` | from 2, bench included |
/// | [sampleSoloBond] | `sample_yan_6_a`, `sample_solo_a` | with exactly 1 |
/// | [sampleGoldenBond] | none of its own | from 2 golden pieces |
const autochessSampleSeason = AutochessSeason(
  info: autochessSampleInfo,
  rules: AutochessRules(
    maxDeck: 10,
    maxBoard: 8,
    storeSize: 6,
    refreshPrice: 1,
    maxEquipment: 5,
    diyLimits: {5: 1},
  ),
  modes: [_shortMode, _longMode],
  pieces: [
    AutochessPiece(
      id: 'sample_yan_1_a',
      goldenId: 'sample_yan_1_b',
      kind: AutochessPieceKind.preset,
      tier: 1,
      charId: 'char_150_snakek',
      name: '쿠오라',
      normal: AutochessPieceForm(
        elite: 1,
        level: 40,
        skillLevel: 4,
        traits: [
          AutochessTrait(
            text: '자금 <@ba.vup>1</> 획득',
            triggerKind: 'SERVER_GAIN',
            triggerText: '획득 시',
          ),
        ],
        equipSlots: 2,
      ),
      golden: AutochessPieceForm(
        elite: 2,
        level: 60,
        skillLevel: 7,
        traits: [
          AutochessTrait(
            text: '자금 <@ba.vup>2</> 획득',
            triggerKind: 'SERVER_GAIN',
            triggerText: '획득 시',
          ),
        ],
        equipSlots: 4,
      ),
      bondIds: [sampleCoreBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_yan_2_a',
      goldenId: 'sample_yan_2_b',
      kind: AutochessPieceKind.normal,
      tier: 1,
      charId: 'char_301_cutter',
      backupCharId: 'char_208_melan',
      name: '커터',
      normal: _form,
      golden: _golden,
      bondIds: [sampleCoreBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_vic_1_a',
      goldenId: 'sample_vic_1_b',
      kind: AutochessPieceKind.normal,
      tier: 1,
      charId: 'char_208_melan',
      name: '멜란사',
      normal: _form,
      golden: _golden,
      bondIds: [sampleTextStepsBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_yan_3_a',
      goldenId: 'sample_yan_3_b',
      kind: AutochessPieceKind.normal,
      tier: 2,
      charId: 'char_236_rope',
      name: '로프',
      skillIndex: 1,
      normal: _form,
      golden: _golden,
      bondIds: [sampleCoreBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_vic_2_a',
      goldenId: 'sample_vic_2_b',
      kind: AutochessPieceKind.normal,
      tier: 2,
      charId: 'char_185_frncat',
      name: '무스',
      normal: _form,
      golden: _golden,
      bondIds: [sampleTextStepsBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_solo_a',
      goldenId: 'sample_solo_b',
      kind: AutochessPieceKind.normal,
      tier: 2,
      charId: 'char_137_brownb',
      name: '비헌터',
      normal: _form,
      golden: _golden,
      bondIds: [sampleSoloBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_yan_4_a',
      goldenId: 'sample_yan_4_b',
      kind: AutochessPieceKind.normal,
      tier: 3,
      charId: 'char_308_swire',
      name: '스와이어',
      normal: _form,
      golden: _golden,
      bondIds: [sampleCoreBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_mani_a',
      goldenId: 'sample_mani_b',
      kind: AutochessPieceKind.normal,
      tier: 3,
      // An operator with forms: the piece is Amiya the Medic.
      charId: 'char_002_amiya',
      tmplId: 'char_1037_amiya3',
      name: '아미야',
      normal: _form,
      golden: _golden,
      bondIds: [sampleHarmonyBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_visi_a',
      goldenId: 'sample_visi_b',
      kind: AutochessPieceKind.normal,
      tier: 3,
      charId: 'char_187_ccheal',
      name: '가비알',
      normal: _form,
      golden: _golden,
      bondIds: [sampleDeckBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_yan_5_a',
      goldenId: 'sample_yan_5_b',
      kind: AutochessPieceKind.normal,
      tier: 4,
      charId: 'char_010_chen',
      moduleId: 'uniequip_002_chen',
      name: '첸',
      skillIndex: 2,
      normal: _form,
      golden: AutochessPieceForm(
        elite: 2,
        level: 90,
        skillLevel: 10,
        moduleLevel: 3,
      ),
      bondIds: [sampleCoreBond, sampleDeckBond],
      upgradeCount: 3,
    ),
    AutochessPiece(
      id: 'sample_diy_a',
      goldenId: 'sample_diy_b',
      kind: AutochessPieceKind.diy,
      tier: 5,
      name: '',
      normal: _form,
      golden: AutochessPieceForm(
        elite: 2,
        level: 70,
        skillLevel: 7,
        moduleLevel: 3,
      ),
      upgradeCount: 2,
    ),
    AutochessPiece(
      id: 'sample_yan_6_a',
      goldenId: 'sample_yan_6_b',
      kind: AutochessPieceKind.normal,
      tier: 6,
      charId: 'char_2015_dusk',
      name: '시',
      normal: _form,
      golden: _golden,
      bondIds: [sampleCoreBond, sampleSoloBond],
      upgradeCount: 2,
    ),
  ],
  bonds: [
    AutochessBond(
      id: sampleCoreBond,
      name: '염국',
      kind: AutochessBondKind.core,
      counts: [3],
      phases: AutochessPhases(
        kind: AutochessPhaseKind.people,
        counts: [3, 6],
      ),
      text: '[염국] 오퍼레이터의 공격력 <@ba.vup>+{0:0%}</>\n'
          '<전장에 서로 다른 [염국] 오퍼레이터 <@ba.vup>6</>명 배치> '
          '원소 손상 회복 속도 <@ba.vup>+{1:0.0%}</>',
      values: [
        AutochessTextValue(base: 0.23, perStack: 0.009, percent: true),
        AutochessTextValue(
          base: 0.1,
          perStack: 0.0125,
          max: 0.5,
          percent: true,
          decimals: 1,
        ),
      ],
      pieceIds: [
        'sample_yan_1_a',
        'sample_yan_2_a',
        'sample_yan_3_a',
        'sample_yan_4_a',
        'sample_yan_5_a',
        'sample_yan_6_a',
      ],
      order: 1,
    ),
    AutochessBond(
      id: sampleTextStepsBond,
      name: '빅토리아',
      kind: AutochessBondKind.core,
      counts: [3],
      text: '[빅토리아] 오퍼레이터의 초기 SP <@ba.vup>+{0:0}</>\n'
          '<전장에 서로 다른 [빅토리아] 오퍼레이터 <@ba.vup>6</>명 배치> '
          '공격력 <@ba.vup>+80%</>',
      values: [AutochessTextValue(base: 5, perStack: 0.22)],
      pieceIds: ['sample_vic_1_a', 'sample_vic_2_a'],
      order: 2,
    ),
    AutochessBond(
      id: sampleHarmonyBond,
      name: '조화',
      kind: AutochessBondKind.regular,
      counts: [1],
      text: '활성화 시 전장에 있는 핵심 맹약의 <@ba.vup>활성화 인원 수 +1</>',
      pieceIds: ['sample_mani_a'],
      order: 3,
    ),
    AutochessBond(
      id: sampleDeckBond,
      name: '예견',
      kind: AutochessBondKind.regular,
      counts: [2],
      scope: AutochessBondScope.boardAndDeck,
      phases: AutochessPhases(
        kind: AutochessPhaseKind.stacks,
        counts: [80, 150],
      ),
      text: '<중첩 수 <@ba.vup>10</>회당> 자금 <@ba.vup>2</> 획득\n'
          '정비 구역의 [예견] 오퍼레이터도 맹약 활성화 가능',
      pieceIds: ['sample_visi_a', 'sample_yan_5_a'],
      order: 4,
    ),
    AutochessBond(
      id: sampleSoloBond,
      name: '독행',
      kind: AutochessBondKind.regular,
      counts: [1, 2],
      rule: AutochessBondRule.below,
      text: '<전장에 [독행] 오퍼레이터 <@ba.vup>1</>명 배치> '
          '공격력 및 HP <@ba.vup>+60%</>',
      pieceIds: ['sample_solo_a', 'sample_yan_6_a'],
      order: 5,
    ),
    AutochessBond(
      id: sampleGoldenBond,
      name: '정예',
      kind: AutochessBondKind.regular,
      counts: [2],
      scope: AutochessBondScope.boardAllPieces,
      rule: AutochessBondRule.goldenAtLeast,
      phases: AutochessPhases(
        kind: AutochessPhaseKind.people,
        counts: [2, 5],
      ),
      text: '<전장에 정예화 오퍼레이터 <@ba.vup>2</>명 배치> '
          '정예화 오퍼레이터의 공격력 <@ba.vup>+30%</>',
      order: 6,
    ),
  ],
  items: [
    AutochessItem(
      id: sampleHammer,
      name: '빅토리아 해머',
      text: '공격력 <@ba.vup>+15%</>',
      goldenText: '공격력 <@ba.vup>+25%</>',
      kind: AutochessItemKind.equipment,
      tier: 1,
      price: 1,
      damaztiBondId: sampleTextStepsBond,
      fuseWithId: samplePlainItem,
      fuseResultId: sampleDamazti,
    ),
    AutochessItem(
      id: samplePlainItem,
      name: '비상 식량',
      text: 'HP <@ba.vup>+20%</>',
      goldenText: 'HP <@ba.vup>+40%</>',
      kind: AutochessItemKind.equipment,
      tier: 2,
      price: 2,
      fuseWithId: sampleHammer,
      fuseResultId: sampleDamazti,
    ),
    AutochessItem(
      id: sampleDamazti,
      name: '변형 구조체',
      text: '착용자가 추가 맹약 획득 (장착한 다른 장비에 따라 결정)',
      goldenText: '착용자가 추가 맹약 획득 (장착한 다른 장비에 따라 결정)',
      kind: AutochessItemKind.equipment,
      tier: 6,
      price: 3,
      givesBond: true,
    ),
    AutochessItem(
      id: sampleUsedUp,
      name: '긴급 지원금',
      text: '장착 즉시 파기, 자금 <@ba.vup>1</> 획득',
      goldenText: '장착 즉시 파기, 자금 <@ba.vup>3</> 획득',
      kind: AutochessItemKind.equipment,
      tier: 1,
      price: 1,
      usedUp: true,
    ),
    AutochessItem(
      id: sampleMagic,
      name: '교편',
      text: '사용 시 다음 전투에서 별도의 적 등장',
      goldenText: '',
      kind: AutochessItemKind.magic,
      tier: 6,
      inShop: false,
    ),
  ],
  bands: [
    AutochessBand(
      id: 'sample_band_amiya',
      name: '일치단결',
      text: '맹약이 3종 이상 활성화 시 모든 오퍼레이터의 공격력 <@ba.vup>+20%</>',
      totalHp: 25,
      modeIds: [sampleShortMode, sampleLongMode],
    ),
    AutochessBand(
      id: 'sample_band_yan',
      name: '염국의 벗',
      text: '[염국] 맹약의 중첩 수 <@ba.vup>+2</>',
      totalHp: 40,
      modeIds: [sampleLongMode],
      relatedBondIds: [sampleCoreBond],
      skills: [
        AutochessBandSkill(
          text: '[염국] 오퍼레이터 1명 획득',
          kind: 'ACTIVE',
          cost: 2,
          uses: 3,
          limit: 'ROUND_RESET',
        ),
      ],
    ),
  ],
  choices: [
    AutochessChoice(
      name: '물자 보급',
      type: 'EQUIP_FREE',
      text: '자금 소모 없이 장비를 획득할 수 있습니다.',
    ),
  ],
  bosses: [
    AutochessBoss(
      id: sampleBoss,
      enemyId: 'enemy_1559_vtlionk',
      handbookId: 'enemy_1559_vtlion',
      hpByMode: {sampleShortMode: 312048, sampleLongMode: 624096},
    ),
  ],
  enemies: {
    'FLY': [
      AutochessEnemy(
        enemyId: 'enemy_1041_lazerd',
        firstHalf: true,
        escortIds: ['enemy_10083_hlbird'],
        eliteEscortIds: ['enemy_1005_yokai_2'],
      ),
    ],
    'INVISIBLE': [AutochessEnemy(enemyId: 'enemy_1024_mortar')],
  },
  enemyTypes: [
    AutochessEnemyType(id: 'FLY', name: '비행', description: '공중으로 이동'),
    AutochessEnemyType(id: 'INVISIBLE', name: '은신'),
  ],
  standIns: [
    AutochessStandIn(
      enemyId: 'enemy_1422_lrsldr',
      kind: AutochessStandInKind.normal,
    ),
    AutochessStandIn(
      enemyId: 'enemy_1427_lrnazg',
      kind: AutochessStandInKind.elite,
    ),
    AutochessStandIn(
      enemyId: 'enemy_1042_frostd',
      kind: AutochessStandInKind.elite,
      air: true,
    ),
  ],
  stages: [
    AutochessStage(
      id: 'act2autochess_m01',
      levelId: 'Activities/ACT2AUTOCHESS/level_act2autochess_m01',
      modeIds: [sampleShortMode, sampleLongMode],
    ),
    AutochessStage(
      id: 'act2autochess_m02',
      levelId: 'Activities/ACT2AUTOCHESS/level_act2autochess_m02',
      modeIds: [sampleLongMode],
    ),
  ],
  rewards: [
    AutochessReward(
      level: 1,
      points: 100,
      itemId: '4001',
      itemType: 'GOLD',
      count: 10000,
    ),
    AutochessReward(
      level: 2,
      points: 200,
      itemId: '30013',
      itemType: 'MATERIAL',
      count: 2,
    ),
  ],
  shop: [
    AutochessShopGood(
      itemId: '30012',
      itemType: 'MATERIAL',
      count: 5,
      price: 40,
      stock: 10,
    ),
  ],
  shopPrizes: [
    AutochessReward(
      points: 3000,
      itemId: 'sample_prize',
      itemType: 'FURN',
      name: '동전 인형',
      count: 1,
    ),
  ],
);

const sampleCoreBond = 'yanShip';
const sampleTextStepsBond = 'victoriaShip';
const sampleHarmonyBond = 'maniShip';
const sampleDeckBond = 'visiShip';
const sampleSoloBond = 'soloShip';
const sampleGoldenBond = 'suntShip';

const sampleHammer = 'sample_hammer';
const samplePlainItem = 'sample_food';
const sampleDamazti = 'sample_damazti';
const sampleMagic = 'sample_magic';

/// Destroyed when it is put on.
const sampleUsedUp = 'sample_used_up';

const sampleBoss = 'boss_1';

/// 9 rounds, the boss in the last one.
const sampleShortMode = 'mode_single_funny';

/// 15 rounds, a choice of battles in the last two.
const sampleLongMode = 'mode_multi_normal';

const autochessSampleInfo = AutochessSeasonInfo(
  id: 'act2autochess',
  name: '위수 협의: 맹약',
  // 2026-08-20 to 2026-10-01.
  startTime: 1787209200,
  endTime: 1790794799,
);

/// The sample, an older season of the same name and one only a region ahead
/// has.
const autochessSampleIndex = AutochessIndex(
  seasons: [
    AutochessSeasonInfo(
      id: 'act3autochess',
      name: '卫戍协议:规程',
      // 2026-11-08.
      startTime: 1794124800,
      unreleasedSource: 'cn',
    ),
    autochessSampleInfo,
    AutochessSeasonInfo(
      id: 'act1autochess',
      name: '위수 협의: 맹약',
      // 2026-04-28 to 2026-05-25.
      startTime: 1777359600,
      endTime: 1779735599,
    ),
  ],
);

/// Publishes the sample in [packs] for [region]: the index and its one
/// season with data.
void putAutochessSample(
  FakePackService packs, {
  RegionCode region = RegionCode.kr,
}) {
  packs
    ..put(
      region,
      autochessPack,
      const AutochessData(index: autochessSampleIndex),
      shard: AutochessData.indexShard,
    )
    ..put(
      region,
      autochessPack,
      const AutochessData(season: autochessSampleSeason),
      shard: autochessSampleInfo.id,
    );
}

const _form = AutochessPieceForm(elite: 1, level: 50, skillLevel: 4);
const _golden = AutochessPieceForm(elite: 2, level: 70, skillLevel: 7);

const _levels = 'Activities/ACT2AUTOCHESS/level_act2autochess';

const _shortMode = AutochessMode(
  id: sampleShortMode,
  name: '표준 시뮬레이션',
  code: 'AC-1',
  description: '비교적 짧은 시뮬레이션',
  effects: ['작전을 빨리 완수 가능', '일반적인 보상'],
  type: AutochessModeType.single,
  difficulty: AutochessDifficulty.funny,
  bondIds: [
    sampleCoreBond,
    sampleHarmonyBond,
    sampleSoloBond,
    sampleGoldenBond,
  ],
  // The only one of its type: nothing invisible comes in this mode.
  inactiveEnemyIds: ['enemy_1024_mortar'],
  rounds: [
    AutochessRound(number: 1, battles: [_battle1]),
    AutochessRound(number: 2, battles: [_battle2]),
    AutochessRound(number: 3, battles: [_battle1]),
    AutochessRound(number: 4, battles: [_battle2]),
    AutochessRound(number: 5, battles: [_battle1]),
    AutochessRound(number: 6, battles: [_battle2]),
    AutochessRound(number: 7, battles: [_battle1]),
    AutochessRound(number: 8, battles: [_battle2]),
    AutochessRound(number: 9, battles: [_bossBattle]),
  ],
  shopLevels: _shopLevels,
);

const _longMode = AutochessMode(
  id: sampleLongMode,
  name: '연합 방어',
  code: 'AC-M-2',
  description: '함께 싸우는 시뮬레이션',
  type: AutochessModeType.multi,
  difficulty: AutochessDifficulty.normal,
  difficultyText: '+13',
  factor: 1.2,
  bondIds: [
    sampleCoreBond,
    sampleTextStepsBond,
    sampleHarmonyBond,
    sampleDeckBond,
    sampleSoloBond,
    sampleGoldenBond,
  ],
  rounds: [
    AutochessRound(number: 1, battles: [_battle1]),
    AutochessRound(number: 2, battles: [_battle2]),
    AutochessRound(number: 3, battles: [_battle1]),
    AutochessRound(number: 4, battles: [_battle2]),
    AutochessRound(number: 5, battles: [_battle1]),
    AutochessRound(number: 6, battles: [_battle2]),
    AutochessRound(number: 7, battles: [_battle1]),
    AutochessRound(number: 8, battles: [_battle2]),
    AutochessRound(number: 9, battles: [_battle1]),
    AutochessRound(number: 10, battles: [_battle2]),
    AutochessRound(number: 11, battles: [_battle1]),
    AutochessRound(number: 12, battles: [_battle2]),
    AutochessRound(number: 13, battles: [_battle1]),
    AutochessRound(number: 14, battles: [_bossBattle, _bossBattleElsewhere]),
    AutochessRound(number: 15, battles: [_bossBattle]),
  ],
  shopLevels: _shopLevels,
);

const _battle1 = AutochessBattle(levelId: '${_levels}_b01');
const _battle2 = AutochessBattle(levelId: '${_levels}_b02');
const _bossBattle =
    AutochessBattle(levelId: '${_levels}_b11', bossId: sampleBoss);

/// A level file of the season before.
const _bossBattleElsewhere = AutochessBattle(
  levelId: 'Activities/ACT1AUTOCHESS/level_act1autochess_b12',
  bossId: sampleBoss,
);

const _shopLevels = [
  AutochessShopLevel(level: 1, upgradePrice: 5, pieceCount: 3, itemCount: 1),
  AutochessShopLevel(level: 2, upgradePrice: 7, pieceCount: 4, itemCount: 1),
  AutochessShopLevel(level: 3, upgradePrice: 0, pieceCount: 5, itemCount: 2),
];
