import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/stages/stage_legend.dart';
import 'package:arknight_nexus/features/stages/stage_map_geometry.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';

const _i18n = NexusI18n(RegionCode.kr);

/// Names and texts as the KR tile and device tables have them.
const _reference = RegionReference(
  tiles: {
    'tile_road': TileInfo(name: '평지', description: '근거리 유닛 배치 가능, 적이 통과 가능'),
    'tile_wall': TileInfo(name: '고지', description: '원거리 유닛 배치 가능, 적이 통과 불가'),
    'tile_start': TileInfo(
      name: '침입 포인트',
      description: '적이 전장에 진입하는 포인트',
      isFunctional: true,
    ),
    'tile_end': TileInfo(
      name: '방어 포인트',
      description: '파란색 방어 포인트, 적이 진입 시 스테이지 HP 차감',
      isFunctional: true,
    ),
    'tile_fence': TileInfo(
      name: '울타리',
      description: '근거리 유닛 배치 가능, 적이 통과 불가',
    ),
    'tile_fence_bound': TileInfo(
      name: '울타리',
      description: '근거리 유닛 배치 가능, 적이 진입 불가',
      isFunctional: true,
    ),
    'tile_telin': TileInfo(
      name: '통로 입구',
      description: '이곳으로 진입한 적이 다른 출구에서 출현',
      isFunctional: true,
    ),
    'tile_infection': TileInfo(
      name: '활성 오리지늄',
      description: '배치된 아군 유닛 및 지나간 적이 <@lv.item>공격력</>과 공격 속도 증가 효과 획득',
      isFunctional: true,
    ),
    // A row without a name says nothing.
    'tile_nameless': TileInfo(name: ''),
  },
  traps: {'trap_001_crate': '장애물', 'trap_002_emp': '충격장치'},
);

/// Four tiles wide, three high. Top row first here; the map stores the
/// bottom row first.
const _rows = [
  ['tile_wall', 'tile_creep', 'tile_telin', 'tile_infection'],
  ['tile_fence', 'tile_fence', 'tile_fence_bound', 'tile_infection'],
  ['tile_start', 'tile_road', 'tile_nameless', 'tile_end'],
];

final _detail = StageDetail(
  stageId: 'test',
  options: const StageOptions(
    characterLimit: 8,
    maxLifePoint: 3,
    initialCost: 10,
    maxCost: 99,
    costIncreaseTime: 1,
  ),
  map: StageMap(
    width: 4,
    height: 3,
    tiles: [
      for (final row in _rows.reversed)
        for (final key in row)
          StageTile(
            tileKey: key,
            heightType: key == 'tile_wall' ? 'HIGHLAND' : 'LOWLAND',
            buildableType: 'MELEE',
            passableMask: 'ALL',
          ),
    ],
  ),
  devices: const [
    StageDevice(
      characterKey: 'trap_001_crate',
      position: GridPosition(row: 0, col: 1),
    ),
    StageDevice(
      characterKey: 'trap_001_crate',
      position: GridPosition(row: 1, col: 0),
    ),
    // One the level places later, where one stands from the start.
    StageDevice(
      characterKey: 'trap_001_crate',
      position: GridPosition(row: 2, col: 0),
      hidden: true,
    ),
    // A device the region's data does not name.
    StageDevice(
      characterKey: 'trap_999_new',
      position: GridPosition(row: 2, col: 3),
    ),
  ],
);

void main() {
  group('the legend of a map', () {
    final legend = stageLegend(_detail, _reference);

    test('lists the special tiles by name and text, top row first', () {
      expect(
        [
          for (final entry in legend)
            if (entry.listed && !entry.isDevice)
              (entry.key, entry.name, _cells(entry)),
        ],
        [
          ('tile_telin', '통로 입구', '2:2'),
          ('tile_infection', '활성 오리지늄', '2:3 1:3'),
          // Two tiles of one name whose texts differ are two entries.
          ('tile_fence', '울타리', '1:0 1:1'),
          ('tile_fence_bound', '울타리', '1:2'),
        ],
      );
      expect(
        legend.firstWhere((entry) => entry.key == 'tile_infection').description,
        contains('<@lv.item>공격력</>'),
      );
    });

    test('lists the devices by id, the ones that come later apart', () {
      expect(
        [
          for (final entry in legend)
            if (entry.isDevice)
              (entry.key, entry.name, entry.later, _cells(entry)),
        ],
        [
          ('trap_001_crate', '장애물', false, '0:1 1:0'),
          ('trap_001_crate#later', '장애물', true, '2:0'),
          // Without a name in the data the id stands in.
          ('trap_999_new', 'trap_999_new', false, '2:3'),
        ],
      );
      expect(
        legend.where((entry) => entry.isDevice).map((e) => e.description),
        everyElement(isEmpty),
      );
      expect(
        legend.where((entry) => entry.isDevice).map((e) => e.listed),
        everyElement(isTrue),
      );
    });

    test('keeps the plain tiles for a tap only, and skips unknown ones', () {
      expect(
        [
          for (final entry in legend)
            if (!entry.listed) (entry.key, entry.name, _cells(entry)),
        ],
        [
          ('tile_wall', '고지', '2:0'),
          ('tile_start', '침입 포인트', '0:0'),
          ('tile_road', '평지', '0:1'),
          ('tile_end', '방어 포인트', '0:3'),
        ],
      );
      final keys = {for (final entry in legend) entry.key};
      expect(keys, isNot(contains('tile_creep')));
      expect(keys, isNot(contains('tile_nameless')));
    });

    test('a region without the tables has no legend but the device ids', () {
      final bare = stageLegend(_detail, const RegionReference());

      expect(bare.map((entry) => entry.key), [
        'trap_001_crate',
        'trap_001_crate#later',
        'trap_999_new',
      ]);
      expect(bare.first.name, 'trap_001_crate');
    });
  });

  group('a device of a region ahead', () {
    final legend = stageLegend(
      _detail,
      _reference,
      ahead: const PreviewData(
        bySource: {
          'en': PreviewContent(),
          'cn': PreviewContent(
            devices: {
              'trap_001_crate': (name: '障碍物', description: ''),
              'trap_999_new': (name: '落魄士兵', description: '士兵。'),
            },
          ),
        },
      ),
    );

    test('has the name and the text from there', () {
      expect(
        [
          for (final entry in legend)
            if (entry.isDevice) (entry.name, entry.description, entry.source),
        ],
        [
          (_reference.traps['trap_001_crate'], '', null),
          (_reference.traps['trap_001_crate'], '', null),
          ('落魄士兵', '士兵。', 'cn'),
        ],
      );
    });

    testWidgets('says where its text is from', (tester) async {
      await _pumpPlayer(tester, const Size(1440, 900), legend);

      expect(find.text('落魄士兵'), findsOneWidget);
      expect(
        tester
            .widgetList<UnreleasedBadge>(find.byType(UnreleasedBadge))
            .map((badge) => badge.label),
        ['미실장 · CN'],
      );
    });
  });

  group('the text of a device', () {
    // As the KR character table has it.
    const text = '아군의 치료를 받을 수 <@ba.kw>없음</>';
    final described = RegionReference(
      tiles: _reference.tiles,
      traps: _reference.traps,
      trapDescriptions: const {'trap_001_crate': text},
    );

    test('stands on every entry of the device, the later one too', () {
      expect(
        [
          for (final entry in stageLegend(_detail, described))
            if (entry.isDevice) (entry.key, entry.description),
        ],
        [
          ('trap_001_crate', text),
          ('trap_001_crate#later', text),
          ('trap_999_new', ''),
        ],
      );
    });

    testWidgets('is shown without its markup', (tester) async {
      await _pumpPlayer(
        tester,
        const Size(1440, 900),
        stageLegend(_detail, described),
      );

      expect(
        find.text('아군의 치료를 받을 수 없음', findRichText: true),
        findsNWidgets(2),
      );
      // One device still has none.
      expect(find.text(_i18n.t('stages.legend.deviceNote')), findsOneWidget);
    });

    testWidgets('leaves no note when every device has one', (tester) async {
      await _pumpPlayer(
        tester,
        const Size(1440, 900),
        [
          for (final entry in stageLegend(_detail, described))
            if (entry.key != 'trap_999_new') entry,
        ],
      );

      expect(find.text('장애물'), findsNWidgets(2));
      expect(find.text(_i18n.t('stages.legend.deviceNote')), findsNothing);
    });
  });

  test('a game text is drawn with its styled and coloured stretches', () {
    const base = TextStyle(fontSize: 13);
    final span = stageTextSpan(
      '<@lv.item><충격장치></> 초기 위험 등급 <color=#EDA85A>3</color>, '
      '<color=#000080>어두운 색</color>',
      style: base,
    );

    expect(span.style, base);
    expect(span.toPlainText(), '<충격장치> 초기 위험 등급 3, 어두운 색');
    final [name, plain, level, _, dark] = span.children!.cast<TextSpan>();
    expect(name.style!.fontWeight, FontWeight.w700);
    expect(plain.style, isNull);
    expect(level.style!.color, const Color(0xFFEDA85A));
    // A colour the dark cards would swallow is lightened, not kept.
    expect(dark.style!.color!.computeLuminance(), greaterThan(0.15));
    expect(dark.style!.color, isNot(const Color(0xFF000080)));
  });

  for (final MapEntry(key: label, value: size) in {
    '390x844': const Size(390, 844),
    '1440x900': const Size(1440, 900),
  }.entries) {
    group('the legend under the map, $label', () {
      final legend = stageLegend(_detail, _reference);
      final phone = size.width < 600;
      final heading = find.textContaining(_i18n.t('stages.legend.special'));

      Future<void> open(WidgetTester tester) async {
        if (phone) {
          await tester.ensureVisible(heading);
          await tester.tap(heading);
          await tester.pump();
        }
      }

      testWidgets('marks the special tiles and names what the map has',
          (tester) async {
        await _pumpPlayer(tester, size, legend);

        final overlay = _legendOverlay(tester);
        expect(
          overlay.tiles.map((tile) => '${tile.row}:${tile.col}'),
          ['2:2', '2:3', '1:3', '1:0', '1:1', '1:2'],
        );
        expect(overlay.picked, isEmpty);
        expect(find.text(_i18n.t('stages.tileHint')), findsOneWidget);
        expect(heading, findsOneWidget);

        if (phone) {
          // Seven rows start folded on a phone: their names stand in.
          expect(find.byType(StageLegendText), findsNothing);
          expect(
            find.text('통로 입구 · 활성 오리지늄 · 울타리 · 장애물 · trap_999_new'),
            findsOneWidget,
          );
          await open(tester);
        }
        expect(find.byType(StageLegendText), findsNWidgets(7));
        expect(find.text('통로 입구'), findsOneWidget);
        expect(find.text('이곳으로 진입한 적이 다른 출구에서 출현'), findsOneWidget);
        expect(find.text('장애물'), findsNWidgets(2));
        expect(find.text(_i18n.t('stages.legend.later')), findsOneWidget);
        expect(find.text(_i18n.t('stages.legend.hint')), findsOneWidget);
        // The devices have no texts here, and the page says so.
        expect(find.text(_i18n.t('stages.legend.deviceNote')), findsOneWidget);
        // The plain tiles are not listed.
        expect(find.text('평지'), findsNothing);
        expect(tester.takeException(), isNull);

        // The heading folds the rows away again.
        await tester.ensureVisible(heading);
        await tester.tap(heading);
        await tester.pump();
        expect(find.byType(StageLegendText), findsNothing);
      });

      testWidgets('a row rings its tiles on the map, and again clears them',
          (tester) async {
        await _pumpPlayer(tester, size, legend);
        await open(tester);

        final row = find.text('활성 오리지늄');
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pump();
        expect(
          _legendOverlay(tester).picked.map((t) => '${t.row}:${t.col}'),
          ['2:3', '1:3'],
        );
        // Picked in the list, the text is already there to read.
        expect(find.byType(StageTileInfo), findsNothing);

        await tester.tap(row);
        await tester.pump();
        expect(_legendOverlay(tester).picked, isEmpty);
      });

      testWidgets('a tapped tile says what it is, a device on it included',
          (tester) async {
        final taps = <GridPosition>[];
        await _pumpPlayer(tester, size, legend, onTileTap: taps.add);

        Future<void> tapTile(int row, int col) async {
          await tester.ensureVisible(_map);
          await tester.pump();
          final box = tester.getRect(_map);
          final geometry = StageMapGeometry.fit(_detail.map, box.size);
          await tester.tapAt(
            box.topLeft + geometry.centre(row.toDouble(), col.toDouble()),
          );
          await tester.pump();
        }

        List<String> infoNames() => [
              for (final text in tester.widgetList<StageLegendText>(
                find.descendant(
                  of: find.byType(StageTileInfo),
                  matching: find.byType(StageLegendText),
                ),
              ))
                text.entry.name,
            ];

        // A special tile: every tile of its kind is ringed.
        await tapTile(1, 3);
        expect(infoNames(), ['활성 오리지늄']);
        expect(
          _legendOverlay(tester).picked.map((t) => '${t.row}:${t.col}'),
          ['2:3', '1:3'],
        );
        expect(taps, [const GridPosition(row: 1, col: 3)]);

        // A plain tile with a device: both, and only that tile is ringed
        // next to the device's.
        await tapTile(0, 1);
        expect(infoNames(), ['장애물', '평지']);
        expect(
          _legendOverlay(tester).picked.map((t) => '${t.row}:${t.col}'),
          ['0:1', '1:0'],
        );
        expect(
          find.descendant(
            of: find.byType(StageTileInfo),
            matching: find.text('근거리 유닛 배치 가능, 적이 통과 가능'),
          ),
          findsOneWidget,
        );

        // A plain tile alone.
        await tapTile(2, 0);
        expect(infoNames(), ['장애물', '고지']);
        await tapTile(0, 0);
        expect(infoNames(), ['침입 포인트']);
        expect(
          _legendOverlay(tester).picked.map((t) => '${t.row}:${t.col}'),
          ['0:0'],
        );

        // A tile the data does not know clears the panel.
        await tapTile(2, 1);
        expect(find.byType(StageTileInfo), findsNothing);
        expect(_legendOverlay(tester).picked, isEmpty);

        // The panel closes by its button.
        await tapTile(0, 3);
        expect(infoNames(), ['방어 포인트']);
        await tester.tap(find.byTooltip(_i18n.t('stages.legend.close')));
        await tester.pump();
        expect(find.byType(StageTileInfo), findsNothing);
        expect(_legendOverlay(tester).picked, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a short legend is open on every screen', (tester) async {
        await _pumpPlayer(
          tester,
          size,
          [
            for (final entry in legend)
              if (entry.key == 'tile_telin' || !entry.listed) entry,
          ],
        );

        expect(find.byType(StageLegendText), findsOneWidget);
        expect(find.text('통로 입구'), findsOneWidget);
        // No device, no note about device texts.
        expect(find.text(_i18n.t('stages.legend.deviceNote')), findsNothing);
      });

      testWidgets('without a legend the map has neither marks nor a list',
          (tester) async {
        await _pumpPlayer(tester, size, const []);

        expect(_painter(tester).overlays, isEmpty);
        expect(heading, findsNothing);
        expect(find.text(_i18n.t('stages.tileHint')), findsNothing);
      });

      testWidgets('only plain tiles: a tap still answers, nothing is listed',
          (tester) async {
        await _pumpPlayer(
          tester,
          size,
          [
            for (final entry in legend)
              if (!entry.listed) entry,
          ],
        );

        expect(heading, findsNothing);
        expect(_legendOverlay(tester).tiles, isEmpty);
        expect(find.text(_i18n.t('stages.tileHint')), findsOneWidget);
      });
    });
  }
}

String _cells(StageLegendEntry entry) => entry.positions
    .map((position) => '${position.row}:${position.col}')
    .join(' ');

final _map = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is StageMapPainter,
);

StageMapPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_map).painter! as StageMapPainter;

StageLegendOverlay _legendOverlay(WidgetTester tester) =>
    _painter(tester).overlays.whereType<StageLegendOverlay>().single;

Future<void> _pumpPlayer(
  WidgetTester tester,
  Size size,
  List<StageLegendEntry> legend, {
  ValueChanged<GridPosition>? onTileTap,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
      ],
      child: MaterialApp(
        theme: NexusTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: StagePlayer(
              detail: _detail,
              code: 'T-1',
              i18n: _i18n,
              legend: legend,
              onTileTap: onTileTap,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
