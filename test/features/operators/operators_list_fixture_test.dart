import 'dart:convert';

import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sixteen operators of the KR snapshot (schema 10, game data 53.2.0 with
/// the CN 80.4.0 operators KR has not released), trimmed by hand to what
/// the list reads: the summary fields, the skill and talent names of each
/// detail, and the reference names of the factions and branches they use.
/// They cover a team under a nation, a group under a nation, a group and a
/// team without a nation, every obtain flag, the three mechanic tags, an
/// operator without modules and two unreleased ones (one of a branch KR has
/// no name for).
///
/// The other operator list tests import this file; its own test only checks
/// that the fixture still parses into what they expect.
const operatorsListFixtureJson = r'''
{
  "operators": [
    {"id":"char_4241_renatu","name":"初旬","codename":"Renature","rarity":5,"profession":"Medic","branch":"주술 메딕","teams":[],"nations":["빅토리아"],"groups":[],"baTags":["속박"],"baApplied":["ba.root"],"thumbnailHue":22,"releaseOrder":451,"unreleasedSource":"cn","tags":["힐링","딜러"],"facets":{"position":"RANGED","subProfessionId":"incantationmedic","nationId":"victoria","damageKind":"MAGICAL","moduleTypes":["X"],"maxHp":1400,"maxAtk":550,"maxDef":100,"maxCost":19,"obtainApproach":"活动获得"},"skills":["无接触救助","标志重捕法"],"talents":["新编大百科全书"]},
    {"id":"char_4240_roland","name":"罗兰","codename":"Roland","rarity":5,"profession":"Sniper","branch":"阵地射手","teams":[],"nations":["빅토리아"],"groups":[],"baTags":[],"baApplied":[],"thumbnailHue":6,"releaseOrder":450,"unreleasedSource":"cn","tags":["딜러","소환"],"facets":{"position":"RANGED","subProfessionId":"mechanizedrifleman","nationId":"victoria","damageKind":"PHYSICAL","maxHp":1523,"maxAtk":829,"maxDef":115,"maxCost":10,"obtainApproach":"招募寻访","isSummoner":true},"skills":["循心之所向","行无涯之路"],"talents":["迷途的引路人"]},
    {"id":"char_1035_wisdel","name":"위셔델","codename":"Wiš'adel","rarity":6,"profession":"Sniper","branch":"투척수","teams":[],"nations":[],"groups":["바벨"],"baTags":["기절","위장","과부하"],"baApplied":["ba.stun","ba.camou","ba.overdrive"],"thumbnailHue":13,"releaseOrder":334,"tags":["딜러"],"facets":{"position":"RANGED","subProfessionId":"bombarder","groupId":"babel","damageKind":"PHYSICAL","moduleTypes":["X"],"maxHp":1888,"maxAtk":687,"maxDef":256,"maxCost":25,"obtainApproach":"인재 채용","isSummoner":true,"hasAmmoSkill":true},"skills":["국부적 청산","가득한 복수심","작열하는 여명"],"talents":["선물","레버넌트의 잔천"]},
    {"id":"char_4088_hodrer","name":"외드레르","codename":"Hoederer","rarity":6,"profession":"Guard","branch":"대검사","teams":[],"nations":[],"groups":["바벨"],"baTags":["기절","속박","가호"],"baApplied":["ba.stun","ba.protect"],"thumbnailHue":20,"releaseOrder":309,"tags":["딜러"],"facets":{"position":"MELEE","subProfessionId":"crusher","groupId":"babel","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":5988,"maxAtk":1576,"maxCost":24,"obtainApproach":"인재 채용"},"skills":["꺼지지 않는 칼날의 불","잿불의 중임","죽음의 연기"],"talents":["적시 출격","잔불의 망토"]},
    {"id":"char_322_lmlee","name":"리","codename":"Lee","rarity":6,"profession":"Specialist","branch":"상인","teams":["리 탐정사무소"],"nations":["염-용문"],"groups":[],"baTags":["기절","빙결"],"baApplied":["ba.stun"],"thumbnailHue":202,"releaseOrder":228,"tags":["쾌속부활","생존형","딜러"],"facets":{"position":"MELEE","subProfessionId":"merchant","nationId":"lungmen","teamId":"lee","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":2427,"maxAtk":789,"maxDef":465,"maxCost":9,"obtainApproach":"인재 채용","kernel":true},"skills":["일벌백계","축귀벽사","귀빈내방"],"talents":["화기생재","유비무환"]},
    {"id":"char_003_kalts","name":"켈시","codename":"Kal'tsit","rarity":6,"profession":"Medic","branch":"메딕","teams":[],"nations":["로도스 아일랜드"],"groups":[],"baTags":["기절","연동"],"baApplied":["ba.stun"],"thumbnailHue":214,"releaseOrder":195,"tags":["소환","힐링"],"facets":{"position":"RANGED","subProfessionId":"physician","nationId":"rhodes","damageKind":"HEAL","moduleTypes":["A","X","Y"],"hasSpecialModule":true,"maxHp":1633,"maxAtk":490,"maxDef":215,"maxCost":20,"obtainApproach":"인재 채용","recruitable":true,"kernel":true,"isSummoner":true},"skills":["명령: 구조 보강","명령: 전술 협동","명령: 용해"],"talents":["Mon3tr","비파괴 재구성"]},
    {"id":"char_456_ash","name":"Ash","codename":"Ash","rarity":6,"profession":"Sniper","branch":"명사수","teams":["레인보우 팀"],"nations":[],"groups":[],"baTags":["기절"],"baApplied":["ba.stun"],"thumbnailHue":359,"releaseOrder":187,"tags":["딜러"],"facets":{"position":"RANGED","subProfessionId":"fastshot","teamId":"rainbow","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":1689,"maxAtk":534,"maxDef":169,"maxCost":14,"obtainApproach":"인재 채용","limited":true,"hasAmmoSkill":true},"skills":["지원 사격","강습 전술","파괴탄"],"talents":["보조 장비","돌격 전문가"]},
    {"id":"char_293_thorns","name":"쏜즈","codename":"Thorns","rarity":6,"profession":"Guard","branch":"로드","teams":[],"nations":["이베리아"],"groups":[],"baTags":["신경 손상·아군"],"baApplied":["ba.dt.neural2"],"thumbnailHue":352,"releaseOrder":156,"tags":["딜러","방어형"],"facets":{"position":"MELEE","subProfessionId":"lord","nationId":"iberia","damageKind":"PHYSICAL","moduleTypes":["D","X"],"maxHp":2612,"maxAtk":711,"maxDef":402,"maxCost":20,"obtainApproach":"인재 채용","recruitable":true,"kernel":true},"skills":["공격 강화 γ","호신용 가시","데스트레자"],"talents":["신경 부식","고향 땅의 파도소리"]},
    {"id":"char_2014_nian","name":"니엔","codename":"Nian","rarity":6,"profession":"Defender","branch":"프로텍터","teams":[],"nations":["염"],"groups":["염-쉐이"],"baTags":["실드","저항"],"baApplied":["ba.shield"],"thumbnailHue":145,"releaseOrder":123,"tags":["방어형","지원"],"facets":{"position":"MELEE","subProfessionId":"protector","nationId":"yan","groupId":"sui","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":3699,"maxAtk":619,"maxDef":726,"maxCost":23,"obtainApproach":"인재 채용"},"skills":["달아오른 주석","동의 인장","철의 방어"],"talents":["적갑성산","간명가감"]},
    {"id":"char_248_mgllan","name":"마젤란","codename":"Magallan","rarity":6,"profession":"Supporter","branch":"소환사","teams":[],"nations":["컬럼비아"],"groups":["라인 랩"],"baTags":["은신","정지","속박"],"baApplied":["ba.invisible","ba.sluggish","ba.root"],"thumbnailHue":317,"releaseOrder":110,"tags":["지원","감속","딜러"],"facets":{"position":"RANGED","subProfessionId":"summoner","nationId":"columbia","groupId":"rhine","damageKind":"MAGICAL","moduleTypes":["X","Y"],"maxHp":1103,"maxAtk":469,"maxDef":140,"maxCost":12,"obtainApproach":"인재 채용","recruitable":true,"kernel":true,"isSummoner":true},"skills":["고효율 냉각 모드","레이저 채굴 모드","무장 타격 모드"],"talents":["드론 - 드래곤플라이","광학장치"]},
    {"id":"char_285_medic2","name":"Lancet-2","codename":"Lancet-2","rarity":1,"profession":"Medic","branch":"메딕","teams":[],"nations":["로도스 아일랜드"],"groups":[],"baTags":[],"baApplied":[],"thumbnailHue":247,"releaseOrder":74,"tags":["로봇","힐링"],"facets":{"position":"RANGED","subProfessionId":"physician","nationId":"rhodes","damageKind":"HEAL","maxHp":435,"maxAtk":70,"maxDef":27,"maxCost":3,"obtainApproach":"인재 채용","recruitable":true},"skills":[],"talents":["응급 스프레이 I","응급 스프레이 II","응급 스프레이 III","응급 스프레이 IV","응급 스프레이 V","응급 스프레이 VI"]},
    {"id":"char_002_amiya","name":"아미야","codename":"Amiya","rarity":5,"profession":"Caster","branch":"코어 캐스터","teams":[],"nations":["로도스 아일랜드"],"groups":[],"baTags":["기절"],"baApplied":["ba.stun"],"thumbnailHue":199,"releaseOrder":67,"tags":["딜러"],"facets":{"position":"RANGED","subProfessionId":"corecaster","nationId":"rhodes","damageKind":"MAGICAL","moduleTypes":["X","Y"],"maxHp":1480,"maxAtk":612,"maxDef":121,"maxCost":20,"obtainApproach":"메인 스토리"},"skills":["전술 영창 γ","스피릿 버스트","키메라"],"talents":["？？？","감정 흡수"]},
    {"id":"char_103_angel","name":"엑시아","codename":"Exusiai","rarity":6,"profession":"Sniper","branch":"명사수","teams":[],"nations":["염-용문"],"groups":["펭귄 로지스틱스"],"baTags":[],"baApplied":[],"thumbnailHue":191,"releaseOrder":40,"tags":["딜러"],"facets":{"position":"RANGED","subProfessionId":"fastshot","nationId":"lungmen","groupId":"penguin","damageKind":"PHYSICAL","moduleTypes":["X","Y"],"maxHp":1673,"maxAtk":540,"maxDef":161,"maxCost":14,"obtainApproach":"인재 채용","recruitable":true,"kernel":true},"skills":["어설트 모드","슈팅 모드","과부하 모드"],"talents":["쾌속장전","천사의 축복"]},
    {"id":"char_102_texas","name":"텍사스","codename":"Texas","rarity":5,"profession":"Vanguard","branch":"척후병","teams":[],"nations":["염-용문"],"groups":["펭귄 로지스틱스"],"baTags":["기절"],"baApplied":["ba.stun"],"thumbnailHue":220,"releaseOrder":39,"tags":["코스트+","제어형"],"facets":{"position":"MELEE","subProfessionId":"pioneer","nationId":"lungmen","groupId":"penguin","damageKind":"PHYSICAL","moduleTypes":["Y"],"maxHp":1950,"maxAtk":500,"maxDef":343,"maxCost":13,"obtainApproach":"인재 채용, 인턴 임무","recruitable":true,"kernel":true},"skills":["돌격 지령 γ","검의 비"],"talents":["전술 배송"]},
    {"id":"char_101_sora","name":"소라","codename":"Sora","rarity":5,"profession":"Supporter","branch":"음유시인","teams":[],"nations":["염-용문"],"groups":["펭귄 로지스틱스"],"baTags":["격려","수면"],"baApplied":["ba.inspire","ba.sleep"],"thumbnailHue":107,"releaseOrder":38,"tags":["지원","힐링"],"facets":{"position":"RANGED","subProfessionId":"bard","nationId":"lungmen","groupId":"penguin","damageKind":"NONE","moduleTypes":["X"],"maxHp":1356,"maxAtk":335,"maxDef":238,"maxCost":7,"obtainApproach":"인재 채용","kernel":true},"skills":["자장가","전투의 노래"],"talents":["앙코르"]},
    {"id":"char_500_noirc","name":"느와르 코르네","codename":"Noir Corne","rarity":2,"profession":"Defender","branch":"프로텍터","teams":["작전팀 A4"],"nations":["로도스 아일랜드"],"groups":[],"baTags":[],"baApplied":[],"thumbnailHue":212,"releaseOrder":1,"tags":["신입"],"facets":{"position":"MELEE","subProfessionId":"protector","nationId":"rhodes","teamId":"action4","damageKind":"PHYSICAL","maxHp":1670,"maxAtk":240,"maxDef":315,"maxCost":14,"obtainApproach":"인재 채용","recruitable":true},"skills":[],"talents":["장갑 개량"]}
  ],
  "reference": {
    "powers": {"rhodes":{"name":"로도스 아일랜드","order":1},"yan":{"name":"염","order":2},"lungmen":{"name":"염-용문","order":3},"columbia":{"name":"컬럼비아","order":6},"iberia":{"name":"이베리아","order":8},"victoria":{"name":"빅토리아","order":20},"babel":{"name":"바벨","level":1,"order":23},"penguin":{"name":"펭귄 로지스틱스","level":1,"order":29},"rhine":{"name":"라인 랩","level":1,"order":31},"sui":{"name":"염-쉐이","level":1,"order":33},"action4":{"name":"작전팀 A4","level":2,"order":36},"lee":{"name":"리 탐정사무소","level":2,"order":43},"rainbow":{"name":"레인보우 팀","level":2,"order":44}},
    "subProfessions": {"pioneer":{"name":"척후병","damageKind":"PHYSICAL"},"lord":{"name":"로드","damageKind":"PHYSICAL"},"protector":{"name":"프로텍터","damageKind":"PHYSICAL"},"fastshot":{"name":"명사수","damageKind":"PHYSICAL"},"bombarder":{"name":"투척수","damageKind":"PHYSICAL"},"corecaster":{"name":"코어 캐스터","damageKind":"MAGICAL"},"physician":{"name":"메딕","damageKind":"HEAL"},"bard":{"name":"음유시인","damageKind":"NONE"},"summoner":{"name":"소환사","damageKind":"MAGICAL"},"merchant":{"name":"상인","damageKind":"PHYSICAL"},"incantationmedic":{"name":"주술 메딕","damageKind":"MAGICAL"},"crusher":{"name":"대검사","damageKind":"PHYSICAL"},"mechanizedrifleman":{"name":"阵地射手","damageKind":"PHYSICAL"}}
  }
}
''';

Map<String, Object?> _fixture() =>
    jsonDecode(operatorsListFixtureJson) as Map<String, Object?>;

List<Map<String, Object?>> _fixtureOperators() => [
      for (final entry in _fixture()['operators'] as List)
        (entry as Map).cast<String, Object?>(),
    ];

/// The fixture's operators, newest first as a snapshot lists them.
List<OperatorSummary> fixtureOperators() =>
    [for (final json in _fixtureOperators()) OperatorSummary.fromJson(json)];

/// The fixture's skill and talent names by operator id.
Map<String, OperatorSearchNames> fixtureSearchNames() => {
      for (final json in _fixtureOperators())
        json['id'] as String: OperatorSearchNames(
          skills: (json['skills'] as List).cast<String>(),
          talents: (json['talents'] as List).cast<String>(),
        ),
    };

/// The faction and branch names the fixture's operators use.
RegionReference fixtureReference() =>
    RegionReference.fromJson(_fixture()['reference']);

void main() {
  test('the operator list fixture parses', () {
    final operators = fixtureOperators();
    expect(operators, hasLength(16));
    expect(operators.map((operator) => operator.id).toSet(), hasLength(16));
    expect(operators.where((operator) => operator.isUnreleased), hasLength(2));
    // Newest first, as the snapshot keeps them.
    expect(
      [for (final operator in operators) operator.releaseOrder],
      orderedEquals(
        [for (final operator in operators) operator.releaseOrder]
          ..sort((a, b) => b.compareTo(a)),
      ),
    );
    final names = fixtureSearchNames();
    expect(names.keys.toSet(), {for (final o in operators) o.id});
    expect(names['char_002_amiya']!.skills, isNotEmpty);
    final reference = fixtureReference();
    for (final operator in operators) {
      final facets = operator.facets;
      expect(reference.subProfessions, contains(facets.subProfessionId));
      for (final id in [facets.nationId, facets.groupId, facets.teamId]) {
        if (id != null) {
          expect(reference.powers, contains(id));
        }
      }
    }
  });
}
