import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_enemy_view.dart';
import 'package:arknight_nexus/features/stages/stage_map_geometry.dart';
import 'package:arknight_nexus/features/stages/stage_playback.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/level_data.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';

const _i18n = NexusI18n(RegionCode.kr);

void main() {
  late StageDetail detail;

  setUpAll(() async {
    const normalizer = StageNormalizer();
    final enemies = normalizer.enemies(
      RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
      RawEnemyHandbookTable.fromJson(
        await _fixture('enemy_handbook_table.json'),
      ),
    );
    detail = normalizer.detail(
      'main_01-07',
      RawLevelData.fromJson(await _fixture('level_main_01-07.json')),
      {for (final enemy in enemies) enemy.enemyId: enemy},
    );
  });

  group('StageMapGeometry', () {
    test('fits the cells into the width, two pixels in from the box', () {
      // The fixture map is 11 tiles wide and 7 high.
      final geometry = StageMapGeometry.fit(detail.map, const Size(554, 354));

      expect(geometry.cols, 11);
      expect(geometry.rows, 7);
      expect(geometry.inset, 2);
      expect(geometry.cell, (554 - 4) / 11);
      expect(geometry.cell, 50);
      expect(geometry.size, const Size(554, 354));

      // An empty map has nothing to place.
      final empty = StageMapGeometry.fit(
        const StageMap(width: 0, height: 0),
        const Size(300, 200),
      );
      expect(empty.cell, 0);
      expect(empty.tileAt(const Offset(10, 10)), isNull);
    });

    test('puts the bottom row last', () {
      const geometry = StageMapGeometry(rows: 7, cols: 11, cell: 50);

      // Row 0 is the game's bottom row: the lowest on screen.
      expect(geometry.centre(0, 0), const Offset(27, 327));
      expect(geometry.centre(6, 0), const Offset(27, 27));
      expect(geometry.centre(6, 10), const Offset(527, 27));
      // Between two tiles, for an enemy on its way.
      expect(geometry.centre(2.5, 4.5), const Offset(252, 202));

      // The square of a tile leaves a pixel of its cell free on every side.
      expect(geometry.tileRect(0, 0), const Rect.fromLTWH(3, 303, 48, 48));
      expect(geometry.tileRect(6, 10), const Rect.fromLTWH(503, 3, 48, 48));

      expect(
        geometry.tileAt(const Offset(2, 2)),
        const GridPosition(row: 6, col: 0),
      );
      expect(
        geometry.tileAt(const Offset(551.9, 351.9)),
        const GridPosition(row: 0, col: 10),
      );
    });

    test('centre, tileRect and tileAt agree on every tile', () {
      for (final geometry in const [
        StageMapGeometry(rows: 7, cols: 11, cell: 50),
        StageMapGeometry(rows: 7, cols: 11, cell: 56),
        // A phone's width: a cell that is no whole number of pixels.
        StageMapGeometry(rows: 9, cols: 13, cell: 324 / 13),
        StageMapGeometry(rows: 3, cols: 4, cell: 31.7, inset: 5),
      ]) {
        for (var row = 0; row < geometry.rows; row++) {
          for (var col = 0; col < geometry.cols; col++) {
            final position = GridPosition(row: row, col: col);
            final centre = geometry.centre(row.toDouble(), col.toDouble());
            final rect = geometry.tileRect(row, col);

            expect(rect.center.dx, closeTo(centre.dx, 1e-9));
            expect(rect.center.dy, closeTo(centre.dy, 1e-9));
            expect(rect.width, closeTo(geometry.cell - 2, 1e-9));
            expect(rect.height, closeTo(geometry.cell - 2, 1e-9));
            expect((Offset.zero & geometry.size).contains(centre), isTrue);

            expect(geometry.tileAt(centre), position);
            // Every corner of the drawn square, just inside it.
            for (final corner in [
              rect.topLeft + const Offset(0.01, 0.01),
              rect.topRight + const Offset(-0.01, 0.01),
              rect.bottomLeft + const Offset(0.01, -0.01),
              rect.bottomRight + const Offset(-0.01, -0.01),
            ]) {
              expect(geometry.tileAt(corner), position);
            }
          }
        }
      }
    });

    test('has no tile outside the map', () {
      const geometry = StageMapGeometry(rows: 7, cols: 11, cell: 50);

      for (final outside in const [
        Offset(1.9, 100), // the left inset
        Offset(100, 1.9), // the top inset
        Offset(552.1, 100), // the right inset
        Offset(100, 352.1), // the bottom inset
        Offset(-20, -20),
        Offset(600, 400),
      ]) {
        expect(geometry.tileAt(outside), isNull, reason: '$outside');
      }
    });
  });

  group('StageMapPainter', () {
    StageMapPainter painter({
      List<StageMapOverlay> overlays = const [],
      List<EnemyOnMap> enemies = const [],
    }) =>
        StageMapPainter(
          detail: detail,
          enemies: enemies,
          lane: null,
          laneNumbers: const {},
          overlays: overlays,
        );

    test('paints the overlays over tiles and paths, under the enemies', () {
      final enemies = StagePlayback(detail).enemiesAt(42);
      expect(enemies, isNotEmpty);
      final first = _MarkerOverlay(const Color(0xFF010203));
      final second = _MarkerOverlay(const Color(0xFF040506));
      final canvas = _RecordingCanvas();
      const size = Size(554, 354);

      painter(overlays: [first, second], enemies: enemies).paint(canvas, size);

      // Both saw the geometry the painter draws with.
      for (final overlay in [first, second]) {
        final geometry = overlay.geometries.single;
        expect(geometry.cell, 50);
        expect(geometry.rows, 7);
        expect(geometry.cols, 11);
        expect(geometry.size, size);
      }

      final calls = canvas.calls;
      final firstAt = calls.indexOf('marker ${first.color}');
      final secondAt = calls.indexOf('marker ${second.color}');
      expect(firstAt, isNonNegative);
      expect(secondAt, greaterThan(firstAt));
      // Tiles (rounded squares) and paths come before, enemy tokens
      // (circles) after.
      expect(calls.lastIndexOf('drawRRect'), lessThan(firstAt));
      expect(calls.lastIndexOf('drawPath'), inInclusiveRange(0, firstAt - 1));
      expect(calls.indexOf('drawCircle'), greaterThan(secondAt));
      // What an overlay does to the canvas is undone before the next thing.
      expect(
        calls.sublist(firstAt - 1, secondAt + 2),
        [
          'save',
          'marker ${first.color}',
          'restore',
          'save',
          'marker ${second.color}',
          'restore',
        ],
      );
    });

    test('paints as before without overlays', () {
      final enemies = StagePlayback(detail).enemiesAt(42);
      final plain = _RecordingCanvas();
      final withOverlay = _RecordingCanvas();

      painter(enemies: enemies).paint(plain, const Size(554, 354));
      painter(
        enemies: enemies,
        overlays: [_MarkerOverlay(const Color(0xFF010203))],
      ).paint(withOverlay, const Size(554, 354));

      expect(plain.calls, isNot(contains('save')));
      expect(
        withOverlay.calls.where(
          (call) =>
              call != 'save' && call != 'restore' && !call.startsWith('marker'),
        ),
        plain.calls,
      );
    });

    test('asks the overlays whether to repaint', () {
      final enemies = <EnemyOnMap>[];
      const laneNumbers = <int, int>{};
      StageMapPainter of(List<StageMapOverlay> overlays) => StageMapPainter(
            detail: detail,
            enemies: enemies,
            lane: null,
            laneNumbers: laneNumbers,
            overlays: overlays,
          );

      expect(of(const []).shouldRepaint(of(const [])), isFalse);
      expect(
        of([const _RangeOverlay(1)])
            .shouldRepaint(of([const _RangeOverlay(1)])),
        isFalse,
      );
      expect(
        of([const _RangeOverlay(2)])
            .shouldRepaint(of([const _RangeOverlay(1)])),
        isTrue,
      );
      // Added, removed, or another kind at the same place.
      expect(
        of([const _RangeOverlay(1)]).shouldRepaint(of(const [])),
        isTrue,
      );
      expect(
        of(const []).shouldRepaint(of([const _RangeOverlay(1)])),
        isTrue,
      );
      expect(
        of([const _RangeOverlay(1)]).shouldRepaint(
          of([_MarkerOverlay(const Color(0xFF010203))]),
        ),
        isTrue,
      );
      // An overlay that does not say repaints every time.
      final marker = _MarkerOverlay(const Color(0xFF010203));
      expect(of([marker]).shouldRepaint(of([marker])), isTrue);
    });
  });

  group('StagePlayer', () {
    testWidgets('hands its overlays to the map', (tester) async {
      final overlay = _MarkerOverlay(const Color(0xFF010203));
      await _pumpPlayer(tester, detail, overlays: [overlay]);

      final map = tester.getRect(_map);
      expect(_painter(tester).overlays, [overlay]);
      expect(overlay.geometries, isNotEmpty);
      // The geometry of the painted box is the one taps are read with.
      expect(overlay.geometries.last.size, map.size);
      expect(overlay.geometries.last.cell, 56);
    });

    testWidgets('reports the tile under a tap that hits no enemy',
        (tester) async {
      final taps = <GridPosition>[];
      await _pumpPlayer(tester, detail, onTileTap: taps.add);
      final map = tester.getRect(_map);
      final geometry = StageMapGeometry.fit(detail.map, map.size);
      expect(geometry.size, map.size);

      // Nothing has spawned at 0:00: every tap is a tile's.
      await tester.tapAt(map.topLeft + geometry.centre(0, 0));
      await tester.tapAt(map.topLeft + geometry.centre(6, 10));
      await tester.tapAt(
        map.topLeft + geometry.tileRect(3, 4).topLeft + const Offset(1, 1),
      );
      await tester.pump();
      expect(taps, const [
        GridPosition(row: 0, col: 0),
        GridPosition(row: 6, col: 10),
        GridPosition(row: 3, col: 4),
      ]);
      expect(find.byType(StageEnemyDetails), findsNothing);

      // The margin around the tiles is no tile.
      await tester.tapAt(map.topLeft + const Offset(1, 1));
      await tester.pump();
      expect(taps, hasLength(3));
    });

    testWidgets('a tap on an enemy picks the enemy, not the tile',
        (tester) async {
      final taps = <GridPosition>[];
      await _pumpPlayer(tester, detail, onTileTap: taps.add);

      // Seek into the battle; the time follows from where the bar is hit.
      final bar = tester.getRect(
        find.bySemanticsLabel(_i18n.t('stages.position')).first,
      );
      final playback = StagePlayback(detail);
      const fraction = 0.3;
      await tester.tapAt(
        Offset(bar.left + bar.width * fraction, bar.center.dy),
      );
      await tester.pump();
      final enemies = _painter(tester).enemies;
      expect(enemies, isNotEmpty);
      expect(
        enemies.length,
        playback.enemiesAt(playback.duration * fraction).length,
      );

      final map = tester.getRect(_map);
      final geometry = StageMapGeometry.fit(detail.map, map.size);
      final enemy = enemies.first;
      await tester.tapAt(map.topLeft + geometry.centre(enemy.row, enemy.col));
      await tester.pump();

      expect(taps, isEmpty);
      expect(_painter(tester).focus, enemy.spawn.enemyId);
      expect(find.byType(StageEnemyDetails), findsOneWidget);

      // A tile no enemy is near still reports itself.
      GridPosition? free;
      for (var row = 0; row < geometry.rows && free == null; row++) {
        for (var col = 0; col < geometry.cols; col++) {
          final near = enemies.any(
            (e) => (e.row - row).abs() < 1.5 && (e.col - col).abs() < 1.5,
          );
          if (!near) {
            free = GridPosition(row: row, col: col);
            break;
          }
        }
      }
      await tester.tapAt(
        map.topLeft +
            geometry.centre(free!.row.toDouble(), free.col.toDouble()),
      );
      await tester.pump();
      expect(taps, [free]);
      // The pick stays.
      expect(_painter(tester).focus, enemy.spawn.enemyId);
    });

    testWidgets('with tileTapsOnly a tap on an enemy is a tap on its tile',
        (tester) async {
      final taps = <GridPosition>[];
      const mapKey = Key('the-map');
      await _pumpPlayer(
        tester,
        detail,
        onTileTap: taps.add,
        tileTapsOnly: true,
        mapKey: mapKey,
      );
      final bar = tester.getRect(
        find.bySemanticsLabel(_i18n.t('stages.position')).first,
      );
      await tester.tapAt(Offset(bar.left + bar.width * 0.3, bar.center.dy));
      await tester.pump();

      // The keyed box is exactly the map.
      final map = tester.getRect(find.byKey(mapKey));
      expect(map, tester.getRect(_map));
      final geometry = StageMapGeometry.fit(detail.map, map.size);
      final enemy = _painter(tester).enemies.first;
      final point = geometry.centre(enemy.row, enemy.col);
      await tester.tapAt(map.topLeft + point);
      await tester.pump();

      expect(taps, [geometry.tileAt(point)]);
      expect(_painter(tester).focus, isNull);
      expect(find.byType(StageEnemyDetails), findsNothing);
    });

    testWidgets('without a listener a tap on a tile does nothing',
        (tester) async {
      await _pumpPlayer(tester, detail);
      final map = tester.getRect(_map);

      await tester.tapAt(map.center);
      await tester.pump();

      expect(_painter(tester).overlays, isEmpty);
      expect(_painter(tester).focus, isNull);
      expect(find.byType(StageEnemyDetails), findsNothing);
    });
  });
}

final _map = find.byWidgetPredicate(
  (widget) => widget is CustomPaint && widget.painter is StageMapPainter,
);

StageMapPainter _painter(WidgetTester tester) =>
    tester.widget<CustomPaint>(_map).painter! as StageMapPainter;

Future<void> _pumpPlayer(
  WidgetTester tester,
  StageDetail detail, {
  List<StageMapOverlay> overlays = const [],
  ValueChanged<GridPosition>? onTileTap,
  bool tileTapsOnly = false,
  Key? mapKey,
}) async {
  // Room for the whole card, so every tap lands.
  tester.view.physicalSize = const Size(1000, 1600);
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
              detail: detail,
              code: '1-7',
              i18n: _i18n,
              overlays: overlays,
              onTileTap: onTileTap,
              tileTapsOnly: tileTapsOnly,
              mapKey: mapKey,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Draws one rectangle in its colour and keeps the geometry it was given.
class _MarkerOverlay extends StageMapOverlay {
  _MarkerOverlay(this.color);

  final Color color;
  final geometries = <StageMapGeometry>[];

  @override
  void paint(Canvas canvas, StageMapGeometry geometry) {
    geometries.add(geometry);
    canvas.drawRect(geometry.tileRect(0, 0), Paint()..color = color);
  }
}

/// An overlay that knows when it changed.
class _RangeOverlay extends StageMapOverlay {
  const _RangeOverlay(this.range);

  final int range;

  @override
  void paint(Canvas canvas, StageMapGeometry geometry) {}

  @override
  bool shouldRepaint(_RangeOverlay previous) => previous.range != range;
}

/// Records the name of every drawing call; a marker overlay's rectangle is
/// recorded with its colour.
class _RecordingCanvas implements Canvas {
  final calls = <String>[];

  @override
  void drawRect(Rect rect, Paint paint) => calls.add('marker ${paint.color}');

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) =>
      calls.add('drawParagraph');

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls.add(_name(invocation.memberName));
    return null;
  }

  static String _name(Symbol symbol) {
    final text = '$symbol';
    return text.substring('Symbol("'.length, text.length - 2);
  }
}

Future<Map<String, Object?>> _fixture(String name) async {
  final text = await File('test/support/fixtures/stage/$name').readAsString();
  return Map<String, Object?>.from(jsonDecode(text) as Map);
}
