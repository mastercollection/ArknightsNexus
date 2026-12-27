import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/autochess/autochess_shell.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/autochess/battle/battle_pages.dart';
import 'package:arknight_nexus/features/autochess/battle/map_crop.dart';
import 'package:arknight_nexus/features/enemies/enemy_providers.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/extra/autochess_deck.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/autochess_sample.dart';
import '../../../support/fake_pack_service.dart';
import '../../../support/tool_test_support.dart';

const _tool = NexusTool(
  id: 'autochess',
  slug: 'autochess',
  group: NexusToolGroup.modes,
  icon: Icons.grid_view_outlined,
  routes: autochessRoutes,
  available: true,
);

const _phone = Size(390, 844);
const _pc = Size(1440, 900);

String _text(String key, [Map<String, Object> values = const {}]) {
  var text = autochessDeckExtraMessages['kr']!['autochess_deck.$key']!;
  for (final MapEntry(:key, :value) in values.entries) {
    text = text.replaceAll('{$key}', '$value');
  }
  return text;
}

const _codex = [
  EnemyEntry(
    enemyId: 'enemy_1041_lazerd',
    name: '법술 드론',
    enemyIndex: 'A1',
    levelType: 'ELITE',
  ),
  EnemyEntry(
    enemyId: 'enemy_10083_hlbird',
    name: '작은 새',
    levelType: 'NORMAL',
  ),
  EnemyEntry(
    enemyId: 'enemy_1005_yokai_2',
    name: '요괴 MK2',
    levelType: 'NORMAL',
  ),
  EnemyEntry(
    enemyId: 'enemy_1024_mortar',
    name: '숨은 박격포',
    levelType: 'NORMAL',
  ),
  EnemyEntry(
    enemyId: 'enemy_1559_vtlion',
    name: '황금 사자',
    levelType: 'BOSS',
  ),
];

const _stats = EnemyStats(
  maxHp: 5,
  atk: 1,
  def: 1,
  magicResistance: 0,
  moveSpeed: 1,
  attackSpeed: 100,
  baseAttackTime: 1,
  blockCnt: 1,
  massLevel: 0,
  rangeRadius: 0,
  lifePointReduce: 1,
  hpRecoveryPerSec: 0,
  applyWay: 'NONE',
  motion: 'WALK',
);

const _options = StageOptions(
  characterLimit: 8,
  maxLifePoint: 77,
  initialCost: 10,
  maxCost: 99,
  costIncreaseTime: 1,
);

StageTile _tile(String key) => StageTile(
      tileKey: key,
      heightType: 'LOWLAND',
      buildableType: 'MELEE',
      passableMask: 'ALL',
    );

/// Two fields of 2x2 with a gap between them, two empty rows below and an
/// empty column on each side; row 0 is the lowest.
StageDetail _twoFields() => StageDetail(
      stageId: 'map',
      options: _options,
      map: StageMap(
        width: 7,
        height: 4,
        tiles: [
          for (var i = 0; i < 14; i++) _tile('tile_empty'),
          for (var row = 0; row < 2; row++)
            for (final key in const [
              'tile_forbidden',
              'tile_road',
              'tile_start',
              'tile_acempty',
              'tile_road',
              'tile_end',
              'tile_forbidden',
            ])
              _tile(key),
        ],
      ),
      enemies: const [
        StageEnemy(
          enemyId: 'enemy_placeholder',
          name: '가짜 적',
          levelType: 'NORMAL',
          count: 1,
          stats: _stats,
        ),
      ],
      devices: const [
        StageDevice(
          characterKey: 'trap_1',
          position: GridPosition(row: 3, col: 4),
        ),
      ],
    );

/// Serves the levels of the sample; [failing] ones fail until taken out.
class _Stages implements StageService {
  final asked = <(RegionCode, LevelRef)>[];
  final failing = <String>{};

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    asked.add((region, ref));
    if (failing.contains(ref.levelId)) {
      throw const NetworkFailure('no connection');
    }
    if (ref.levelId.contains('_m0')) {
      return _twoFields();
    }
    final boss = ref.levelId.contains('_b1');
    return StageDetail(
      stageId: ref.levelId,
      options: _options,
      map: _twoFields().map,
      enemies: [
        StageEnemy(
          enemyId: 'enemy_1005_yokai_2',
          name: '요괴 MK2',
          levelType: 'NORMAL',
          count: ref.levelId.endsWith('b01') ? 4 : 6,
          stats: _stats,
        ),
        const StageEnemy(
          enemyId: 'enemy_1041_lazerd',
          name: '나오지 않는 적',
          levelType: 'NORMAL',
          count: 0,
          stats: _stats,
        ),
        // Two of the six the files put where others may come.
        const StageEnemy(
          enemyId: 'enemy_1042_frostd',
          name: '프로스트',
          levelType: 'ELITE',
          count: 3,
          stats: _stats,
        ),
        const StageEnemy(
          enemyId: 'enemy_1422_lrsldr',
          name: '부패의 선봉',
          levelType: 'NORMAL',
          count: 11,
          stats: _stats,
        ),
        if (boss)
          const StageEnemy(
            enemyId: 'enemy_1559_vtlionk',
            name: '사본',
            levelType: 'BOSS',
            count: 1,
            stats: _stats,
          ),
      ],
      hasVariableSpawns: boss,
    );
  }

  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  late FakePackService packs;
  late _Stages stages;
  setUp(() {
    packs = FakePackService();
    putAutochessSample(packs);
    stages = _Stages();
  });

  Future<void> open(
    WidgetTester tester,
    String page, {
    String season = 'act2autochess',
    Size size = _pc,
    List<NexusTool> otherTools = const [],
    String? location,
  }) =>
      pumpTool(
        tester,
        tool: _tool,
        location: location ?? autochessSeasonPath(season, page: page),
        size: size,
        otherTools: otherTools,
        overrides: [
          packServiceProvider.overrideWithValue(packs),
          stageServiceProvider.overrideWithValue(stages),
          enemyCodexOfProvider.overrideWith(
            (ref, region) async =>
                EnemyCodex.build(_codex, const RegionReference()),
          ),
          eventsClockProvider.overrideWithValue(() => DateTime.utc(2026, 9)),
          includeUnreleasedProvider.overrideWithValue(true),
          autochessPagesProvider.overrideWithValue(autochessBattlePages),
        ],
      );

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<void> tap(WidgetTester tester, String value) async {
    if (key(value).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        key(value),
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> chooseLongMode(WidgetTester tester) async {
    await tap(tester, 'autochess-mode');
    await tester.tap(find.text('AC-M-2 · 연합 방어 · 연합 · +13').last);
    await tester.pumpAndSettle();
  }

  for (final size in const [_phone, _pc]) {
    testWidgets('special enemies by type at ${size.width}', (tester) async {
      await open(tester, 'enemies', size: size);
      final flying = key('autochess-enemy-type-FLY');
      Finder inType(String text) =>
          find.descendant(of: flying, matching: find.text(text));
      expect(inType('비행'), findsOneWidget);
      expect(inType('공중으로 이동'), findsOneWidget);
      expect(inType('법술 드론'), findsOneWidget);
      expect(inType(_text('enemies.firstHalf')), findsOneWidget);
      expect(
        inType(_text('enemies.escorts', {'names': '작은 새'})),
        findsOneWidget,
      );
      expect(
        inType(_text('enemies.eliteEscorts', {'names': '요괴 MK2'})),
        findsOneWidget,
      );
      expect(find.text(_text('enemies.special.note')), findsOneWidget);
      // Nothing of a round is loaded for this.
      expect(stages.asked, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a type the mode never has says so, another mode lists it',
      (tester) async {
    await open(tester, 'enemies');
    final invisible = key('autochess-enemy-type-INVISIBLE');
    expect(
      find.descendant(
        of: invisible,
        matching: find.text(_text('enemies.special.none')),
      ),
      findsOneWidget,
    );
    expect(find.text('숨은 박격포'), findsNothing);

    await chooseLongMode(tester);
    expect(
      find.descendant(of: invisible, matching: find.text('숨은 박격포')),
      findsOneWidget,
    );
    expect(find.text(_text('enemies.special.none')), findsNothing);
  });

  for (final size in const [_phone, _pc]) {
    testWidgets('bosses have the HP of the mode at ${size.width}',
        (tester) async {
      await open(tester, 'enemies', size: size);
      await tap(tester, 'autochess-enemies-tab-bosses');
      final boss = key('autochess-boss-$sampleBoss');
      Finder inBoss(String text) => find.descendant(
            of: boss,
            matching: find.textContaining(text, findRichText: true),
          );
      expect(inBoss('황금 사자'), findsOneWidget);
      expect(inBoss('312,048'), findsOneWidget);
      expect(inBoss(_text('round', {'number': 9})), findsOneWidget);
      // The HP of the easiest modes is our reading of the table.
      expect(find.text(_text('enemies.hpInferred')), findsOneWidget);

      await chooseLongMode(tester);
      expect(find.text(_text('enemies.hpInferred')), findsNothing);
      expect(inBoss('624,096'), findsOneWidget);
      expect(inBoss('312,048'), findsNothing);
      expect(inBoss(_text('round', {'number': 14})), findsOneWidget);
      expect(inBoss(_text('round', {'number': 15})), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a round loads its level when it is opened at ${size.width}',
        (tester) async {
      await open(tester, 'enemies', size: size);
      await tap(tester, 'autochess-enemies-tab-rounds');
      expect(find.text(_text('enemies.rounds.note')), findsOneWidget);
      expect(stages.asked, isEmpty);

      await tap(tester, 'autochess-round-1');
      final (region, level) = stages.asked.single;
      expect(region, RegionCode.kr);
      expect(
        level.levelId,
        'Activities/ACT2AUTOCHESS/level_act2autochess_b01',
      );
      expect(level.source, isNull);
      expect(find.text('요괴 MK2'), findsOneWidget);
      expect(find.text('×4'), findsOneWidget);
      // One the file has, but that no wave brings.
      expect(find.text('법술 드론'), findsNothing);

      // The template enemies are places for others, not enemies of the round.
      expect(find.text(_text('enemies.round.fixed')), findsOneWidget);
      expect(find.text(_text('enemies.round.slots')), findsOneWidget);
      for (final (id, label, name, count) in const [
        ('enemy_1422_lrsldr', '일반 적 · 지상', '부패의 선봉', 11),
        ('enemy_1042_frostd', '정예 적 · 공중', '프로스트', 3),
      ]) {
        for (final text in [
          label,
          _text('enemies.slot.default', {'name': name}),
          '×$count',
        ]) {
          expect(
            find.descendant(
              of: key('autochess-slot-$id'),
              matching: find.text(text),
            ),
            findsOneWidget,
          );
        }
        expect(find.text(name), findsNothing);
      }

      await tap(tester, 'autochess-round-1');
      expect(find.text('×4'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a round with several battles shows the one that is chosen',
      (tester) async {
    await open(tester, 'enemies');
    await chooseLongMode(tester);
    await tap(tester, 'autochess-enemies-tab-rounds');
    await tap(tester, 'autochess-round-14');
    expect(find.text(_text('enemies.oneOf', {'count': 2})), findsOneWidget);
    expect(stages.asked.single.$2.levelId, endsWith('act2autochess_b11'));
    // The boss is the one of the archive, with the HP of the mode.
    expect(find.text('사본'), findsNothing);
    expect(find.textContaining('624,096'), findsOneWidget);
    expect(find.text(_text('enemies.round.variable')), findsOneWidget);

    await tester.tap(find.text('황금 사자').at(1));
    await tester.pumpAndSettle();
    // A battle of another season's file.
    expect(
      stages.asked.last.$2.levelId,
      'Activities/ACT1AUTOCHESS/level_act1autochess_b12',
    );
  });

  testWidgets('the boss of a round says when its HP is an estimate',
      (tester) async {
    await open(tester, 'enemies');
    await tap(tester, 'autochess-enemies-tab-rounds');
    await tap(tester, 'autochess-round-9');
    expect(find.textContaining('312,048'), findsOneWidget);
    expect(find.text(_text('enemies.hpInferred')), findsOneWidget);
  });

  testWidgets('a season with an HP for every mode has no estimates',
      (tester) async {
    final season = autochessSampleSeason.toJson();
    final [short as Map, ...] = season['modes']! as List;
    final [boss as Map, ...] = season['bosses']! as List;
    season
      ..['modes'] = [
        short,
        {...short, 'id': 'mode_single_1'},
      ]
      ..['bosses'] = [
        {
          ...boss,
          'hp': {sampleShortMode: 312048, 'mode_single_1': 400000},
        },
      ];
    packs.put(
      RegionCode.kr,
      autochessPack,
      AutochessData(season: AutochessSeason.fromJson(season)),
      shard: 'act2autochess',
    );
    await open(tester, 'enemies');
    await tap(tester, 'autochess-enemies-tab-bosses');
    expect(
      find.textContaining('312,048', findRichText: true),
      findsOneWidget,
    );
    expect(find.text(_text('enemies.hpInferred')), findsNothing);
  });

  testWidgets('a level that fails can be loaded again', (tester) async {
    const level = 'Activities/ACT2AUTOCHESS/level_act2autochess_b01';
    stages.failing.add(level);
    await open(tester, 'enemies');
    await tap(tester, 'autochess-enemies-tab-rounds');
    await tap(tester, 'autochess-round-1');
    expect(find.text('×4'), findsNothing);

    stages.failing.clear();
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('×4'), findsOneWidget);
  });

  testWidgets('an enemy links to its page only when the app has one',
      (tester) async {
    await open(tester, 'enemies');
    InkWell tile() => tester.widget(
          find
              .ancestor(of: find.text('법술 드론'), matching: find.byType(InkWell))
              .first,
        );
    expect(tile().onTap, isNull);
    await tester.pumpWidget(const SizedBox());

    await open(tester, 'enemies', otherTools: [fakeTool('enemies')]);
    expect(tile().onTap, isNotNull);
  });

  testWidgets('an enemy without a picture keeps its place', (tester) async {
    await open(tester, 'enemies');
    // The test's image service has no picture at all.
    final portraits = find.byType(EnemyPortrait);
    expect(portraits, findsWidgets);
    expect(tester.getSize(portraits.first), const Size(44, 44));
    // Without one the archive's number stands in.
    expect(find.text('A1'), findsOneWidget);
  });

  test('a map without the empty rows and columns around it', () {
    final cropped = autochessMapOf(_twoFields());
    expect((cropped.map.width, cropped.map.height), (5, 2));
    expect(
      cropped.map.tileAt(const GridPosition(row: 0, col: 0)).tileKey,
      'tile_road',
    );
    expect(
      cropped.map.tileAt(const GridPosition(row: 1, col: 4)).tileKey,
      'tile_end',
    );
    // The device moved along with its tile.
    expect(cropped.devices.single.position.row, 1);
    expect(cropped.devices.single.position.col, 3);
    // The file's placeholder enemy is not part of the map.
    expect(cropped.enemies, isEmpty);
    expect(
      [for (final gap in autochessGapsOf(cropped.map)) (gap.row, gap.col)],
      [(0, 2), (1, 2)],
    );
  });

  test('an empty map stays as it is', () {
    final empty = StageDetail(
      stageId: 'empty',
      options: _options,
      map: StageMap(
        width: 3,
        height: 2,
        tiles: [for (var i = 0; i < 6; i++) _tile('tile_empty')],
      ),
    );
    final cropped = autochessMapOf(empty);
    expect((cropped.map.width, cropped.map.height), (3, 2));
  });

  for (final size in const [_phone, _pc]) {
    testWidgets('the maps of a season at ${size.width}', (tester) async {
      await open(tester, 'maps', size: size);
      expect(
        stages.asked.single.$2.levelId,
        'Activities/ACT2AUTOCHESS/level_act2autochess_m01',
      );
      expect(find.text(_text('maps.allModes')), findsOneWidget);
      // Only the map: not the page of a stage, no enemies, no life points.
      expect(find.byType(StageDetailBody), findsNothing);
      expect(find.text('가짜 적'), findsNothing);
      expect(find.textContaining('77'), findsNothing);

      await tap(tester, 'autochess-map-act2autochess_m02');
      expect(stages.asked.last.$2.levelId, endsWith('_m02'));
      expect(
        find.text(
          _text('maps.modes', {'modes': 'AC-M-2 · 연합 방어 · 연합 · +13'}),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an address opens one of the maps', (tester) async {
    await open(
      tester,
      'maps',
      location: autochessMapPath('act2autochess', 'act2autochess_m02'),
    );
    expect(stages.asked.single.$2.levelId, endsWith('_m02'));

    // One the season does not have opens the first.
    toolRouter(tester).go(autochessMapPath('act2autochess', 'none'));
    await tester.pumpAndSettle();
    expect(stages.asked.last.$2.levelId, endsWith('_m01'));
  });

  testWidgets('the levels of a season ahead come from the region that has it',
      (tester) async {
    packs.put(
      RegionCode.kr,
      autochessPack,
      AutochessData(
        season: AutochessSeason(
          info: autochessSampleIndex.seasons.first,
          rules: autochessSampleSeason.rules,
          modes: autochessSampleSeason.modes,
          pieces: autochessSampleSeason.pieces,
          bonds: autochessSampleSeason.bonds,
          items: autochessSampleSeason.items,
          bands: autochessSampleSeason.bands,
          stages: autochessSampleSeason.stages,
        ),
      ),
      shard: 'act3autochess',
    );
    await open(tester, 'maps', season: 'act3autochess');
    final (region, level) = stages.asked.single;
    expect(region, RegionCode.kr);
    expect(level.source, RegionCode.cn);

    await tap(tester, 'autochess-page-enemies');
    await tap(tester, 'autochess-enemies-tab-rounds');
    await tap(tester, 'autochess-round-1');
    expect(stages.asked.last.$2.source, RegionCode.cn);
  });
}
