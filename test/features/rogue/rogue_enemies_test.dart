import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/rogue/rogue_enemies.dart';
import 'package:arknight_nexus/features/rogue/rogue_enemies_tab.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

final _enemies = {
  for (final id in ['rogue_1', 'rogue_6'])
    id: buildRogueEnemies(
      rogueFixtureGuides[id]!,
      rogueFixtureLevels.levels,
      rogueFixtureSnapshot.enemies,
    ),
};

RogueEnemy _enemy(String topicId, String key) =>
    _enemies[topicId]!.singleWhere((enemy) => enemy.key == key);

List<String> _operationsOf(RogueEnemy enemy, RogueEnemyFilter filter) => [
      for (final appearance in rogueAppearancesOf(enemy, filter))
        appearance.operation.id,
    ];

/// [rogueFixtureLevels] with the flags of [enemyId] in [levelId] replaced.
LevelIndexShard _levelsWith(
  String levelId,
  String enemyId, {
  bool overridden = false,
  bool stats = false,
  bool ownData = false,
  bool ruled = false,
  Map<String, num>? values,
}) {
  final json = jsonDecode(jsonEncode(rogueFixtureLevels.toJson())) as Map;
  final level = (json['levels'] as Map)[levelId] as Map;
  final enemy = (level['enemies'] as List)
      .cast<Map<String, Object?>>()
      .singleWhere((enemy) => enemy['id'] == enemyId);
  enemy['overridden'] = overridden;
  enemy['stats'] = stats;
  enemy['ownData'] = ownData;
  enemy['ruled'] = ruled;
  if (values != null) {
    enemy['values'] = values;
  }
  return LevelIndexShard.fromJson(json.cast());
}

/// An enemy of `ro6_n_1_1` and `ro6_n_3_1`, which both change its abilities
/// and not its numbers; here the second changes those too.
const _partly = 'enemy_2133_shdopl';
final _partlyLevels = _levelsWith(
  'obt/roguelike/ro6/level_rogue6_3-1',
  _partly,
  overridden: true,
  stats: true,
);

/// [_partly] with its numbers set by `ro6_n_3_1`.
final _rangeLevels = _levelsWith(
  'obt/roguelike/ro6/level_rogue6_3-1',
  _partly,
  overridden: true,
  stats: true,
  values: {'hp': 6000, 'atk': 400, 'def': 200, 'res': 20.0},
);

const _copy = 'enemy_1347_fyshp_2_b';

/// [_copy] with its numbers, and with [others] beside it that are the same
/// but for their ids.
LevelIndexShard _copyLevels([List<String> others = const []]) {
  const levelId = 'obt/roguelike/ro6/level_rogue6_3-1';
  final json = jsonDecode(
    jsonEncode(
      _levelsWith(
        levelId,
        _copy,
        overridden: true,
        stats: true,
        ownData: true,
        values: {'hp': 25000, 'atk': 650, 'def': 100, 'res': 25.0},
      ).toJson(),
    ),
  ) as Map;
  final enemies = ((json['levels'] as Map)[levelId] as Map)['enemies'] as List;
  final copy = enemies
      .cast<Map<String, Object?>>()
      .singleWhere((enemy) => enemy['id'] == _copy);
  enemies.addAll([
    for (final id in others) {...copy, 'id': id},
  ]);
  return LevelIndexShard.fromJson(json.cast());
}

/// The sixth theme with `ro6_n_3_1` named like `ro6_n_1_1`.
RogueGuide _sameNameGuide() {
  final json = jsonDecode(
    jsonEncode(rogueFixtureGuides['rogue_6']!.toJson()),
  ) as Map<String, Object?>;
  final operations = (json['operations']! as List).cast<Map<String, Object?>>();
  Map<String, Object?> of(String id) =>
      operations.singleWhere((operation) => operation['id'] == id);
  of('ro6_n_3_1')['name'] = of('ro6_n_1_1')['name'];
  return RogueGuide.fromJson(json);
}

void main() {
  group('the list', () {
    test('joins the operations of a theme with the level index', () {
      final slime = _enemy('rogue_1', 'enemy_1007_slime|0');
      expect(slime.levelType, 'NORMAL');
      expect(slime.stats!.maxHp, 550);
      expect(_operationsOf(slime, const RogueEnemyFilter()), ['ro1_n_1_1']);
      final spot = slime.appearances.single.spots.single;
      expect(spot.countAt(emergency: false), 14);
      expect(spot.mayHaveMore, isTrue, reason: 'six more in random draws');
    });

    test('lists an enemy once per reinforcement level', () {
      final ids = [
        for (final enemy in _enemies['rogue_6']!)
          if (enemy.enemyId == 'enemy_2001_duckmi') enemy.level,
      ];
      expect(ids, [0, 1]);
    });

    test('shows a copy only a level defines under the name it copies', () {
      final copy = _enemy('rogue_6', 'enemy_1347_fyshp_2_b|0');
      expect(copy.entry, isNull);
      expect(copy.stats, isNull);
      expect(copy.variantOf?.enemyId, 'enemy_1347_fyshp_2');
      expect(copy.name, copy.variantOf?.name);
    });

    test('numbers the copies of one enemy', () {
      Map<String, int?> of(LevelIndexShard levels) => {
            for (final enemy in buildRogueEnemies(
              rogueFixtureGuides['rogue_6']!,
              levels.levels,
              rogueFixtureSnapshot.enemies,
            ))
              if (enemy.variantOf?.enemyId == 'enemy_1347_fyshp_2')
                enemy.enemyId: enemy.copyNumber,
          };
      expect(of(_copyLevels()), {_copy: null});
      expect(
        of(_copyLevels(['enemy_1347_fyshp_2_c', 'enemy_1347_fyshp_2_d'])),
        {_copy: 1, 'enemy_1347_fyshp_2_c': 2, 'enemy_1347_fyshp_2_d': 3},
      );
    });

    test('numbers the operations that share a name', () {
      expect(rogueSameNameNumbers(rogueFixtureGuides['rogue_6']!), isEmpty);
      expect(
        rogueSameNameNumbers(_sameNameGuide()),
        {'ro6_n_1_1': 1, 'ro6_n_3_1': 2},
      );
    });

    test('counts by the difficulty and drops what only the other one has', () {
      const normal = RogueEnemyFilter();
      const emergency = RogueEnemyFilter(emergency: true);
      // Spawned by a group the file turns on for the emergency version.
      final hard = _enemy('rogue_6', 'enemy_1347_fyshp_2|0');
      expect(_operationsOf(hard, normal), isEmpty);
      expect(_operationsOf(hard, emergency), ['ro6_n_3_1']);
      final spot = hard.appearances.single.spots.single;
      expect(spot.countAt(emergency: true), 4);
      expect(spot.mayHaveMore, isFalse);
      // And the other way round.
      final only = _enemy('rogue_6', 'enemy_1347_fyshp_2_b|0');
      expect(_operationsOf(only, normal), ['ro6_n_3_1']);
      expect(_operationsOf(only, emergency), isEmpty);
      // A boss has no emergency version.
      final boss = _enemy('rogue_6', 'enemy_2147_shophm|0');
      expect(_operationsOf(boss, normal), ['ro6_b_5']);
      expect(_operationsOf(boss, emergency), isEmpty);
    });

    test('says for which operations the numbers of the table hold', () {
      RogueTableNumbers of(
        LevelIndexShard levels,
        String topicId,
        String enemyId, [
        RogueEnemyFilter filter = const RogueEnemyFilter(),
      ]) {
        final enemy = buildRogueEnemies(
          rogueFixtureGuides[topicId]!,
          levels.levels,
          rogueFixtureSnapshot.enemies,
        ).singleWhere((enemy) => enemy.key == '$enemyId|0');
        return rogueTableNumbersOf(
          rogueAppearancesOf(enemy, filter),
          emergency: filter.emergency,
        );
      }

      final levels = rogueFixtureLevels;
      expect(of(levels, 'rogue_1', 'enemy_1007_slime'), RogueTableNumbers.all);
      expect(of(levels, 'rogue_1', 'enemy_1014_rogue'), RogueTableNumbers.none);
      // What changes no number leaves the table's in force.
      final spots = _enemy('rogue_6', '$_partly|0')
          .appearances
          .expand((appearance) => appearance.spots);
      expect(spots.map((spot) => spot.isChanged), [true, true]);
      expect(of(levels, 'rogue_6', _partly), RogueTableNumbers.all);
      expect(of(_partlyLevels, 'rogue_6', _partly), RogueTableNumbers.some);
      // Only what the filter leaves counts.
      for (final (section, numbers) in [
        ('floor1', RogueTableNumbers.all),
        ('floor3', RogueTableNumbers.none),
      ]) {
        final filter = RogueEnemyFilter(section: section);
        expect(of(_partlyLevels, 'rogue_6', _partly, filter), numbers);
      }
      // An enemy the level defines whole, though the table has it too.
      expect(
        of(
          _levelsWith(
            'obt/roguelike/ro1/level_rogue1_1-1',
            'enemy_1007_slime',
            stats: true,
            ownData: true,
          ),
          'rogue_1',
          'enemy_1007_slime',
        ),
        RogueTableNumbers.none,
      );
    });

    test('filters by name, rank and place', () {
      final all = _enemies['rogue_6']!;
      Iterable<String> ids(RogueEnemyFilter filter) =>
          applyRogueEnemyFilter(all, filter).map((row) => row.$1.enemyId);
      expect(
        ids(const RogueEnemyFilter(levelType: 'BOSS')),
        everyElement(
          predicate<String>(
            (id) => rogueFixtureSnapshot.enemies
                .any((e) => e.enemyId == id && e.levelType == 'BOSS'),
          ),
        ),
      );
      expect(ids(const RogueEnemyFilter(levelType: 'BOSS')), isNotEmpty);
      expect(
        ids(const RogueEnemyFilter(section: 'boss')),
        contains('enemy_2147_shophm'),
      );
      expect(
        ids(const RogueEnemyFilter(section: 'floor1')),
        isNot(contains('enemy_2147_shophm')),
      );
      final name = _enemy('rogue_6', 'enemy_2147_shophm|0').name;
      expect(ids(RogueEnemyFilter(query: name)), ['enemy_2147_shophm']);
      // The copy of an enemy has no code of its own.
      final code = _enemy('rogue_6', '$_copy|0').variantOf!.enemyIndex!;
      expect(ids(RogueEnemyFilter(query: code)), contains(_copy));
    });
  });

  test('the text of a stat gives both ends of the estimate', () {
    expect(rogueStatText(1000, null, 6), '1,000');
    expect(rogueStatText(1000, 20, 1), '1,000');
    expect(rogueStatText(0, 20, 6), '0');
    expect(rogueStatText(1000, 20, 2), '1,000 → 1,200');
    expect(rogueStatText(1000, 20, 6), '1,000 → 2,000–2,488');
  });

  for (final (name, size) in rogueSizes) {
    group('on $name', () {
      final path = roguePath('rogue_6', tab: RogueTab.enemies);

      Future<void> pump(
        WidgetTester tester, {
        String? location,
        FakePackService? packs,
        _Levels? stages,
        bool ahead = false,
      }) async {
        await pumpRogue(
          tester,
          location: location ?? path,
          size: size,
          stages: stages,
          packs: packs ??
              withRogueLevels(
                (ahead ? rogueAheadFixture : rogueFixture).packs(),
              ),
        );
      }

      Future<void> reveal(WidgetTester tester, Finder finder) async {
        final list = find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        );
        for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
          await tester.drag(list.last, const Offset(0, -250));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
      }

      testWidgets('estimates for a grade and floor, with the game\'s text',
          (tester) async {
        await pump(tester);
        final topic = rogueFixtureGuides['rogue_6']!;
        final top = rogueGradedModeOf(topic)!
            .grades
            .lastWhere((grade) => grade.growth != null);
        expect(find.byType(RogueEstimatePill), findsNothing);

        await tester.tap(find.byKey(const ValueKey('rogue-enemy-grade')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('등급 ${top.grade}').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-floor')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('3번째 구역').last);
        await tester.pumpAndSettle();

        expect(find.byType(RogueEstimatePill), findsOneWidget);
        final percent = top.growth!.hpPercent;
        expect(
          find.textContaining(
            '×${(1 + percent * 2 / 100).toStringAsFixed(2)}',
          ),
          findsWidgets,
        );
        expect(find.textContaining('→'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('explains the estimate and lists the rules', (tester) async {
        await pump(tester);
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-help')));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 + N% × (구역 − 1)'), findsOneWidget);
        expect(find.textContaining('(1 + N%)^(구역 − 1)'), findsOneWidget);
        expect(find.textContaining('이 앱의 가정입니다'), findsOneWidget);
        expect(find.text('작전이 수치를 따로 정하는 적'), findsOneWidget);
        await tester.tap(find.byTooltip('닫기'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-rules')));
        await tester.pumpAndSettle();
        expect(find.text('등급 0까지의 규칙'), findsWidgets);
        expect(tester.takeException(), isNull);
      });

      testWidgets('reads an operation only when its numbers are asked for',
          (tester) async {
        final stages = _Levels();
        await pump(tester, stages: stages);
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-emergency')));
        await tester.pumpAndSettle();
        final tile =
            find.byKey(const ValueKey('rogue-enemy-enemy_1347_fyshp_2|0'));
        await reveal(tester, tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(stages.refs, isEmpty);
        expect(find.textContaining('4마리'), findsOneWidget);

        final values =
            find.byKey(const ValueKey('rogue-enemy-values-ro6_n_3_1'));
        await tester.ensureVisible(values);
        await tester.pumpAndSettle();
        await tester.tap(values);
        await tester.pumpAndSettle();
        expect(stages.refs.single.difficulty, 'FOUR_STAR');
        expect(find.text('12,345'), findsOneWidget);

        final open = find.byKey(const ValueKey('rogue-enemy-open-ro6_n_3_1'));
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(
          toolTopLocation(tester),
          rogueOperationPath('rogue_6', 'ro6_e_3_1'),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a link opens an enemy over the list, once', (tester) async {
        await pump(
          tester,
          location: rogueEnemyPath('rogue_6', 'enemy_2147_shophm'),
        );
        final name = _enemy('rogue_6', 'enemy_2147_shophm|0').name;
        expect(find.text(name), findsWidgets);
        final close = find.byTooltip('닫기');
        expect(close, findsOneWidget);
        await tester.tap(close);
        await tester.pumpAndSettle();
        // Typing builds the list again; the sheet stays closed.
        await tester.enterText(find.byType(EditableText).first, name);
        await tester.pumpAndSettle();
        expect(close, findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a link to an enemy the theme lacks shows the list',
          (tester) async {
        await pump(tester, location: rogueEnemyPath('rogue_6', 'enemy_none'));
        expect(find.byTooltip('닫기'), findsNothing);
        expect(find.byType(RogueEnemiesTab), findsOneWidget);
        expect(
          find.text(rogueTestI18n.t('rogue.enemy.unknown')),
          findsOneWidget,
        );
      });

      testWidgets('shows no numbers of an enemy every operation changes',
          (tester) async {
        await pump(
          tester,
          location: roguePath('rogue_1', tab: RogueTab.enemies),
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              // Beside those with overrides, one its level defines whole.
              _levelsWith(
                'obt/roguelike/ro1/level_rogue1_1-1',
                'enemy_1007_slime',
                stats: true,
                ownData: true,
              ),
              shard: 'obt_roguelike',
            ),
        );
        const text = '나오는 작전마다 수치가 따로 조정된 적입니다. 작전별 수치를 확인하세요.';
        for (final id in ['enemy_1007_slime', 'enemy_1014_rogue']) {
          final tile = find.byKey(ValueKey('rogue-enemy-$id|0'));
          await reveal(tester, tile);
          expect(
            find.descendant(of: tile, matching: find.text(text)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: tile, matching: find.textContaining('체력')),
            findsNothing,
          );
          await tester.tap(tile);
          await tester.pumpAndSettle();
          final sheet = find.byType(RdSheetFrame);
          expect(
            find.descendant(of: sheet, matching: find.text(text)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: sheet, matching: find.text('기본 수치')),
            findsNothing,
          );
          expect(
            find.descendant(of: sheet, matching: find.textContaining('체력')),
            findsNothing,
          );
          expect(find.textContaining('이 작전에서 수치 조정됨'), findsOneWidget);
          await tester.tap(find.byTooltip('닫기'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('keeps the numbers where only abilities change',
          (tester) async {
        await pump(tester);
        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        Finder within(Finder finder) =>
            find.descendant(of: tile, matching: finder);
        expect(within(find.text('일부 조정')), findsNothing);
        expect(within(find.textContaining('5,000')), findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('기본 수치'), findsOneWidget);
        expect(find.textContaining('이 작전에서 능력 등 조정됨'), findsNWidgets(2));
        expect(find.textContaining('이 작전에서 수치 조정됨'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says which operation changes the numbers by its rules',
          (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _levelsWith(
                'obt/roguelike/ro6/level_rogue6_3-1',
                _partly,
                ruled: true,
              ),
              shard: 'obt_roguelike',
            ),
        );
        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('기본 수치'), findsOneWidget);
        expect(
          find.text(rogueTestI18n.t('rogue.enemy.beforeRules')),
          findsOneWidget,
        );
        final row = find.byKey(
          const ValueKey('rogue-enemy-numbers-ro6_n_3_1'),
        );
        expect(
          find.descendant(
            of: row,
            matching: find.text(rogueTestI18n.t('rogue.enemy.beforeRulesMark')),
          ),
          findsOneWidget,
        );
        // The other one has the numbers above.
        expect(
          find.byKey(const ValueKey('rogue-enemy-numbers-ro6_n_1_1')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('marks an enemy only some operations change', (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _partlyLevels,
              shard: 'obt_roguelike',
            ),
        );
        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        Finder within(Finder finder) =>
            find.descendant(of: tile, matching: finder);
        expect(within(find.text('일부 조정')), findsOneWidget);
        expect(within(find.textContaining('5,000')), findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('기본 수치'), findsOneWidget);
        expect(find.textContaining('조정하지 않는 작전의 것입니다'), findsOneWidget);
        expect(find.textContaining('이 작전에서 수치 조정됨'), findsOneWidget);
        expect(find.textContaining('이 작전에서 능력 등 조정됨'), findsOneWidget);
        // The numbers above are this operation's; the other's are not known.
        expect(
          find.byKey(const ValueKey('rogue-enemy-numbers-ro6_n_1_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rogue-enemy-numbers-ro6_n_3_1')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'shows the numbers operations set, as a range where they '
          'differ', (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _rangeLevels,
              shard: 'obt_roguelike',
            ),
        );
        final top = rogueGradedModeOf(rogueFixtureGuides['rogue_6']!)!
            .grades
            .lastWhere((grade) => grade.growth != null);
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-grade')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('등급 ${top.grade}').last);
        await tester.pumpAndSettle();

        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        Finder within(Finder finder) =>
            find.descendant(of: tile, matching: finder);
        expect(within(find.text('일부 조정')), findsOneWidget);
        expect(within(find.text('체력 5,000–6,000')), findsOneWidget);
        expect(within(find.text('공격력 320–400')), findsOneWidget);
        await tester.tap(tile);
        await tester.pumpAndSettle();

        final guide = rogueFixtureGuides['rogue_6']!;
        final low = guide.operation('ro6_n_1_1')!.name;
        final high = guide.operation('ro6_n_3_1')!.name;
        expect(find.text('작전에 따라 다른 수치'), findsOneWidget);
        // HP, ATK and DEF differ, RES does not.
        expect(find.text('가장 낮음: $low\n가장 높음: $high'), findsNWidgets(3));
        expect(find.textContaining('적용하기 전의 수치입니다'), findsOneWidget);
        // Every row has its own, the third floor's with its growth.
        final percent = top.growth!.hpPercent;
        String rowOf(String id) => tester
            .widgetList<RichText>(
              find.descendant(
                of: find.byKey(ValueKey('rogue-enemy-numbers-$id')),
                matching: find.byType(RichText),
              ),
            )
            .map((text) => text.text.toPlainText())
            .join(' ');
        expect(rowOf('ro6_n_1_1'), contains('체력 5,000 공격력 320'));
        expect(rowOf('ro6_n_1_1'), isNot(contains('추정')));
        expect(
          rowOf('ro6_n_3_1'),
          contains('체력 ${rogueStatText(6000, percent, 3)} '),
        );
        expect(rowOf('ro6_n_3_1'), contains('추정 3번째 구역'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('tells operations of one name apart', (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              rogueGuidePack,
              _sameNameGuide(),
              shard: 'rogue_6',
            )
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _rangeLevels,
              shard: 'obt_roguelike',
            ),
        );
        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        final name =
            rogueFixtureGuides['rogue_6']!.operation('ro6_n_1_1')!.name;
        expect(
          find.text('가장 낮음: $name (1)\n가장 높음: $name (2)'),
          findsNWidgets(3),
        );
        for (final (id, number) in [('ro6_n_1_1', 1), ('ro6_n_3_1', 2)]) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey('rogue-enemy-op-$id')),
              matching: find.text('$name ($number)'),
            ),
            findsOneWidget,
          );
        }
        expect(find.textContaining('이름이 같은 작전에는'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says of emergency numbers that the rules are not in them',
          (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _rangeLevels,
              shard: 'obt_roguelike',
            ),
        );
        await tester.tap(find.byKey(const ValueKey('rogue-enemy-emergency')));
        await tester.pumpAndSettle();
        final tile = find.byKey(const ValueKey('rogue-enemy-$_partly|0'));
        await reveal(tester, tile);
        expect(
          find.descendant(of: tile, matching: find.text('체력 5,000–6,000')),
          findsOneWidget,
        );
        await tester.tap(tile);
        await tester.pumpAndSettle();
        // The rules can turn the order of the operations around.
        expect(find.textContaining('가장 낮음'), findsNothing);
        expect(find.textContaining('가장 높음'), findsNothing);
        expect(find.textContaining('적용하기 전의 수치입니다'), findsOneWidget);
        for (final id in ['ro6_n_1_1', 'ro6_n_3_1']) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey('rogue-enemy-numbers-$id')),
              matching: find.text('규칙 적용 전'),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows a copy with the numbers its level gives it',
          (tester) async {
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _copyLevels(),
              shard: 'obt_roguelike',
            ),
        );
        final tile = find.byKey(const ValueKey('rogue-enemy-$_copy|0'));
        await reveal(tester, tile);
        for (final text in ['체력 25,000', '변형']) {
          expect(
            find.descendant(of: tile, matching: find.text(text)),
            findsOneWidget,
          );
        }
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(find.text('작전 파일이 정한 수치'), findsOneWidget);
        expect(find.text('작전 파일에서만 정의되는 변형입니다.'), findsOneWidget);
        // One operation: its row has nothing to add.
        expect(
          find.byKey(const ValueKey('rogue-enemy-numbers-ro6_n_3_1')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('tells the copies of one enemy apart', (tester) async {
        const other = 'enemy_1347_fyshp_2_c';
        await pump(
          tester,
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _copyLevels([other]),
              shard: 'obt_roguelike',
            ),
        );
        for (final (id, label) in [(_copy, '변형 1'), (other, '변형 2')]) {
          final tile = find.byKey(ValueKey('rogue-enemy-$id|0'));
          await reveal(tester, tile);
          expect(
            find.descendant(of: tile, matching: find.text(label)),
            findsOneWidget,
          );
          await tester.tap(tile);
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(RdSheetFrame),
              matching: find.text(label),
            ),
            findsOneWidget,
          );
          await tester.tap(find.byTooltip('닫기'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('marks an enemy whose numbers every operation sets',
          (tester) async {
        await pump(
          tester,
          location: roguePath('rogue_1', tab: RogueTab.enemies),
          packs: rogueFixture.packs()
            ..put(
              RegionCode.kr,
              levelIndexPack,
              _levelsWith(
                'obt/roguelike/ro1/level_rogue1_b-1',
                'enemy_1014_rogue',
                overridden: true,
                stats: true,
                values: {'hp': 2600, 'atk': 420},
              ),
              shard: 'obt_roguelike',
            ),
        );
        final tile =
            find.byKey(const ValueKey('rogue-enemy-enemy_1014_rogue|0'));
        await reveal(tester, tile);
        for (final text in ['작전 수치', '체력 2,600', '공격력 420']) {
          expect(
            find.descendant(of: tile, matching: find.text(text)),
            findsOneWidget,
          );
        }
      });

      testWidgets('has no floors where the game gives no rate', (tester) async {
        await pump(
          tester,
          location: roguePath('rogue_1', tab: RogueTab.enemies),
        );
        expect(
          find.byKey(const ValueKey('rogue-enemy-floor')),
          findsNothing,
        );
        expect(find.textContaining('비율이 없습니다'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says that operations of another server are left out',
          (tester) async {
        await pump(tester, ahead: true);
        expect(find.textContaining('다른 서버에만 있는 작전'), findsOneWidget);
      });

      testWidgets('says so when the index is not published', (tester) async {
        final packs = rogueFixture.packs()
          ..fail(
            RegionCode.kr,
            'level_index',
            PackUnavailableReason.notPublished,
          );
        await pump(tester, packs: packs);
        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }
}

/// Levels whose one enemy has 12,345 HP.
class _Levels extends RecordingStageService {
  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    refs.add(ref);
    final entry = rogueFixtureSnapshot.enemies
        .firstWhere((enemy) => enemy.enemyId == 'enemy_1347_fyshp_2');
    final stats = EnemyStats.fromJson({
      ...entry.levels[0]!.toJson(),
      'maxHp': 12345,
    });
    return StageDetail(
      stageId: '',
      options: const StageOptions(
        characterLimit: 0,
        maxLifePoint: 0,
        initialCost: 0,
        maxCost: 0,
        costIncreaseTime: 1,
      ),
      map: const StageMap(width: 0, height: 0),
      enemies: [
        StageEnemy(
          enemyId: entry.enemyId,
          name: entry.name,
          levelType: entry.levelType,
          count: 4,
          stats: stats,
        ),
      ],
    );
  }
}
