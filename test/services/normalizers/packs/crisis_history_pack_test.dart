import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/crisis_history.dart';
import 'package:arknight_nexus/raw_models/medal_table.dart';
import 'package:arknight_nexus/services/normalizers/packs/crisis_history_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/packs/crisis_history/crisis_history_fixture.dart';

void main() {
  late CrisisHistoryData kr;
  late CrisisHistoryData cn;

  setUpAll(() {
    kr = crisisHistoryFixtureData(RegionCode.kr);
    cn = crisisHistoryFixtureData(RegionCode.cn);
  });

  List<String> maps(CrisisHistoryData data, String seasonId) =>
      [for (final map in data.season(seasonId)!.maps) map.id];

  test('the spec is enabled, reads one region and keeps what it writes', () {
    expect(crisisHistoryPack.id, 'crisis_history');
    expect(crisisHistoryPack.enabled, isTrue);
    expect(crisisHistoryPack.needsLevels, isFalse);
    for (final region in RegionCode.values) {
      expect(crisisHistoryPack.sourceRegions(region), isEmpty);
    }
    final shards =
        crisisHistoryPack.normalize(crisisHistoryFixtureInput(RegionCode.kr));
    expect(shards.keys, ['']);
    final json = jsonEncode(crisisHistoryPack.encode(shards['']!));
    final decoded =
        crisisHistoryPack.decode(jsonDecode(json) as Map<String, Object?>);
    expect(jsonEncode(crisisHistoryPack.encode(decoded)), json);
  });

  test('the seasons of both tables, newest first, with the region\'s dates',
      () {
    expect([
      for (final season in kr.seasons)
        '${season.kind.name} ${season.code} ${season.name}',
    ], [
      'scored #5 적묵 작전',
      'scored #4 아크라이트 작전',
      'scored #3 정죄 작전',
      'scored #1 파이롤리시스 작전',
      'risk #12 베이스포인트 작전',
      'risk #1 파이라이트 작전',
      'risk #0 황무지 작전',
    ]);
    expect(kr.season('rune_season_1_1')!.start, 1605070800);
    expect(kr.season('rune_season_1_1')!.end, 1606244399);
    expect(cn.season('rune_season_1_1')!.start, lessThan(1605070800));
    expect(kr.season('nope'), isNull);
  });

  test('a season has the medals of its set, each with its advanced version',
      () {
    final medals = kr.season('rune_season_1_1')!.medals;
    expect(medals, hasLength(11));
    final [set, first, second, advanced, ...] = medals;
    // Comes with the others: the table has no word on how.
    expect(set.name, '파이라이트 주조 훈장');
    expect((set.obtain, set.needs, set.riskLevel), ('', 9, null));
    expect((first.riskLevel, first.advanced), (8, false));
    expect((second.riskLevel, second.advanced), (16, false));
    // No set lists it.
    expect(advanced.id, 'medal_activity_10d0_035');
    expect((advanced.riskLevel, advanced.advanced), (18, true));
    expect(advanced.name, second.name);
    expect(advanced.obtain, contains('18'));
    expect(advanced.description, isEmpty);

    final later = kr.season('crisis_v2_season_3_1')!.medals;
    expect(later, hasLength(11));
    expect(later.where((medal) => medal.advanced), hasLength(1));
    expect(later.every((medal) => medal.riskLevel == null), isTrue);
  });

  test('the medals name the maps of a season, the main one first', () {
    expect(maps(kr, 'rune_season_1_1'), [
      'level_rune_03-01',
      'level_rune_03-02',
      'level_rune_01-03',
      'level_rune_02-01',
      'level_rune_02-02',
      'level_rune_02-03',
      'level_rune_02-04',
      'level_rune_02-05',
    ]);
    expect(maps(kr, 'rune_season_12_1'), hasLength(8));
    expect(maps(kr, 'rune_season_12_1').first, 'level_rune_14-01');
    expect(maps(kr, 'crisis_v2_season_3_1'), [
      'level_crisis_v2_03-01',
      'level_crisis_v2_03-02',
      'level_crisis_v2_03-03',
      'level_crisis_v2_01-07_b',
      'level_crisis_v2_01-05_b',
    ]);
    for (final season in kr.seasons) {
      expect(
        [for (final map in season.maps) map.isMain],
        [for (var i = 0; i < season.maps.length; i++) i == 0],
        reason: season.id,
      );
    }
  });

  test('season #0 has no medals, so nothing names its maps', () {
    final season = kr.season('rune_season_0_1')!;
    expect(season.maps, isEmpty);
    expect(season.medals, isEmpty);
  });

  test('the maps are the region\'s own', () {
    expect(maps(kr, 'crisis_v2_season_4_1'), [
      'level_crisis_v2_04-01',
      'level_crisis_v2_01-03_b',
      'level_crisis_v2_04-03',
      'level_crisis_v2_02-03_b',
      'level_crisis_v2_04-05',
    ]);
    expect(maps(cn, 'crisis_v2_season_4_1'), [
      'level_crisis_v2_04-01',
      'level_crisis_v2_03-03_b',
      'level_crisis_v2_05-03',
      'level_crisis_v2_02-03_b',
      'level_crisis_v2_04-05',
    ]);
  });

  test('a map that comes back has the file and picture of the earlier one', () {
    final season = kr.season('crisis_v2_season_3_1')!;
    final back = season.map('level_crisis_v2_01-05_b')!;
    expect(back.returns, isTrue);
    expect(back.code, '01-05');
    expect(back.levelId, 'Obt/Crisis/V2/level_crisis_v2_01-05');
    expect(back.previewId, 'crisis_v2_01-05');
    expect(kr.originOf(back)!.id, 'crisis_v2_season_1_1');

    expect(kr.originOf(season.maps.first), isNull);
    // Season #2, whose map it is, is not in the fixture.
    final lost =
        kr.season('crisis_v2_season_4_1')!.map('level_crisis_v2_02-03_b')!;
    expect(kr.originOf(lost), isNull);

    const old = ContractMap(id: 'level_rune_05-01');
    expect(old.returns, isFalse);
    expect(old.levelId, 'Obt/Rune/level_rune_05-01');
    expect(old.previewId, 'level_rune_05-01');
    expect(old.code, '05-01');
  });

  test('the ratings of the later seasons, the lowest first', () {
    expect([
      for (final rating in kr.ratings) '${rating.name} ${rating.from}',
    ], [
      'D -1',
      'C 0',
      'B 50',
      'A 150',
      'S 300',
      'SS 400',
      'SSS 500',
    ]);
  });

  test('odd medals name no map', () {
    RawMedal medal(String template, List<String> params) =>
        RawMedal(id: 'x', template: template, params: params);
    expect(
      contractMapsOf([
        medal('CrisisTaskSome', ['s', 'normalTask_1', '1']),
        medal('CrisisStageScoreSome', ['s']),
        medal('CrisisV2NodeSome', ['s', ';', '1']),
      ]),
      isEmpty,
    );
  });

  test('empty containers and missing sets leave a season without medals', () {
    final data = crisisHistoryPack.normalize(
      crisisHistoryFixtureInput(
        RegionCode.kr,
        replaced: {
          'medal_table.json': {
            'medalList': <String, Object?>{},
            'medalTypeData': <Object?>[],
          },
        },
      ),
    )['']!;
    expect(data.seasons, hasLength(7));
    expect(data.seasons.every((season) => season.medals.isEmpty), isTrue);
  });

  test('fails when there is no season at all', () {
    expect(
      () => crisisHistoryPack.normalize(
        crisisHistoryFixtureInput(
          RegionCode.kr,
          replaced: {
            'crisis_table.json': const {},
            'crisis_v2_table.json': const {},
          },
        ),
      ),
      throwsA(isA<ParseFailure>()),
    );
  });
}
