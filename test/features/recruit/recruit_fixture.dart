import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/recruit_data.dart';

/// Public recruitment of the KR server, cut down by hand to 36 of its 158
/// operators: every tag, every rarity, and the cases the rules turn on
/// (robots, starters, the two tags that force a rarity). Ids, rarities and
/// tags are the real ones; the three time bands are the table's.
const recruitFixture = RecruitData(
  tags: [
    RecruitTag(id: 1, name: '가드', group: 1),
    RecruitTag(id: 2, name: '스나이퍼', group: 2),
    RecruitTag(id: 3, name: '디펜더', group: 3),
    RecruitTag(id: 4, name: '메딕', group: 4),
    RecruitTag(id: 5, name: '서포터', group: 5),
    RecruitTag(id: 6, name: '캐스터', group: 6),
    RecruitTag(id: 7, name: '스페셜리스트', group: 7),
    RecruitTag(id: 8, name: '뱅가드', group: 8),
    RecruitTag(id: 9, name: '근거리', group: 9),
    RecruitTag(id: 10, name: '원거리', group: 10),
    RecruitTag(id: 11, name: '고급 특별 채용', group: 11),
    RecruitTag(id: 12, name: '제어형', group: 12),
    RecruitTag(id: 13, name: '누커', group: 13),
    RecruitTag(id: 14, name: '특별 채용', group: 14),
    RecruitTag(id: 15, name: '힐링', group: 15),
    RecruitTag(id: 16, name: '지원', group: 16),
    RecruitTag(id: 17, name: '신입', group: 17),
    RecruitTag(id: 18, name: '코스트+', group: 18),
    RecruitTag(id: 19, name: '딜러', group: 19),
    RecruitTag(id: 20, name: '생존형', group: 20),
    RecruitTag(id: 21, name: '범위공격', group: 21),
    RecruitTag(id: 22, name: '방어형', group: 22),
    RecruitTag(id: 23, name: '감속', group: 23),
    RecruitTag(id: 24, name: '디버프', group: 24),
    RecruitTag(id: 25, name: '쾌속부활', group: 25),
    RecruitTag(id: 26, name: '강제이동', group: 26),
    RecruitTag(id: 27, name: '소환', group: 27),
    RecruitTag(id: 28, name: '로봇', group: 28),
    RecruitTag(id: 29, name: '원소', group: 29),
  ],
  pool: [
    // Lancet-2
    RecruitPoolEntry(
      operatorId: 'char_285_medic2',
      rarity: 1,
      tagIds: [4, 10, 15, 28],
    ),
    // Castle-3
    RecruitPoolEntry(
      operatorId: 'char_286_cast3',
      rarity: 1,
      tagIds: [1, 9, 16, 28],
    ),
    // THRM-EX
    RecruitPoolEntry(
      operatorId: 'char_376_therex',
      rarity: 1,
      tagIds: [7, 9, 13, 28],
    ),
    // PhonoR-0
    RecruitPoolEntry(
      operatorId: 'char_4136_phonor',
      rarity: 1,
      tagIds: [5, 10, 28, 29],
    ),
    // 야토
    RecruitPoolEntry(
      operatorId: 'char_502_nblade',
      rarity: 2,
      tagIds: [8, 9, 17],
    ),
    // 레인저
    RecruitPoolEntry(
      operatorId: 'char_503_rang',
      rarity: 2,
      tagIds: [2, 10, 17],
    ),
    // 12F
    RecruitPoolEntry(
      operatorId: 'char_009_12fce',
      rarity: 2,
      tagIds: [6, 10, 17],
    ),
    // 팽
    RecruitPoolEntry(
      operatorId: 'char_123_fang',
      rarity: 3,
      tagIds: [8, 9, 18],
    ),
    // 멜란사
    RecruitPoolEntry(
      operatorId: 'char_208_melan',
      rarity: 3,
      tagIds: [1, 9, 19, 20],
    ),
    // 포푸카
    RecruitPoolEntry(
      operatorId: 'char_281_popka',
      rarity: 3,
      tagIds: [1, 9, 20, 21],
    ),
    // 스팟
    RecruitPoolEntry(
      operatorId: 'char_284_spot',
      rarity: 3,
      tagIds: [3, 9, 15, 22],
    ),
    // 크루스
    RecruitPoolEntry(
      operatorId: 'char_124_kroos',
      rarity: 3,
      tagIds: [2, 10, 19],
    ),
    // 라바
    RecruitPoolEntry(
      operatorId: 'char_121_lava',
      rarity: 3,
      tagIds: [6, 10, 21],
    ),
    // 안셀
    RecruitPoolEntry(
      operatorId: 'char_212_ansel',
      rarity: 3,
      tagIds: [4, 10, 15],
    ),
    // 오키드
    RecruitPoolEntry(
      operatorId: 'char_278_orchid',
      rarity: 3,
      tagIds: [5, 10, 23],
    ),
    // 메이
    RecruitPoolEntry(
      operatorId: 'char_133_mm',
      rarity: 4,
      tagIds: [2, 10, 19, 23],
    ),
    // 머틀
    RecruitPoolEntry(
      operatorId: 'char_151_myrtle',
      rarity: 4,
      tagIds: [8, 9, 15, 18],
    ),
    // 도베르만
    RecruitPoolEntry(
      operatorId: 'char_130_doberm',
      rarity: 4,
      tagIds: [1, 9, 16, 19],
    ),
    // 커터
    RecruitPoolEntry(
      operatorId: 'char_301_cutter',
      rarity: 4,
      tagIds: [1, 9, 13, 19],
    ),
    // 그라벨
    RecruitPoolEntry(
      operatorId: 'char_237_gravel',
      rarity: 4,
      tagIds: [7, 9, 22, 25],
    ),
    // 로프
    RecruitPoolEntry(
      operatorId: 'char_236_rope',
      rarity: 4,
      tagIds: [7, 9, 26],
    ),
    // 퍼퓨머
    RecruitPoolEntry(
      operatorId: 'char_181_flower',
      rarity: 4,
      tagIds: [4, 10, 15],
    ),
    // 굼
    RecruitPoolEntry(
      operatorId: 'char_196_sunbr',
      rarity: 4,
      tagIds: [3, 9, 15, 22],
    ),
    // 어스스피릿
    RecruitPoolEntry(
      operatorId: 'char_183_skgoat',
      rarity: 4,
      tagIds: [5, 10, 23],
    ),
    // 프틸롭시스
    RecruitPoolEntry(
      operatorId: 'char_128_plosis',
      rarity: 5,
      tagIds: [4, 10, 14, 15, 16],
    ),
    // 텍사스
    RecruitPoolEntry(
      operatorId: 'char_102_texas',
      rarity: 5,
      tagIds: [8, 9, 12, 14, 18],
    ),
    // 인드라
    RecruitPoolEntry(
      operatorId: 'char_155_tiger',
      rarity: 5,
      tagIds: [1, 9, 14, 19, 20],
    ),
    // 블루포이즌
    RecruitPoolEntry(
      operatorId: 'char_129_bluep',
      rarity: 5,
      tagIds: [2, 10, 14, 19],
    ),
    // 메이어
    RecruitPoolEntry(
      operatorId: 'char_242_otter',
      rarity: 5,
      tagIds: [5, 10, 12, 14, 27],
    ),
    // 레드
    RecruitPoolEntry(
      operatorId: 'char_144_red',
      rarity: 5,
      tagIds: [7, 9, 12, 14, 25],
    ),
    // 리스캄
    RecruitPoolEntry(
      operatorId: 'char_107_liskam',
      rarity: 5,
      tagIds: [3, 9, 14, 19, 22],
    ),
    // 프라마닉스
    RecruitPoolEntry(
      operatorId: 'char_174_slbell',
      rarity: 5,
      tagIds: [5, 10, 14, 24],
    ),
    // 엑시아
    RecruitPoolEntry(
      operatorId: 'char_103_angel',
      rarity: 6,
      tagIds: [2, 10, 11, 19],
    ),
    // 시즈
    RecruitPoolEntry(
      operatorId: 'char_112_siege',
      rarity: 6,
      tagIds: [8, 9, 11, 18, 19],
    ),
    // 샤이닝
    RecruitPoolEntry(
      operatorId: 'char_147_shining',
      rarity: 6,
      tagIds: [4, 10, 11, 15, 16],
    ),
    // 사리아
    RecruitPoolEntry(
      operatorId: 'char_202_demkni',
      rarity: 6,
      tagIds: [3, 9, 11, 15, 16, 22],
    ),
  ],
  bands: [
    RecruitBand(minMinutes: 10, maxMinutes: 230, minRarity: 1, maxRarity: 4),
    RecruitBand(minMinutes: 240, maxMinutes: 450, minRarity: 2, maxRarity: 5),
    RecruitBand(minMinutes: 460, maxMinutes: 540, minRarity: 3, maxRarity: 5),
  ],
  specialTagRarities: {
    11: [6],
    14: [5],
  },
);

/// The operators the CN server's recruitment returns and the KR one does not
/// yet, with their real rarities and tags.
const recruitComingFixture = [
  // 로베르타
  RecruitPoolEntry(
    operatorId: 'char_484_robrta',
    rarity: 4,
    tagIds: [5, 9, 16, 22],
  ),
  // 라 플루마
  RecruitPoolEntry(
    operatorId: 'char_421_crow',
    rarity: 5,
    tagIds: [1, 9, 14, 19],
  ),
  // 멀베리
  RecruitPoolEntry(
    operatorId: 'char_473_mberry',
    rarity: 5,
    tagIds: [4, 10, 14, 15],
  ),
  // 사일라흐
  RecruitPoolEntry(
    operatorId: 'char_479_sleach',
    rarity: 6,
    tagIds: [8, 9, 11, 16, 18],
  ),
  // 미즈키
  RecruitPoolEntry(
    operatorId: 'char_437_mizuki',
    rarity: 6,
    tagIds: [7, 9, 11, 12, 19],
  ),
];

/// The operators of [recruitFixture] and [recruitComingFixture] as the
/// operator service lists them.
final recruitFixtureOperators = [
  for (final (id, name, rarity, profession) in _operators)
    OperatorSummary(
      id: id,
      name: name,
      rarity: rarity,
      profession: profession,
      branch: '',
      thumbnailHue: 0,
    ),
];

const _operators = [
  ('char_285_medic2', 'Lancet-2', 1, 'Medic'),
  ('char_286_cast3', 'Castle-3', 1, 'Guard'),
  ('char_376_therex', 'THRM-EX', 1, 'Specialist'),
  ('char_4136_phonor', 'PhonoR-0', 1, 'Supporter'),
  ('char_502_nblade', '야토', 2, 'Vanguard'),
  ('char_503_rang', '레인저', 2, 'Sniper'),
  ('char_009_12fce', '12F', 2, 'Caster'),
  ('char_123_fang', '팽', 3, 'Vanguard'),
  ('char_208_melan', '멜란사', 3, 'Guard'),
  ('char_281_popka', '포푸카', 3, 'Guard'),
  ('char_284_spot', '스팟', 3, 'Defender'),
  ('char_124_kroos', '크루스', 3, 'Sniper'),
  ('char_121_lava', '라바', 3, 'Caster'),
  ('char_212_ansel', '안셀', 3, 'Medic'),
  ('char_278_orchid', '오키드', 3, 'Supporter'),
  ('char_133_mm', '메이', 4, 'Sniper'),
  ('char_151_myrtle', '머틀', 4, 'Vanguard'),
  ('char_130_doberm', '도베르만', 4, 'Guard'),
  ('char_301_cutter', '커터', 4, 'Guard'),
  ('char_237_gravel', '그라벨', 4, 'Specialist'),
  ('char_236_rope', '로프', 4, 'Specialist'),
  ('char_181_flower', '퍼퓨머', 4, 'Medic'),
  ('char_196_sunbr', '굼', 4, 'Defender'),
  ('char_183_skgoat', '어스스피릿', 4, 'Supporter'),
  ('char_128_plosis', '프틸롭시스', 5, 'Medic'),
  ('char_102_texas', '텍사스', 5, 'Vanguard'),
  ('char_155_tiger', '인드라', 5, 'Guard'),
  ('char_129_bluep', '블루포이즌', 5, 'Sniper'),
  ('char_242_otter', '메이어', 5, 'Supporter'),
  ('char_144_red', '레드', 5, 'Specialist'),
  ('char_107_liskam', '리스캄', 5, 'Defender'),
  ('char_174_slbell', '프라마닉스', 5, 'Supporter'),
  ('char_103_angel', '엑시아', 6, 'Sniper'),
  ('char_112_siege', '시즈', 6, 'Vanguard'),
  ('char_147_shining', '샤이닝', 6, 'Medic'),
  ('char_202_demkni', '사리아', 6, 'Defender'),
  ('char_484_robrta', '로베르타', 4, 'Supporter'),
  ('char_421_crow', '라 플루마', 5, 'Guard'),
  ('char_473_mberry', '멀베리', 5, 'Medic'),
  ('char_479_sleach', '사일라흐', 6, 'Vanguard'),
  ('char_437_mizuki', '미즈키', 6, 'Specialist'),
];
