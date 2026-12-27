import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stage_detail_screen.dart';
import 'package:arknight_nexus/features/stages/stage_enemy_view.dart';
import 'package:arknight_nexus/features/stages/stage_legend.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_http_client.dart';
import '../../support/fake_image_cache_service.dart';
import '../../support/noop_app_logger.dart';
import 'stage_page_fakes.dart';

const _i18n = NexusI18n(RegionCode.kr);

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);
const _sizes = {'390x844': _phone, '1440x900': _desktop};

/// The stages of the level fixtures, as the KR stage table has them
/// (rewards left out).
const _stages = [
  StageSummary(
    stageId: 'main_15-02',
    code: '15-3',
    name: '이른바 기적',
    zoneId: 'act2mainss_zone1',
    zoneName: 'Dissociative Recombination 해리성 결합',
    zoneType: 'MAINLINE_ACTIVITY',
    stageType: 'MAIN',
    difficulty: 'NORMAL',
    diffGroup: 'NONE',
    levelId: 'Obt/Main/level_main_15-02',
    apCost: 21,
    dangerLevel: 'LV.20',
    expGain: 210,
    sixStarStageId: 'main_15-02#s',
  ),
  StageSummary(
    stageId: 'main_15-02#s',
    code: '15-3',
    name: '이른바 기적',
    zoneId: 'act2mainss_zone1',
    zoneName: 'Dissociative Recombination 해리성 결합',
    zoneType: 'MAINLINE_ACTIVITY',
    stageType: 'MAIN',
    difficulty: 'SIX_STAR',
    diffGroup: 'NONE',
    levelId: 'Obt/Main/level_main_15-02',
    apCost: 21,
    dangerLevel: '-',
    description: '<@lv.fs>제한 조건:</>\n적의 이동 속도 증가',
    expGain: 210,
    sixStarRules: [
      '음료 냉각기의 공격 속도 대폭 증가',
      '음료 냉각기의 HP 대폭 증가',
      '전장에 새로운 적이 등장',
      '전장 내 4개 위치에 아군 유닛 배치 불가',
    ],
  ),
  StageSummary(
    stageId: 'lt_05_01',
    code: 'LT-1',
    name: '선수',
    zoneId: 'tower_n_05',
    zoneName: '',
    zoneType: 'CLIMB_TOWER',
    stageType: 'CLIMB_TOWER',
    difficulty: 'NORMAL',
    diffGroup: 'NONE',
    levelId: 'Obt/Legion/LT05/level_lt05_01',
    apCost: 0,
    dangerLevel: '',
    description: '<color=#FF4200>초기 위험 등급: 0\n</color>황야의 무법자들에게 누가 고기를 '
        '약탈해 오든 중요하지 않다.',
  ),
  StageSummary(
    stageId: 'lt_05_01_ex',
    code: 'LT-1',
    name: '선수',
    zoneId: 'tower_n_05',
    zoneName: '',
    zoneType: 'CLIMB_TOWER',
    stageType: 'CLIMB_TOWER',
    difficulty: 'NORMAL',
    diffGroup: 'NONE',
    levelId: 'Obt/Legion/LT05/level_lt05_01_ex',
    apCost: 0,
    dangerLevel: '',
    description: '<color=#FF4200>초기 위험 등급: 2\n</color>황야의 무법자들에게 누가 고기를 '
        '약탈해 오든 중요하지 않다.',
  ),
  StageSummary(
    stageId: 'act38side_s05',
    code: 'PV-S-5',
    name: '쓸쓸한 커튼콜',
    zoneId: 'act38sre_zone3',
    zoneName: '몰락의 춤',
    zoneType: 'ACTIVITY',
    stageType: 'ACTIVITY',
    difficulty: 'NORMAL',
    diffGroup: 'NONE',
    levelId: 'Activities/act38side/level_act38side_sub-1-5',
    apCost: 25,
    dangerLevel: '-',
    expGain: 250,
    goldGain: 250,
    hardStageId: 'act38side_s05#f#',
  ),
  StageSummary(
    stageId: 'act38side_s05#f#',
    code: 'PV-S-5',
    name: '쓸쓸한 커튼콜',
    zoneId: 'act38sre_zone3',
    zoneName: '몰락의 춤',
    zoneType: 'ACTIVITY',
    stageType: 'ACTIVITY',
    difficulty: 'FOUR_STAR',
    diffGroup: 'NONE',
    levelId: 'Activities/act38side/level_act38side_sub-1-5',
    apCost: 25,
    dangerLevel: '-',
    description: '<@lv.fs>제한 조건:</>\n전장에 <열정 무용단 리드댄서> 추가 등장, '
        '모든 <프로 경연자>가 <퍼레이드 간식 카트>로 변경',
    expGain: 250,
    goldGain: 250,
  ),
];

/// 15-3 under rules no fixture level has together.
const _madeUp = StageSummary(
  stageId: 'made_up#f#',
  code: 'X-1',
  name: '규칙',
  zoneId: 'made_up',
  stageType: 'ACTIVITY',
  difficulty: 'FOUR_STAR',
  diffGroup: 'NONE',
  levelId: 'Test/made_up',
  apCost: 1,
);

/// The same level with one rule, on a stat the enemy rows do not show:
/// CW-10 makes every enemy lighter.
const _lighter = StageSummary(
  stageId: 'lighter',
  code: 'X-2',
  name: '무게',
  zoneId: 'made_up',
  stageType: 'ACTIVITY',
  difficulty: 'NORMAL',
  diffGroup: 'NONE',
  levelId: 'Test/lighter',
  apCost: 1,
);

const _lighterRunes = [
  {
    'difficultyMask': 7,
    'key': 'enemy_weight_add',
    'blackboard': {'value': 1.0},
  },
];

const _madeUpRunes = [
  // As the six-star stages of episode 16: one list for the whole episode.
  {
    'difficultyMask': 'FOUR_STAR',
    'key': 'enemy_attribute_mul',
    'blackboard': {
      'atk': 1.2,
      'enemy': 'enemy_absent_1|enemy_10073_mpcar|enemy_absent_2',
    },
  },
  {
    'difficultyMask': 'FOUR_STAR',
    'key': 'enemy_attribute_mul',
    'blackboard': {
      'max_hp': 2.0,
      'enemy': 'enemy_absent_1|enemy_10074_mpcata|enemy_10073_mpcar',
    },
  },
  // As ZT-EX-8: for an enemy the stage does not have.
  {
    'difficultyMask': 'FOUR_STAR',
    'key': 'enemy_attribute_mul',
    'blackboard': {'max_hp': 3.0, 'enemy': 'enemy_absent_1'},
  },
  // As SL-S-1 and MT-EX-1.
  {
    'difficultyMask': 'FOUR_STAR',
    'key': 'enemy_attribute_add',
    'blackboard': {'atk': 750.0, 'enemy': 'enemy_10073_mpcar'},
  },
  {
    'difficultyMask': 'FOUR_STAR',
    'key': 'enemy_attribute_add',
    'blackboard': {'magic_resistance': 30.0},
  },
];

/// The level file each stage of [_stages] is built from.
const _levelFiles = {
  'Obt/Main/level_main_15-02': 'level_main_15-02.json',
  'Obt/Legion/LT05/level_lt05_01_ex': 'level_lt05_01_ex.json',
  'Activities/act38side/level_act38side_sub-1-5':
      'level_act38side_sub-1-5.json',
};

const _reference = RegionReference(
  tiles: {
    'tile_telin': TileInfo(
      name: '통로 입구',
      description: '이곳으로 진입한 적이 다른 출구에서 출현',
      isFunctional: true,
    ),
    'tile_telout': TileInfo(
      name: '통로 출구',
      description: '통로에 진입한 적이 이곳에서 다시 출현',
      isFunctional: true,
    ),
    'tile_road': TileInfo(name: '평지', description: '근거리 유닛 배치 가능, 적이 통과 가능'),
  },
  traps: {'trap_229_mpcata': '음료 냉각기'},
);

/// The enemy codex as an available tool: the stub the item ships with is
/// not, so the page links nowhere until W1-ENEMY is merged.
const _codex = NexusTool(
  id: 'enemies',
  slug: 'enemies',
  group: NexusToolGroup.reference,
  icon: Icons.pest_control_outlined,
  routes: enemiesRoutes,
  available: true,
);

void main() {
  late RegionSnapshot snapshot;
  late MemoryRegionCacheRepository cache;
  late FakeHttpClient http;
  late CachedStageService service;

  setUpAll(() async {
    final text = await _fixtureText('rule_enemies.json');
    snapshot = RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: RegionCode.kr,
      sourceRevision: 'etag',
      sourceVersion: const DataVersion(versionControl: '68.2.0'),
      fetchedAt: DateTime.utc(2026, 11, 3),
      stages: const [..._stages, _madeUp, _lighter],
      enemies: [
        for (final json in jsonDecode(text) as List)
          EnemyEntry.fromJson(Map<String, Object?>.from(json as Map)),
      ],
    );
  });

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    http = FakeHttpClient();
    service = CachedStageService(cache, http);
    await cache.writeSnapshot(snapshot);
    for (final MapEntry(key: levelId, value: file) in _levelFiles.entries) {
      http.registerText(
        RegionCode.kr.descriptor.levelUri(levelId),
        await _fixtureText(file),
      );
    }
    final level =
        jsonDecode(await _fixtureText('level_main_15-02.json')) as Map;
    for (final (stage, runes) in [
      (_madeUp, _madeUpRunes),
      (_lighter, _lighterRunes),
    ]) {
      http.registerText(
        RegionCode.kr.descriptor.levelUri(stage.levelId!),
        jsonEncode({...level, 'runes': runes}),
      );
    }
  });

  /// The level is built on another isolate, which never answers inside the
  /// fake clock of a widget test: load it first, so the page gets the
  /// service's cached entry.
  Future<StageDetail> warmUp(WidgetTester tester, String stageId) async {
    final detail = await tester.runAsync(
      () => service.stageDetail(RegionCode.kr, stageId),
    );
    return detail!;
  }

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    final compact = size == _phone;

    group(label, () {
      testWidgets('a six-star stage is a variant with its own numbers',
          (tester) async {
        await warmUp(tester, 'main_15-02');
        final detail = await warmUp(tester, 'main_15-02#s');
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'main_15-02',
        );

        // The normal stage: the level as written, no rules.
        expect(_texts(tester, find.byType(RdSegmented<String>)), [
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.sixStar'),
        ]);
        expect(_info(tester)[_i18n.t('stages.lifePoint')], ['3']);
        expect(find.text(_i18n.t('stages.rules')), findsNothing);
        // EXP of a clear and of three stars; this stage gives no LMD.
        expect(find.text('명성 210 (★3 252)'), findsOneWidget);
        expect(find.textContaining('용문폐'), findsNothing);

        await tester.tap(find.text(_i18n.t('stages.difficulty.sixStar')));
        await tester.pumpAndSettle();
        expect(_location(router), StagesScreen.detailPath('main_15-02#s'));

        // The changed number, and what it was.
        expect(_info(tester)[_i18n.t('stages.lifePoint')], [
          '1',
          _i18n.t('stages.changedFrom', {'value': '3'}),
        ]);
        expect(_info(tester)[_i18n.t('stages.characterLimit')], hasLength(1));

        // The rules the page read, in words.
        final rules = _card(_i18n.t('stages.rules'));
        final lines = _texts(tester, rules);
        expect(
          lines,
          containsAll([
            '내구도: 3 → 1',
            '모든 적: 공격력 ×1.1 · 방어력 ×1.1 · 체력 ×1.2',
            '모든 적: 이동 속도 ×1.3',
            _i18n.t('stages.rules.note'),
          ]),
        );
        // The level's own devices fight for the player: named where the
        // region's data names them, by id where it does not.
        expect(
          lines.singleWhere((line) => line.startsWith('음료 냉각기, ')),
          allOf(
            contains('trap_230_mpcatab'),
            endsWith(': 체력 ×1.2 · 공격력 ×1.1 · 방어력 ×1.1'),
          ),
        );
        // The conditions the player picks are texts only.
        expect(lines, contains(_i18n.t('stages.rules.optional')));
        for (final rule in _stages[1].sixStarRules) {
          expect(
            find.descendant(of: rules, matching: find.text(rule)),
            findsOneWidget,
          );
        }
        expect(lines, contains(_i18n.t('stages.rules.optionalNote')));
        // Every rule of this stage was read.
        expect(find.textContaining('해석하지 않은 규칙'), findsNothing);

        // The enemies carry the factors, marked at the numbers.
        final helper = detail.enemies.first;
        expect(helper.ruleBase.keys, {'atk', 'def', 'maxHp', 'moveSpeed'});
        final enemies = _card(_i18n.t('stages.enemies'));
        await tester.ensureVisible(enemies);
        await tester.pump();
        expect(
          find.descendant(of: enemies, matching: find.text('2,400')),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: enemies,
            // The mark is part of its row's label.
            matching: find.bySemanticsLabel(
              RegExp(RegExp.escape(_i18n.t('stages.changed.rule'))),
            ),
          ),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: enemies,
            matching: find.text(_i18n.t('stages.changed.rule')),
          ),
          findsOneWidget,
        );
        // The arrows say it: no pill repeats it on every row.
        expect(find.text(_i18n.t('stages.statsChanged')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a rule names the enemies the stage has, and adds to them',
          (tester) async {
        final detail = await warmUp(tester, _madeUp.stageId);
        await _pumpStage(
          tester,
          service,
          size: size,
          stageId: _madeUp.stageId,
        );

        final car = detail.enemies.first;
        final rules = _card(_i18n.t('stages.rules'));
        final lines = _texts(tester, rules);
        expect(
          lines,
          containsAll([
            '${car.name}: 공격력 ×1.2',
            // It covers both enemies of the stage.
            '모든 적: 체력 ×2',
            '${car.name}: 공격력 +750',
            '모든 적: 마법 저항 +30',
            // Adding before multiplying is the app's assumption: said so.
            _i18n.t('stages.rules.assumed', {'names': '${car.name} (공격력)'}),
            // The rule for an absent enemy stays among the raw ones.
            _i18n.t('stages.rule.raw', {'count': 1}),
          ]),
        );
        expect(find.textContaining('enemy_absent'), findsNothing);
        final raw = find.text(_i18n.t('stages.rule.raw', {'count': 1}));
        await tester.ensureVisible(raw);
        await tester.pump();
        await tester.tap(raw);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('enemy = enemy_absent_1'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a changed stat without a column has the pill, no arrow',
          (tester) async {
        final detail = await warmUp(tester, _lighter.stageId);
        await _pumpStage(
          tester,
          service,
          size: size,
          stageId: _lighter.stageId,
        );

        expect(
          _texts(tester, _card(_i18n.t('stages.rules'))),
          contains('모든 적: 무게 +1'),
        );
        expect(
          find.text(_i18n.t('stages.statsChanged')),
          findsNWidgets(detail.enemies.length),
        );
        expect(find.text(_i18n.t('stages.changed.rule')), findsNothing);
      });

      testWidgets('an Emergency Supply floor is a variant of its floor',
          (tester) async {
        final detail = await warmUp(tester, 'lt_05_01_ex');
        await _pumpStage(tester, service, size: size, stageId: 'lt_05_01_ex');

        expect(detail.initialDangerLevel, 2);
        expect(_texts(tester, find.byType(RdSegmented<String>)), [
          _i18n.t('stages.difficulty.normal'),
          _i18n.t('stages.difficulty.emergency'),
        ]);
        // The briefings of some floors name another number.
        expect(_info(tester)[_i18n.t('stages.initialDanger')], [
          '2',
          _i18n.t('stages.fromLevelData'),
        ]);
        // The zone has no name in the tables: the header shows none.
        expect(find.text('tower_n_05'), findsNothing);
        // No sanity, EXP or LMD on a floor.
        expect(find.textContaining('명성'), findsNothing);

        // The colour tag is drawn, not printed.
        expect(find.textContaining('<color'), findsNothing);
        final briefing = tester.widget<RichText>(
          find.descendant(
            of: _card(_i18n.t('stages.info')),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is RichText &&
                  widget.text.toPlainText().startsWith('초기 위험 등급: 2'),
            ),
          ),
        );
        final coloured = <TextSpan>[];
        briefing.text.visitChildren((span) {
          if (span is TextSpan &&
              span.text != null &&
              span.style?.color == const Color(0xFFFF4200)) {
            coloured.add(span);
          }
          return true;
        });
        expect(coloured.single.text, '초기 위험 등급: 2\n');
        expect(tester.takeException(), isNull);
      });

      testWidgets('Challenge Mode says which enemy takes whose place',
          (tester) async {
        final detail = await warmUp(tester, 'act38side_s05#f#');
        await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'act38side_s05#f#',
        );

        expect(find.text('명성 250 (★3 300)'), findsOneWidget);
        expect(find.text('용문폐 250 (★3 300)'), findsOneWidget);
        final lines = _texts(tester, _card(_i18n.t('stages.rules')));
        expect(
          lines,
          contains(
            _i18n.t('stages.rule.replace', {
              'from': '프로 경연자',
              'to': '퍼레이드 간식 카트',
            }),
          ),
        );
        // The game's own brackets in the briefing stay.
        expect(
          find.textContaining('<열정 무용단 리드댄서> 추가 등장', findRichText: true),
          findsOneWidget,
        );
        // The boss comes at its second level, with numbers this stage sets
        // itself: the one row with the pills.
        final boss = detail.enemies.singleWhere((enemy) => enemy.level > 0);
        expect(boss.enemyId, 'enemy_1560_cnvlap');
        expect(boss.overridden, isNotEmpty);
        expect(
          find.text(_i18n.t('stages.enemyLevel', {'level': 1})),
          findsOneWidget,
        );
        expect(find.text(_i18n.t('stages.statsChanged')), findsOneWidget);
        // Its skills and talents, none of them a column: no asterisk to
        // explain.
        expect(find.text(_i18n.t('stages.changed.stage')), findsNothing);
        expect(find.text(_i18n.t('stages.changed.rule')), findsOneWidget);
        // An enemy that does not come at this difficulty is not counted.
        final total = detail.enemies.fold(0, (sum, e) => sum + e.count);
        expect(_info(tester)[_i18n.t('stages.enemyTotal')], ['$total']);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an enemy opens its codex page once the codex is there',
          (tester) async {
        final detail = await warmUp(tester, 'main_15-02#s');
        final enemy = detail.enemies.first;
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'main_15-02#s',
          tools: const [_codex],
        );
        final enemies = _card(_i18n.t('stages.enemies'));

        if (compact) {
          // A phone card opens first; the link is a button inside.
          expect(find.text(_i18n.t('stages.codex')), findsNothing);
          final name =
              find.descendant(of: enemies, matching: find.text(enemy.name));
          await tester.ensureVisible(name.first);
          await tester.pump();
          await tester.tap(name.first);
          await tester.pumpAndSettle();
          final button = find.text(_i18n.t('stages.codex'));
          await tester.ensureVisible(button);
          await tester.pump();
          await tester.tap(button);
        } else {
          // Off screen a row has no semantics yet.
          await tester.ensureVisible(enemies);
          await tester.pump();
          final link = find.descendant(
            of: enemies,
            matching: find.bySemanticsLabel(
              _i18n.t('stages.openCodex', {'name': enemy.name}),
            ),
          );
          await tester.ensureVisible(link.first);
          await tester.pump();
          await tester.tap(link.first);
        }
        await tester.pumpAndSettle();

        expect(_location(router), enemyPath(enemy.enemyId));
        expect(find.text('ENEMY ${enemy.enemyId}'), findsOneWidget);
      });

      testWidgets('without the codex an enemy is no link', (tester) async {
        final detail = await warmUp(tester, 'main_15-02#s');
        final enemy = detail.enemies.first;
        final router = await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'main_15-02#s',
          tools: const [],
        );
        final enemies = _card(_i18n.t('stages.enemies'));

        expect(
          find.bySemanticsLabel(
            _i18n.t('stages.openCodex', {'name': enemy.name}),
          ),
          findsNothing,
        );
        final name =
            find.descendant(of: enemies, matching: find.text(enemy.name));
        await tester.ensureVisible(name.first);
        await tester.pump();
        await tester.tap(name.first);
        await tester.pumpAndSettle();

        // The row opens its details on this page, as before.
        expect(find.text(_i18n.t('stages.codex')), findsNothing);
        expect(find.byType(StageEnemyDetails), findsOneWidget);
        expect(_location(router), StagesScreen.detailPath('main_15-02#s'));
      });

      testWidgets('the map card lists the special tiles and the devices',
          (tester) async {
        await warmUp(tester, 'main_15-02#s');
        await _pumpStage(
          tester,
          service,
          size: size,
          stageId: 'main_15-02#s',
        );

        // Two tiles and the cooler the level places later: three rows, open
        // on a phone too.
        final rows = tester
            .widgetList<StageLegendText>(find.byType(StageLegendText))
            .map((row) => (row.entry.name, row.entry.isDevice, row.entry.later))
            .toList();
        expect(rows, [
          ('통로 입구', false, false),
          ('통로 출구', false, false),
          ('음료 냉각기', true, true),
        ]);
        expect(
          find.text('이곳으로 진입한 적이 다른 출구에서 출현'),
          findsOneWidget,
        );
        expect(find.text(_i18n.t('stages.legend.later')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }
}

/// Pumps the stage page as the app's `/stages/:stageId` route, with the
/// enemy codex route beside it.
Future<GoRouter> _pumpStage(
  WidgetTester tester,
  StageService service, {
  required Size size,
  required String stageId,
  List<NexusTool>? tools,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (size == _phone) {
    _ignoreTestFontOverflow();
  }

  final router = GoRouter(
    initialLocation: StagesScreen.detailPath(stageId),
    routes: [
      GoRoute(
        path: '/stages',
        builder: (context, state) => const Scaffold(body: Text('LIST')),
      ),
      GoRoute(
        path: '/stages/:stageId',
        builder: (context, state) => StageDetailScreen(
          stageId: state.pathParameters['stageId']!,
        ),
      ),
      GoRoute(
        path: '/tools/enemies/:enemyId',
        builder: (context, state) => Scaffold(
          body: Text('ENEMY ${state.pathParameters['enemyId']}'),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        stageServiceProvider.overrideWithValue(service),
        operatorServiceProvider.overrideWithValue(const _NoOperators()),
        itemServiceProvider.overrideWithValue(const _NoItems()),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        ...stagePageFakes(),
        regionReferenceOfProvider.overrideWith((ref, _) => _reference),
        if (tools != null) nexusToolsProvider.overrideWithValue(tools),
      ],
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// The location of the top page; a pushed page keeps its own.
String _location(GoRouter router) {
  final matches = router.routerDelegate.currentConfiguration;
  final last = matches.last;
  return last is ImperativeRouteMatch
      ? last.matches.uri.toString()
      : matches.uri.toString();
}

/// The card with [title] as its heading.
Finder _card(String title) {
  final card = find.ancestor(
    of: find.text(title),
    matching: find.byType(RdCard),
  );
  expect(card, findsOneWidget);
  return card;
}

/// Every number of the info card by its label: the value and, when a rule
/// changed it, what it was.
Map<String, List<String>> _info(WidgetTester tester) {
  final insets = find.descendant(
    of: _card(_i18n.t('stages.info')),
    matching: find.byType(RdInset),
  );
  return {
    for (final inset in insets.evaluate())
      for (final texts in [_texts(tester, find.byWidget(inset.widget))])
        texts.first: texts.sublist(1),
  };
}

List<String> _texts(WidgetTester tester, Finder within) => [
      for (final element in find
          .descendant(of: within, matching: find.byType(Text))
          .evaluate())
        (element.widget as Text).data ??
            (element.widget as Text).textSpan!.toPlainText(),
    ];

/// The test font draws every glyph as a square, far wider than the digits of
/// a real monospace font, so at phone width the playback row (time and
/// speed) reports an overflow that no device shows. Only that row is
/// excused: any other overflow still fails the test.
void _ignoreTestFontOverflow() {
  final report = FlutterError.onError;
  FlutterError.onError = (details) {
    if (_isPlaybackRowOverflow(details)) {
      return;
    }
    report?.call(details);
  };
  addTearDown(() => FlutterError.onError = report);
}

/// Whether [details] reports the overflow of the player's row with the
/// speed switch.
bool _isPlaybackRowOverflow(FlutterErrorDetails details) {
  final exception = details.exception;
  if (exception is! FlutterError ||
      !exception.message.startsWith('A RenderFlex overflowed')) {
    return false;
  }
  // The report names the widget that made the render object.
  final creator = details.informationCollector
      ?.call()
      .whereType<DiagnosticsDebugCreator>()
      .firstOrNull
      ?.value;
  if (creator is! DebugCreator) {
    return false;
  }
  final widget = creator.element.widget;
  return widget is Row &&
      widget.children.any(
        (child) => child is SizedBox && child.child is RdSegmented<double>,
      );
}

class _NoOperators implements OperatorService {
  const _NoOperators();

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      const [];

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

class _NoItems implements ItemService {
  const _NoItems();

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async => const [];

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) =>
      throw UnimplementedError();
}

Future<String> _fixtureText(String name) =>
    File('test/support/fixtures/stage/$name').readAsString();
