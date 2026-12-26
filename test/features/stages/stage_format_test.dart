import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the difficulty of a stage', () {
    test('tells the five variants apart and leaves Story Mode out', () {
      expect(StageDifficulty.of(_stage('main_10-06')), StageDifficulty.normal);
      expect(
        StageDifficulty.of(_stage('tough_10-06', diffGroup: 'TOUGH')),
        StageDifficulty.tough,
      );
      expect(
        StageDifficulty.of(
          _stage('main_01-07#f#', difficulty: 'FOUR_STAR'),
        ),
        StageDifficulty.challenge,
      );
      expect(
        StageDifficulty.of(
          _stage('main_15-02#s#', difficulty: 'SIX_STAR'),
        ),
        StageDifficulty.sixStar,
      );
      expect(
        StageDifficulty.of(
          _stage('easy_10-06', diffGroup: 'EASY'),
        ),
        isNull,
      );
    });

    test('an Emergency Supply floor is a security service stage only', () {
      expect(
        StageDifficulty.of(_stage('lt_05_01_ex', stageType: 'CLIMB_TOWER')),
        StageDifficulty.emergency,
      );
      expect(
        StageDifficulty.of(_stage('lt_05_01', stageType: 'CLIMB_TOWER')),
        StageDifficulty.normal,
      );
      // The EX stages of an event end the same way.
      expect(
        StageDifficulty.of(_stage('act1d0_ex', stageType: 'ACTIVITY')),
        StageDifficulty.normal,
      );
    });
  });

  group('the variants of an operation', () {
    final floor = _stage(
      'lt_05_01',
      code: 'LT-1',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final emergency = _stage(
      'lt_05_01_ex',
      code: 'LT-1',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final other = _stage(
      'lt_05_02',
      code: 'LT-2',
      zoneId: 'tower_n_05',
      stageType: 'CLIMB_TOWER',
    );
    final elsewhere = _stage(
      'lt_06_01',
      code: 'LT-1',
      zoneId: 'tower_n_06',
      stageType: 'CLIMB_TOWER',
    );

    test('a floor and its Emergency Supply are one operation', () {
      final all = [floor, emergency, other, elsewhere];

      expect(stageVariants(floor, all), [floor, emergency]);
      expect(stageVariants(emergency, all), [floor, emergency]);
      expect(stageVariants(other, all), [other]);
    });

    test('lists them in the order of the switch, whatever the table order', () {
      final normal = _stage('main_15-02', code: '15-3', zoneId: 'main_15');
      final sixStar = _stage(
        'main_15-02#s#',
        code: '15-3',
        zoneId: 'main_15',
        difficulty: 'SIX_STAR',
      );
      final tough = _stage(
        'tough_15-02',
        code: '15-3',
        zoneId: 'main_15',
        diffGroup: 'TOUGH',
      );
      final story = _stage(
        'easy_15-02',
        code: '15-3',
        zoneId: 'main_15',
        diffGroup: 'EASY',
      );

      expect(
        stageVariants(sixStar, [sixStar, story, tough, normal]),
        [normal, tough, sixStar],
      );
      // Story Mode has no page of its own, so no variants either.
      expect(stageVariants(story, [sixStar, story, tough, normal]), isEmpty);
    });

    test('stages that share a code at one difficulty are not variants', () {
      // The rounds of a boss rush all carry the code of the first.
      final first = _stage('act_rush_01', code: 'BR-1', zoneId: 'rush');
      final second = _stage('act_rush_02', code: 'BR-1', zoneId: 'rush');
      final hard = _stage(
        'act_rush_01#f#',
        code: 'BR-1',
        zoneId: 'rush',
        difficulty: 'FOUR_STAR',
      );

      expect(stageVariants(second, [first, second, hard]), [second, hard]);
      expect(stageVariants(hard, [first, second, hard]), [first, hard]);
    });
  });

  group('the zones of the list', () {
    test('a zone the tables give no name falls back to its id', () {
      final zones = stageZones([
        _stage(
          'lt_05_01',
          zoneId: 'tower_n_05',
          zoneName: '',
          zoneType: 'CLIMB_TOWER',
          stageType: 'CLIMB_TOWER',
        ),
        _stage(
          'lt_05_01_ex',
          zoneId: 'tower_n_05',
          zoneName: '',
          zoneType: 'CLIMB_TOWER',
          stageType: 'CLIMB_TOWER',
        ),
        _stage('guide_01', zoneId: 'guide_1', zoneType: 'GUIDE'),
        _stage(
          'main_01-07',
          zoneId: 'main_1',
          zoneName: 'Episode 1',
          zoneType: 'MAINLINE',
        ),
      ]);

      expect(
        {for (final zone in zones) zone.zoneId: zone.name},
        {
          'main_1': 'Episode 1',
          'tower_n_05': 'tower_n_05',
          'guide_1': 'guide_1',
        },
      );
      final tower = zones.firstWhere((zone) => zone.zoneId == 'tower_n_05');
      expect(tower.category, StageCategory.other);
      expect(
        tower.difficulties,
        {StageDifficulty.normal, StageDifficulty.emergency},
      );
      // A floor is listed once per variant, not twice in one list.
      expect(
        [
          for (final stage in tower.stagesOf(StageDifficulty.normal))
            stage.stageId,
        ],
        ['lt_05_01'],
      );
      expect(
        [
          for (final stage in tower.stagesOf(StageDifficulty.emergency))
            stage.stageId,
        ],
        ['lt_05_01_ex'],
      );
    });

    test('six-star stages stay in the zone of their episode', () {
      final zones = stageZones([
        _stage('main_15-02', zoneId: 'main_15', zoneType: 'MAINLINE'),
        _stage(
          'main_15-02#s#',
          zoneId: 'main_15',
          zoneType: 'MAINLINE',
          difficulty: 'SIX_STAR',
        ),
        _stage(
          'easy_15-02',
          zoneId: 'main_15',
          zoneType: 'MAINLINE',
          diffGroup: 'EASY',
        ),
      ]);

      expect(zones.single.difficulties, {
        StageDifficulty.normal,
        StageDifficulty.sixStar,
      });
      expect(zones.single.stages, hasLength(2));
    });
  });

  group('the markup of a game text', () {
    test('plain text is one run', () {
      expect(stageTextRuns('적의 HP 대폭 증가'), [
        const StageTextRun('적의 HP 대폭 증가'),
      ]);
      expect(stageTextRuns(''), isEmpty);
    });

    test('reads a styled stretch and keeps the game\'s own brackets', () {
      expect(
        stageTextRuns('<@lv.item><충격장치></> 배치 코스트를 소모'),
        [
          const StageTextRun('<충격장치>', style: 'lv.item'),
          const StageTextRun(' 배치 코스트를 소모'),
        ],
      );
    });

    test('reads a colour with and without alpha', () {
      // As the Stationary Security Service writes its floors.
      expect(
        stageTextRuns(
          '초기 위험 등급 <color=#EDA85A>3</color>, '
          '<color=#00B0FF80>half</color>',
        ),
        [
          const StageTextRun('초기 위험 등급 '),
          const StageTextRun('3', color: 0xFFEDA85A),
          const StageTextRun(', '),
          const StageTextRun('half', color: 0x8000B0FF),
        ],
      );
    });

    test('a colour inside a style keeps both, and each closes its own', () {
      expect(
        stageTextRuns('<@lv.fs>a<color=#FF0000>b</color>c</>d'),
        [
          const StageTextRun('a', style: 'lv.fs'),
          const StageTextRun('b', style: 'lv.fs', color: 0xFFFF0000),
          const StageTextRun('c', style: 'lv.fs'),
          const StageTextRun('d'),
        ],
      );
    });

    test('the written line break of a table becomes a line break', () {
      expect(stageTextRuns(r'first\nsecond'), [
        const StageTextRun('first\nsecond'),
      ]);
    });

    test('drops a term link and survives tags that never close or open', () {
      expect(stageTextRuns(r'<$ba.stun>기절</> 상태'), [
        const StageTextRun('기절 상태'),
      ]);
      expect(stageTextRuns('a</>b</color>c'), [const StageTextRun('abc')]);
      expect(stageTextRuns('a<@lv.item>b'), [
        const StageTextRun('a'),
        const StageTextRun('b', style: 'lv.item'),
      ]);
      // Not a colour the page can read: left as written.
      expect(stageTextRuns('<color=red>a'), [
        const StageTextRun('<color=red>a'),
      ]);
    });

    test('the text of the runs is what the plain text is', () {
      const text = '<@lv.item><충격장치></> 배치 <@lv.fs>코스트</>를 소모';

      expect(
        stageTextRuns(text).map((run) => run.text).join(),
        plainStageText(text),
      );
    });
  });
}

StageSummary _stage(
  String stageId, {
  String code = 'X-1',
  String zoneId = 'zone',
  String? zoneName,
  String? zoneType,
  String stageType = 'MAIN',
  String difficulty = 'NORMAL',
  String diffGroup = 'NONE',
}) =>
    StageSummary(
      stageId: stageId,
      code: code,
      name: stageId,
      zoneId: zoneId,
      zoneName: zoneName,
      zoneType: zoneType,
      stageType: stageType,
      difficulty: difficulty,
      diffGroup: diffGroup,
      levelId: 'Obt/Main/level_$stageId',
      apCost: 6,
    );
