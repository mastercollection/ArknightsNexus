import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/dps/dps_chart.dart';
import 'package:arknight_nexus/features/dps/dps_controller.dart';
import 'package:arknight_nexus/features/dps/dps_format.dart';
import 'package:arknight_nexus/features/dps/dps_screen.dart';
import 'package:arknight_nexus/features/dps/dps_tool.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/dps/dps_curve.dart';
import 'package:arknight_nexus/services/dps/dps_engine.dart';
import 'package:arknight_nexus/services/dps/dps_loadout.dart';
import 'package:arknight_nexus/services/dps/dps_rules.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../services/dps/dps_fixtures.dart';
import '../../support/tool_test_support.dart';
import '../enemies/enemy_test_support.dart';
import '../home/home_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _sizes = {'phone': _phone, 'PC': _pc};

const _exusiai = 'char_103_angel';
const _silverAsh = 'char_172_svrash';
const _eyjafjalla = 'char_180_amgoat';
const _chen = 'char_010_chen';
const _kroos = 'char_124_kroos';
const _ansel = 'char_212_ansel';
const _shining = 'char_147_shining';
const _nearl = 'char_148_nearl';
const _reed = 'char_1020_reed2';
const _kaltsit = 'char_003_kalts';
const _magallan = 'char_248_mgllan';
const _dawnstreak = 'char_1050_chen3';

/// Every fixture operator by id.
final _all = {
  ...dpsTalentOperators,
  ...dpsHealers,
  ...dpsSummoners,
  ...dpsOperators,
};

/// Lists the fixture's operators with their branches, which the picker
/// needs.
class _Operators extends HomeFakeOperatorService {
  _Operators({List<OperatorDetail>? details})
      : super(details: details ?? _all.values.toList());

  /// Whether reading an operator fails.
  bool broken = false;

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      broken
          ? throw StateError('read')
          : await super.getOperatorDetail(region, operatorId);

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async => [
        for (final detail in details)
          OperatorSummary(
            id: detail.id,
            name: detail.name,
            rarity: detail.rarity,
            profession: detail.profession,
            branch: detail.branch,
            thumbnailHue: 0,
            facets: detail.facets,
          ),
      ];
}

late HomeMemoryUserDataRepository _repository;

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  String? location,
  UserData userData = const UserData(),
  _Operators? operators,
  List<Override> overrides = const [],
}) {
  _repository = HomeMemoryUserDataRepository(userData);
  final enemies = EnemyFixture.load();
  return pumpTool(
    tester,
    tool: dpsTool,
    size: size,
    location: location,
    overrides: [
      operatorServiceProvider.overrideWithValue(operators ?? _Operators()),
      regionSnapshotOfProvider
          .overrideWith((ref, _) async => enemies.snapshot()),
      userDataRepositoryProvider.overrideWithValue(_repository),
      userDataServiceProvider.overrideWithValue(UserDataService(_repository)),
      ...overrides,
    ],
  );
}

/// User data with a comparison of [operatorIds], each fully raised, with a
/// line for every operator the chart has a colour for.
UserData _saved(
  List<String> operatorIds, {
  DpsMode mode = DpsMode.damage,
  DpsEnemy enemy = const DpsEnemy(),
  int allies = 1,
}) =>
    UserData(
      toolState: {
        'dps': DpsPageState(
          mode: mode,
          enemy: enemy,
          allies: allies,
          loadouts: [
            for (final (index, id) in operatorIds.indexed)
              DpsLoadout.full(_all[id]!, id: index + 1).copyWith(
                lines: {if (index < dpsChartLines) 0: index},
              ),
          ],
        ).toJson(),
      },
    );

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DpsScreen)));

DpsController _controller(WidgetTester tester) =>
    _container(tester).read(dpsControllerProvider);

Finder _key(String name) => find.byKey(Key('dps-$name'));

Finder _row(int loadout, [int skill = 0]) =>
    find.byKey(ValueKey('dps-row-$loadout-$skill'));

/// The page has two panes on a PC and two tabs on a phone.
Future<void> _openTab(WidgetTester tester, String tab) async {
  final finder = _key('tab-$tab');
  if (finder.evaluate().isNotEmpty) {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _in(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

/// The rows from top to bottom, as loadout ids.
List<int> _order(WidgetTester tester) {
  final rows = [
    for (final loadout in _controller(tester).loadouts)
      if (_row(loadout.id).evaluate().isNotEmpty)
        (tester.getTopLeft(_row(loadout.id)).dy, loadout.id),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, id) in rows) id];
}

void main() {
  test('adding decides by the operator what it can be compared in', () {
    expect(dpsModesOf(_all[_exusiai]!), {DpsMode.damage});
    expect(dpsModesOf(_all[_shining]!), {DpsMode.healing});
    expect(dpsModesOf(_all[_nearl]!), {DpsMode.damage, DpsMode.healing});
    // Mon3tr's damage and her own healing.
    expect(dpsModesOf(_all[_kaltsit]!), {DpsMode.damage, DpsMode.healing});
    expect(
      dpsLineSkills(
        _all[_magallan]!,
        DpsLoadout.full(_all[_magallan]!, id: 1),
      ).where((line) => line >= dpsSummonLine),
      isNotEmpty,
    );
  });

  test('everything the numbers can leave out has a name', () {
    for (final region in RegionCode.values) {
      final i18n = NexusI18n(region);
      for (final gap in DpsGap.values) {
        final key = 'dps.gap.${gap.name}';
        expect(i18n.t(key), isNot(key), reason: '$key in ${region.value}');
      }
    }
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    group('on a $name', () {
      testWidgets('starts empty, labelled as an estimate', (tester) async {
        await _pump(tester, size);
        expect(find.text('추정치'), findsOneWidget);
        expect(find.text('비교할 오퍼레이터가 없습니다'), findsOneWidget);
        await _openTab(tester, 'results');
        expect(find.text('아직 결과가 없습니다'), findsOneWidget);
        expect(find.textContaining('제외: 조건이나 확률이 붙은 재능'), findsOneWidget);
        expect(find.byType(DpsChart), findsNothing);
      });

      testWidgets('added operators get a row for each skill', (tester) async {
        await _pump(tester, size);
        await _tap(tester, _key('add'));
        final picker = find.byKey(const ValueKey('operator-picker-search'));
        Future<void> pick(String id) async {
          await tester.enterText(
            _in(picker, find.byType(EditableText)),
            dpsOperators[id]!.name,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(ValueKey('operator-picker-$id')));
          await tester.pumpAndSettle();
        }

        // A healer has no damage to compare.
        await tester.enterText(
          _in(picker, find.byType(EditableText)),
          dpsOperators[_ansel]!.name,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('operator-picker-$_ansel')),
          findsNothing,
        );

        await pick(_eyjafjalla);
        await pick(_exusiai);
        await tester.tap(find.byKey(const ValueKey('operator-picker-confirm')));
        await tester.pumpAndSettle();

        final loadouts = _controller(tester).loadouts;
        expect(
          [for (final loadout in loadouts) loadout.operatorId],
          [_eyjafjalla, _exusiai],
        );
        // Neither the account nor the plan has them.
        expect(loadouts.first.elite, 2);
        expect(loadouts.first.level, 90);
        expect(find.text('2/24'), findsOneWidget);

        await _openTab(tester, 'results');
        expect(_row(1, 0), findsOneWidget);
        expect(_row(1, 1), findsOneWidget);
        expect(_row(2, 0), findsOneWidget);
        // Ignition weakens the enemy, which the numbers leave out.
        expect(_in(_row(1, 0), find.text('일부만 반영')), findsOneWidget);
        expect(
          _in(
            _row(1, 0),
            find.textContaining(
              '제외: 방어력·마법 저항 감소',
              findRichText: true,
            ),
          ),
          findsOneWidget,
        );
        expect(_in(_row(2, 0), find.text('일부만 반영')), findsNothing);
      });

      testWidgets('the numbers are those of the engine', (tester) async {
        const enemy = DpsEnemy(defense: 300, resistance: 10, hp: 20000);
        await _pump(tester, size, userData: _saved([_exusiai], enemy: enemy));
        await _openTab(tester, 'results');
        final detail = dpsOperators[_exusiai]!;
        final numbers = dpsProfile(
          detail,
          DpsLoadout.full(detail, id: 1),
          skillIndex: 0,
        )!
            .against(enemy);
        for (final value in [
          numbers.normalDps!,
          numbers.skillDps!,
          numbers.average!,
        ]) {
          final text = value.round().toString().replaceAllMapped(
                RegExp(r'\B(?=(\d{3})+$)'),
                (_) => ',',
              );
          expect(_in(_row(1), find.text(text)), findsOneWidget);
        }
        expect(
          _in(_row(1), find.text('${numbers.normalHitsToKill}타')),
          findsOneWidget,
        );
        // A tap shows the values behind them.
        expect(_in(_row(1), find.textContaining('공격 간격')), findsNothing);
        await _tap(tester, _in(_row(1), find.byIcon(Icons.expand_more)));
        expect(
          _in(
            _row(1),
            find.textContaining('SP 30 · 자동 회복', findRichText: true),
          ),
          findsOneWidget,
        );
      });

      testWidgets('the enemy is set by steps, by hand and reset',
          (tester) async {
        await _pump(tester, size);
        await _tap(tester, _key('enemy-def-up'));
        await _tap(tester, _key('enemy-def-up'));
        await _tap(tester, _key('enemy-res-up'));
        await _tap(tester, _key('enemy-count-up'));
        await tester.enterText(
          _in(_key('enemy-hp'), find.byType(EditableText)),
          '12345',
        );
        await tester.pumpAndSettle();
        expect(
          _controller(tester).enemy,
          const DpsEnemy(defense: 100, resistance: 5, hp: 12345, count: 2),
        );
        // A step goes to the next round number.
        await _tap(tester, _key('enemy-hp-down'));
        expect(_controller(tester).enemy.hp, 12000);
        await _tap(tester, _key('enemy-reset'));
        expect(_controller(tester).enemy, const DpsEnemy());
      });

      testWidgets('large text keeps the enemies to pick whole', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, size);
        await _tap(tester, _key('enemy-pick'));
        expect(_key('enemy-enemy_1007_slime'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an enemy of the archive fills the values', (tester) async {
        await _pump(tester, size);
        await _tap(tester, _key('enemy-pick'));
        expect(_key('enemy-enemy_1007_slime'), findsOneWidget);
        await _tap(tester, _key('enemy-rank-BOSS'));
        expect(_key('enemy-enemy_1007_slime'), findsNothing);
        await tester.enterText(
          _in(_key('enemy-search'), find.byType(EditableText)),
          '살라스',
        );
        await tester.pumpAndSettle();
        expect(_key('enemy-enemy_1506_patrt'), findsNothing);
        await _tap(tester, _key('enemy-enemy_1522_captan'));

        expect(find.text('판초 살라스'), findsOneWidget);
        final enemy = _controller(tester).enemy;
        expect((enemy.defense, enemy.resistance, enemy.hp), (750, 30, 27000));
        // Its reinforced level.
        await _tap(tester, find.text('강화 1'));
        expect(_controller(tester).enemy.defense, 850);
        expect(_controller(tester).enemy.hp, 35000);
        // A value changed by hand is no longer that enemy's.
        await _tap(tester, _key('enemy-def-up'));
        expect(_controller(tester).enemy.enemyId, isNull);
        expect(_controller(tester).enemy.defense, 900);
        expect(find.text('판초 살라스'), findsNothing);
      });

      testWidgets('the settings change the build', (tester) async {
        await _pump(tester, size, userData: _saved([_chen]));
        await _tap(tester, _key('open-1'));
        DpsLoadout loadout() => _controller(tester).loadouts.first;
        expect(loadout().moduleId, 'uniequip_003_chen');

        await _tap(tester, _key('potential-6'));
        expect(loadout().potential, 6);
        await _tap(tester, _key('stage-1'));
        expect(loadout().moduleStage, 1);
        // At Elite 1 the module goes and the level follows.
        await _tap(tester, _key('elite-1'));
        expect(loadout().elite, 1);
        expect(loadout().level, 80);
        expect(_key('module'), findsNothing);
        expect(find.textContaining('모듈을 장착할 수 없습니다'), findsOneWidget);
        // At Elite 0 the skill is not open: a row for the attacks alone.
        await _tap(tester, _key('elite-0'));
        await _openTab(tester, 'results');
        expect(
          _in(_row(1), find.textContaining('스킬 없음')),
          findsOneWidget,
        );
        await _openTab(tester, 'setup');
        await _tap(tester, _key('preset-full'));
        expect(loadout().elite, 2);
        expect(loadout().moduleStage, 3);

        await _tap(tester, _key('duplicate'));
        expect(_controller(tester).loadouts, hasLength(2));
        expect(find.textContaining('#2'), findsWidgets);
        await _tap(tester, _key('remove'));
        expect(_controller(tester).loadouts, hasLength(1));
      });

      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('the note keeps its lines at text x$scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pump(tester, size, userData: _saved([_kroos]));
          await _openTab(tester, 'results');
          final note = find.text(
            const NexusI18n(RegionCode.kr).t('dps.estimate.note'),
          );
          expect(tester.takeException(), isNull);
          expect(
            tester.getSize(note).width,
            greaterThan(scale * 100),
          );
        });
      }

      testWidgets('rows are sorted by any number', (tester) async {
        await _pump(
          tester,
          size,
          userData: _saved([_kroos, _exusiai, _silverAsh]),
        );
        await _openTab(tester, 'results');
        // By the cycle average, best first.
        expect(_order(tester), [2, 3, 1]);

        Future<void> sortBy(String metric, String label) async {
          if (size == _pc) {
            await _tap(tester, _key('sort-$metric'));
          } else {
            await _tap(tester, _key('sort'));
            await tester.tap(find.text(label).last);
            await tester.pumpAndSettle();
          }
        }

        await sortBy('normal', '평타 DPS');
        final best = _order(tester);
        if (size == _pc) {
          await _tap(tester, _key('sort-normal'));
        } else {
          await _tap(tester, _key('sort-direction'));
        }
        expect(_order(tester), best.reversed);
        // Kroos' skill is over at once: no DPS, so it stays at the end.
        await sortBy('skill', '스킬 중 DPS');
        expect(_order(tester).last, 1);
      });

      testWidgets('the chart draws the chosen skills', (tester) async {
        await _pump(tester, size, userData: _saved([_exusiai, _kroos]));
        await _openTab(tester, 'results');
        final chart = find.byType(DpsChart);
        expect(_in(chart, find.byType(DpsLineSwatch)), findsNWidgets(2));
        await _tap(tester, _key('line-2-0'));
        expect(_in(chart, find.byType(DpsLineSwatch)), findsOneWidget);
        await _tap(tester, _key('line-2-0'));

        await _tap(tester, _key('axis-resistance'));
        expect(_controller(tester).axis, DpsAxis.resistance);
        expect(_in(chart, find.text('마법 저항 0')), findsOneWidget);
        // The numbers under the chart follow the pointer.
        await _tap(tester, _key('chart'));
        expect(_in(chart, find.text('마법 저항 0')), findsNothing);
        if (size == _phone) {
          await _tap(tester, _key('chart-back'));
          expect(_in(chart, find.text('마법 저항 0')), findsOneWidget);
        }

        // An instant skill has no DPS of its own; the chart says so.
        await _tap(tester, _key('chart-metric'));
        await tester.tap(find.text('스킬 중 DPS').last);
        await tester.pumpAndSettle();
        expect(_in(chart, find.byType(DpsLineSwatch)), findsOneWidget);
        expect(
          _in(chart, find.textContaining('값이 없는 스킬: 크루스')),
          findsOneWidget,
        );
      });

      testWidgets('healing is a mode of its own', (tester) async {
        await _pump(
          tester,
          size,
          userData: _saved([_shining, _nearl, _exusiai]),
        );
        // Shining deals no damage.
        expect(find.textContaining('공격으로 피해를 주지 않아'), findsOneWidget);
        await _tap(tester, _key('mode-healing'));
        expect(find.textContaining('아군을 치유하지 않아'), findsOneWidget);
        expect(_key('enemy-def'), findsNothing);
        await _tap(tester, _key('enemy-allies-up'));
        await _tap(tester, _key('enemy-allies-up'));
        expect(_controller(tester).allies, 3);

        await _openTab(tester, 'results');
        expect(_row(1, 0), findsOneWidget);
        expect(_row(1, 1), findsOneWidget);
        expect(_row(2, 0), findsOneWidget);
        expect(_row(3, 0), findsNothing);
        expect(find.byType(DpsChart), findsNothing);
        expect(_key('line-1-0'), findsNothing);
        expect(find.text('평균 DPS', findRichText: true), findsNothing);
        expect(
          find.textContaining('평균 HPS', findRichText: true),
          findsWidgets,
        );
        final detail = dpsHealers[_shining]!;
        final numbers = dpsHealProfile(
          detail,
          DpsLoadout.full(detail, id: 1),
          skillIndex: 0,
        )!
            .against(const DpsEnemy(), allies: 3);
        expect(
          _in(_row(1), find.text(numbers.average!.round().toString())),
          findsOneWidget,
        );
        // Auto-Protect's barrier is no healing.
        expect(
          _in(
            _row(1, 1),
            find.textContaining('제외: 배리어', findRichText: true),
          ),
          findsOneWidget,
        );
        // Her talent is among the values behind the numbers.
        await _tap(tester, _in(_row(1), find.byIcon(Icons.expand_more)));
        expect(
          _in(
            _row(1),
            find.textContaining('법전 · 공격 속도 +10', findRichText: true),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('최대 12명까지'), findsOneWidget);
      });

      testWidgets('the enemy counts for those who heal by damage',
          (tester) async {
        await _pump(
          tester,
          size,
          userData: _saved([_reed], mode: DpsMode.healing),
        );
        expect(_key('enemy-def'), findsOneWidget);
        await _openTab(tester, 'results');
        await _tap(tester, _in(_row(1), find.byIcon(Icons.expand_more)));
        expect(
          _in(
            _row(1),
            find.textContaining('대미지의 50% 치유', findRichText: true),
          ),
          findsOneWidget,
        );
      });

      testWidgets('the healing mode adds healers', (tester) async {
        await _pump(tester, size);
        await _tap(tester, _key('mode-healing'));
        await _tap(tester, _key('add'));
        final picker = find.byKey(const ValueKey('operator-picker-search'));
        Finder option(String id) => find.byKey(ValueKey('operator-picker-$id'));
        await tester.enterText(
          _in(picker, find.byType(EditableText)),
          _all[_exusiai]!.name,
        );
        await tester.pumpAndSettle();
        expect(option(_exusiai), findsNothing);
        await tester.enterText(
          _in(picker, find.byType(EditableText)),
          _all[_nearl]!.name,
        );
        await tester.pumpAndSettle();
        expect(option(_nearl), findsOneWidget);
      });

      testWidgets('a summon has a line of its own', (tester) async {
        await _pump(tester, size, userData: _saved([_kaltsit]));
        final detail = _all[_kaltsit]!;
        final index = detail.tokens.indexWhere(dpsSummonAttacks);
        final name = detail.tokens[index].detail.name;
        await _tap(tester, _key('open-1'));
        await _tap(
          tester,
          _in(
            _key('summon-$index'),
            find.byWidgetPredicate(
              (widget) => widget is RdStepButton && widget.increase,
            ),
          ),
        );
        expect(
          _controller(tester).loadouts.single.summonCount(
                detail.tokens[index].id,
              ),
          2,
        );
        await _openTab(tester, 'results');
        final row = _row(1, dpsSummonLine + index);
        expect(_in(row, find.text('$name ×2')), findsOneWidget);
        expect(
          _in(row, find.textContaining('소환물의 평타만')),
          findsOneWidget,
        );
        final one = dpsSummonProfile(
          detail.tokens[index],
          DpsLoadout.full(detail, id: 1),
        )!
            .against(const DpsEnemy());
        // Without a skill to charge the average is the attack.
        expect(
          _in(row, find.text(formatDps(one.normalDps! * 2))),
          findsNWidgets(2),
        );
        expect(
          _in(row, find.text('${one.normalHitsToKill}타')),
          findsOneWidget,
        );
        // Its line goes to the chart, and a changed build keeps it.
        await _tap(tester, _key('line-1-${dpsSummonLine + index}'));
        await _openTab(tester, 'setup');
        await _tap(tester, _key('potential-1'));
        expect(
          _controller(tester).loadouts.single.lines,
          contains(dpsSummonLine + index),
        );
        // The medic herself is in the other mode.
        await _tap(tester, _key('mode-healing'));
        await _openTab(tester, 'results');
        expect(row, findsNothing);
      });

      testWidgets('a talent that is only half counted is named',
          (tester) async {
        await _pump(tester, size, userData: _saved([_dawnstreak]));
        await _openTab(tester, 'results');
        expect(_in(_row(1), find.text('일부만 반영')), findsOneWidget);
        expect(
          _in(
            _row(1),
            find.textContaining('(약점 대미지)', findRichText: true),
          ),
          findsOneWidget,
        );
        await _tap(tester, _in(_row(1), find.byIcon(Icons.expand_more)));
        expect(
          _in(
            _row(1),
            find.textContaining('형의통찰 · 공격력 +', findRichText: true),
          ),
          findsOneWidget,
        );
      });

      testWidgets('24 operators fit', (tester) async {
        final ids = [
          for (final id in dpsOperators.keys)
            if (id != _ansel) id,
        ];
        await _pump(
          tester,
          size,
          userData: _saved([...ids, ...ids].take(24).toList()),
        );
        expect(find.text('24/24'), findsOneWidget);
        expect(find.textContaining('24명까지'), findsOneWidget);
        expect(_controller(tester).freeSlots, 0);
        expect(
          await _controller(tester).addOperators([_kroos]),
          [(name: '크루스', reason: DpsRefusal.noRoom)],
        );
        expect(_controller(tester).loadouts, hasLength(24));
        await _openTab(tester, 'results');
        expect(_row(24), findsOneWidget);
        // The chart has a colour for eight.
        await _tap(tester, _key('line-24-0'));
        expect(find.textContaining('차트에는 8개까지'), findsOneWidget);
        await _openTab(tester, 'setup');
        await _tap(tester, _key('clear'));
        expect(_controller(tester).loadouts, hasLength(24));
        await _tap(tester, _key('clear'));
        expect(_controller(tester).loadouts, isEmpty);
      });
    });
  }

  group('an added operator', () {
    const owned = AccountOperator(
      operatorId: _exusiai,
      elite: 2,
      level: 60,
      potential: 3,
      skillLevels: [7, 7, 9],
    );
    const plan = UserPlanOperator(
      operatorId: _exusiai,
      current: UserPlanOperatorState(elite: 1, level: 1),
      target: UserPlanOperatorState(elite: 2, level: 40, skillLevels: [8]),
    );
    final profile = AccountProfile(
      region: 'kr',
      uid: '1',
      nickName: 'Doctor',
      level: 1,
      nickNumber: '1',
      syncedAt: DateTime.utc(2026),
      operators: const [owned],
    );

    testWidgets('starts as the account has it', (tester) async {
      await _pump(
        tester,
        _pc,
        userData: UserData(account: profile, operatorPlans: const [plan]),
        location: dpsOperatorPath(_exusiai),
      );
      final loadout = _controller(tester).loadouts.single;
      expect(loadout.level, 60);
      expect(loadout.potential, 4);
      // The other two are a tap away.
      await _tap(tester, _key('preset-plan'));
      expect(_controller(tester).loadouts.single.level, 40);
      await _tap(tester, _key('preset-full'));
      expect(_controller(tester).loadouts.single.level, 90);
      await _tap(tester, _key('preset-account'));
      expect(_controller(tester).loadouts.single.level, 60);
    });

    testWidgets('starts at the plan\'s target without an account',
        (tester) async {
      await _pump(
        tester,
        _pc,
        userData: const UserData(operatorPlans: [plan]),
        location: dpsOperatorPath(_exusiai),
      );
      expect(_controller(tester).loadouts.single.level, 40);
      expect(_key('preset-account'), findsNothing);
    });
  });

  group('the link of an operator', () {
    testWidgets('adds it with its settings open', (tester) async {
      await _pump(tester, _phone, location: dpsOperatorPath(_eyjafjalla));
      final loadout = _controller(tester).loadouts.single;
      expect(loadout.operatorId, _eyjafjalla);
      // Alone, it has a line for each skill.
      expect(loadout.lines, {0: 0, 1: 1});
      expect(_key('duplicate'), findsOneWidget);
    });

    testWidgets('does not add it twice', (tester) async {
      await _pump(
        tester,
        _phone,
        userData: _saved([_kroos, _exusiai]),
        location: dpsOperatorPath(_exusiai),
      );
      expect(_controller(tester).loadouts, hasLength(2));
      expect(_controller(tester).open, 2);
    });

    testWidgets('says when there is nothing to calculate', (tester) async {
      final ansel = dpsOperators[_ansel]!;
      final bare = OperatorDetail.fromJson(
        {...ansel.toJson(), 'stats': const <Object?>[]},
      );
      await _pump(
        tester,
        _phone,
        location: dpsOperatorPath(_ansel),
        operators: _Operators(details: [bare]),
      );
      expect(_controller(tester).loadouts, isEmpty);
      expect(find.textContaining('안셀: 피해를 주지도'), findsOneWidget);
    });

    testWidgets('of a healer in the list opens the healing mode',
        (tester) async {
      await _pump(
        tester,
        _phone,
        userData: _saved([_exusiai, _ansel]),
        location: dpsOperatorPath(_ansel),
      );
      expect(_controller(tester).loadouts, hasLength(2));
      expect(_controller(tester).open, 2);
      expect(_controller(tester).mode, DpsMode.healing);
    });

    testWidgets('of a healer opens the healing mode', (tester) async {
      await _pump(tester, _phone, location: dpsOperatorPath(_ansel));
      expect(_controller(tester).loadouts, hasLength(1));
      expect(_controller(tester).mode, DpsMode.healing);
      // It has no damage to draw.
      expect(_controller(tester).loadouts.single.lines, isEmpty);
    });

    testWidgets('says when the list is full', (tester) async {
      await _pump(
        tester,
        _phone,
        userData: _saved(List.filled(24, _exusiai)),
        location: dpsOperatorPath(_kroos),
      );
      expect(_controller(tester).loadouts, hasLength(24));
      expect(_controller(tester).open, isNull);
      expect(
        find.textContaining('크루스: 목록이 24명으로 가득 차').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('says when this server does not have it', (tester) async {
      await _pump(tester, _phone, location: dpsOperatorPath('char_999_none'));
      expect(_controller(tester).loadouts, isEmpty);
      expect(
        find.textContaining('char_999_none: 현재 서버의 데이터에 없는'),
        findsOneWidget,
      );
    });
  });

  group('an operator that cannot be read', () {
    testWidgets('can be read again from its card', (tester) async {
      final operators = _Operators()..broken = true;
      await _pump(
        tester,
        _phone,
        userData: _saved([_exusiai]),
        operators: operators,
      );
      expect(find.text('오퍼레이터 데이터를 읽지 못했습니다.'), findsOneWidget);
      expect(find.textContaining('데이터에 없는'), findsNothing);
      expect(_key('remove-1'), findsOneWidget);

      operators.broken = false;
      await _tap(tester, _key('retry-1'));
      expect(find.text('오퍼레이터 데이터를 읽지 못했습니다.'), findsNothing);
      expect(find.text('엑시아'), findsOneWidget);
      await _openTab(tester, 'results');
      expect(_row(1), findsOneWidget);
    });

    testWidgets('is not added by its link', (tester) async {
      await _pump(
        tester,
        _phone,
        operators: _Operators()..broken = true,
        location: dpsOperatorPath(_kroos),
      );
      expect(_controller(tester).loadouts, isEmpty);
      expect(find.textContaining('$_kroos: 데이터를 읽지 못해'), findsOneWidget);
    });

    testWidgets('is named after an addition from the list', (tester) async {
      final operators = _Operators(details: dpsOperators.values.toList());
      await _pump(tester, _phone, operators: operators);
      await _tap(tester, _key('add'));
      await tester.tap(
        find.byKey(const ValueKey('operator-picker-$_exusiai')),
      );
      await tester.pumpAndSettle();
      operators.broken = true;
      await tester.tap(find.byKey(const ValueKey('operator-picker-confirm')));
      await tester.pumpAndSettle();
      expect(find.textContaining('데이터를 읽지 못해'), findsOneWidget);
      expect(find.textContaining('공격으로 피해를'), findsNothing);
    });
  });

  group('the comparison', () {
    testWidgets('is saved a moment after a change', (tester) async {
      await _pump(tester, _pc);
      await _controller(tester).addOperators([_exusiai]);
      await _tap(tester, _key('enemy-def-up'));
      await tester.pump(const Duration(seconds: 1));
      final state = DpsPageState.fromJson(_repository.data.toolState['dps']);
      expect(state.enemy.defense, 50);
      expect(state.loadouts.single.operatorId, _exusiai);
    });

    testWidgets('is not sorted by hits to kill when it heals', (tester) async {
      await _pump(tester, _pc, userData: _saved([_nearl]));
      _controller(tester)
        ..sortBy(DpsMetric.normalKill)
        ..setMode(DpsMode.healing);
      expect(_controller(tester).sort, DpsMetric.average);
      _controller(tester)
        ..sortBy(DpsMetric.activation)
        ..setMode(DpsMode.damage);
      expect(_controller(tester).sort, DpsMetric.activation);
      await tester.pumpAndSettle();
    });

    testWidgets('keeps the mode and the allies', (tester) async {
      await _pump(tester, _phone);
      _controller(tester)
        ..setMode(DpsMode.healing)
        ..setAllies(4);
      await tester.pump(const Duration(seconds: 2));
      final saved = DpsPageState.fromJson(
        _repository.data.toolState['dps'],
      );
      expect(saved.mode, DpsMode.healing);
      expect(saved.allies, 4);
    });

    testWidgets('is saved when the page is left at once', (tester) async {
      await _pump(tester, _pc);
      await tester.tap(_key('enemy-def-up'));
      await tester.pump();
      toolRouter(tester).go('/tools');
      await pumpToolFrames(tester);
      final state = DpsPageState.fromJson(_repository.data.toolState['dps']);
      expect(state.enemy.defense, 50);
    });

    testWidgets('keeps a change that a sync overtakes', (tester) async {
      await _pump(tester, _pc);
      await tester.tap(_key('enemy-def-up'));
      _container(tester).read(dataRevisionProvider.notifier).state++;
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      final state = DpsPageState.fromJson(_repository.data.toolState['dps']);
      expect(state.enemy.defense, 50);
      expect(_controller(tester).enemy.defense, 50);
    });

    testWidgets('is read again after a user data import', (tester) async {
      await _pump(tester, _pc, userData: _saved([_kroos]));
      _repository.data = _saved([_exusiai, _chen]);
      _container(tester).read(userDataRevisionProvider.notifier).state++;
      await tester.pumpAndSettle();
      expect(
        [
          for (final loadout in _controller(tester).loadouts)
            loadout.operatorId,
        ],
        [_exusiai, _chen],
      );
    });

    testWidgets('keeps an operator this server does not have', (tester) async {
      final json = _saved([_kroos]).toolState['dps']!;
      (json['loadouts']! as List).add({'op': 'char_999_none', 'elite': 2});
      await _pump(tester, _pc, userData: UserData(toolState: {'dps': json}));
      expect(find.textContaining('데이터에 없는'), findsOneWidget);
      expect(_row(1), findsOneWidget);
      await _tap(tester, _key('remove-2'));
      expect(_controller(tester).loadouts, hasLength(1));
    });
  });
}
