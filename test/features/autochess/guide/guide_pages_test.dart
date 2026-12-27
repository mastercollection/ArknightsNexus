import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_providers.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/i18n/extra/autochess.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/autochess_sample.dart';
import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/autochess/autochess_fixture.dart';
import '../../../support/tool_test_support.dart';
import '../../search/search_test_support.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);

String _t(String key, [Map<String, Object?> params = const {}]) =>
    const NexusI18n(RegionCode.kr).t(key, params);

Finder _key(String key) => find.byKey(ValueKey(key));

/// A rich text that has [text] in it.
Finder _rich(String text) => find.textContaining(text, findRichText: true);

void main() {
  late FakePackService packs;
  setUp(() {
    packs = FakePackService();
    putAutochessSample(packs);
  });

  /// The trimmed real tables of [region] instead of the sample.
  void useFixture([RegionCode region = RegionCode.kr]) =>
      autochessFixtureShards(region).forEach(
        (shard, data) => packs.put(region, autochessPack, data, shard: shard),
      );

  Future<void> open(
    WidgetTester tester,
    String page, {
    String seasonId = act2,
    Size size = _pc,
    RegionCode region = RegionCode.kr,
    bool settle = true,
    List<Override> overrides = const [],
  }) =>
      pumpTool(
        tester,
        tool: autochessTool,
        otherTools: const [enemiesTool],
        location: '/tools/autochess/$seasonId/$page',
        size: size,
        settle: settle,
        overrides: [
          packServiceProvider.overrideWithValue(packs),
          regionProvider.overrideWith((ref) => region),
          eventsClockProvider.overrideWithValue(() => DateTime.utc(2026, 9)),
          includeUnreleasedProvider.overrideWithValue(true),
          ...overrides,
        ],
      );

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final size in const [_phone, _pc]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('the season has its dates, rules, modes and rewards',
          (tester) async {
        await open(tester, 'info', size: size);
        expect(find.text(_t('autochess.status.running')), findsOneWidget);
        expect(find.text(_t('autochess.rule.board')), findsOneWidget);
        expect(find.text('작전을 빨리 완수 가능', findRichText: true), findsOneWidget);

        await tap(tester, _key('autochess-mode-$sampleShortMode'));
        // The sample's mode lacks one bond and one kind of enemy.
        expect(
          find.text(_t('autochess.mode.bondsMissing')),
          findsOneWidget,
        );
        expect(find.byType(RdSheetFrame), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a bond shows its numbers at the chosen stacks',
          (tester) async {
        await open(tester, 'bonds?bond=$sampleCoreBond', size: size);
        final sheet = find.byType(RdSheetFrame);
        expect(sheet, findsOneWidget);
        Finder inSheet(String text) =>
            find.descendant(of: sheet, matching: _rich(text));
        expect(inSheet('+23%'), findsOneWidget);
        expect(inSheet('단계: 3명 → 6명'), findsOneWidget);
        await tap(tester, _key('autochess-stacks-100'));
        // 23% + 100 x 0.9%, and the second one is at its maximum of 50%.
        expect(inSheet('+113%'), findsOneWidget);
        expect(inSheet('+50.0%'), findsOneWidget);
        expect(inSheet('+0.9%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an operator has both forms and links on', (tester) async {
        await open(tester, 'operators', size: size);
        expect(find.text('쿠오라'), findsOneWidget);
        await tap(tester, _key('autochess-piece-sample_yan_1_a'));
        final sheet = find.byType(RdSheetFrame);
        expect(
          find.descendant(
            of: sheet,
            matching: find.text(_t('autochess.form.golden')),
          ),
          findsNWidgets(2),
          reason: 'over the numbers and over the abilities',
        );
        expect(_rich('자금 2 획득'), findsOneWidget);
        await tap(tester, _key('autochess-piece-bond-$sampleCoreBond'));
        expect(toolTopLocation(tester), '/tools/autochess/$act2/bonds');
        expect(find.byType(RdSheetFrame), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an item says what its bond takes', (tester) async {
        await open(tester, 'items?item=$sampleHammer', size: size);
        expect(_rich('+25%'), findsOneWidget);
        expect(
          find.text(_t('autochess.item.damazti', {'item': '변형 구조체'})),
          findsOneWidget,
        );
        expect(
          find.text(_t('autochess.item.damaztiNote', {'item': '변형 구조체'})),
          findsOneWidget,
        );
        expect(
          _key('autochess-item-link-$samplePlainItem'),
          findsOneWidget,
          reason: 'the other half of the fusion',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('only an equipment that can be upgraded has two forms',
          (tester) async {
        useFixture();
        for (final (id, matcher) in [
          ('chess_item_3_04_e_a', findsOneWidget),
          ('chess_item_6_09_e_a', findsNothing),
        ]) {
          await open(tester, 'items?item=$id', size: size);
          expect(find.byType(RdSheetFrame), findsOneWidget, reason: id);
          for (final key in ['item.golden', 'item.goldenNote']) {
            expect(find.text(_t('autochess.$key')), matcher, reason: id);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        }
      });

      testWidgets('a strategy has its skill with cost and uses',
          (tester) async {
        await open(
          tester,
          'strategies?strategy=sample_band_yan',
          size: size,
        );
        expect(find.text('직접 사용 · 자금 2 소모 · 라운드당 3회'), findsOneWidget);
        expect(
          _key('autochess-strategy-bond-$sampleCoreBond'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('every page of the real seasons fits', (tester) async {
        useFixture();
        for (final seasonId in [act1, act2, act3]) {
          for (final page in const [
            'info',
            'bonds',
            'operators',
            'items',
            'strategies',
          ]) {
            await open(tester, page, seasonId: seasonId, size: size);
            expect(
              tester.takeException(),
              isNull,
              reason: '$seasonId $page',
            );
            // A new route each time, not the old one with new data.
            await tester.pumpWidget(const SizedBox.shrink());
          }
        }
      });
    });
  }

  testWidgets('the filters narrow the operators', (tester) async {
    await open(tester, 'operators');
    final all = autochessSampleSeason.pieces.length - 1;
    expect(
      find.text(_t('autochess.list.count', {'shown': all, 'total': all})),
      findsOneWidget,
    );
    await tap(
      tester,
      find.descendant(
        of: find.byType(RdFilterPanel),
        matching: find.text('빅토리아'),
      ),
    );
    expect(
      find.text(_t('autochess.list.count', {'shown': 2, 'total': all})),
      findsOneWidget,
    );
    expect(find.text('멜란사'), findsOneWidget);
    expect(find.text('쿠오라'), findsNothing);
    await tester.enterText(find.byType(EditableText), '없는 이름');
    await tester.pumpAndSettle();
    expect(find.text(_t('autochess.list.empty')), findsOneWidget);
  });

  testWidgets('an operator the region has gives its skill name and its page',
      (tester) async {
    final detail = searchFixture().operators.firstWhere(
          (operator) => operator.skills.isNotEmpty,
        );
    await open(
      tester,
      'operators?piece=sample_yan_1_a',
      overrides: [
        operatorLookupOfProvider
            .overrideWith((ref, key) async => OperatorLookup(detail: detail)),
      ],
    );
    expect(_rich(detail.skills.first.name), findsOneWidget);
    await tester.ensureVisible(_key('autochess-operator-page'));
    await tester.pumpAndSettle();
    await tester.tap(_key('autochess-operator-page'));
    await pumpToolFrames(tester);
    expect(toolTopLocation(tester), '/operators/${detail.id}');
  });

  testWidgets('an operator no data has gets no link', (tester) async {
    await open(tester, 'operators?piece=sample_yan_1_a');
    expect(find.byType(RdSheetFrame), findsOneWidget);
    expect(_key('autochess-operator-page'), findsNothing);
  });

  testWidgets('the tiles grow with the text size of the user', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final page in const ['bonds', 'operators', 'items', 'strategies']) {
      await open(tester, page, size: _phone);
      expect(tester.takeException(), isNull, reason: page);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('slots for an own operator stand apart', (tester) async {
    await open(tester, 'operators');
    expect(_key('autochess-piece-sample_diy_a'), findsNothing);
    await tap(tester, _key('autochess-own-choice'));
    expect(find.text(_t('autochess.diy.note')), findsOneWidget);
    expect(
      find.text(_t('autochess.diy.limit', {'tier': 5, 'count': 1})),
      findsWidgets,
    );
  });

  testWidgets('a link to a slot opens the slots', (tester) async {
    await open(tester, 'operators?piece=sample_diy_a');
    expect(find.text(_t('autochess.diy.note')), findsOneWidget);
  });

  testWidgets('a link opens once, and an unknown one says so', (tester) async {
    await open(tester, 'items?item=$sampleHammer');
    await tester.tap(find.byTooltip(_t('kit.viewer.close')));
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsNothing);
    expect(find.text(_t('autochess.list.unknownLink')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await open(tester, 'items?item=gone');
    expect(find.byType(RdSheetFrame), findsNothing);
    expect(find.text(_t('autochess.list.unknownLink')), findsOneWidget);
    expect(find.text('빅토리아 해머'), findsOneWidget);
  });

  testWidgets('a bond the game leaves to the text claims no single step',
      (tester) async {
    await open(tester, 'bonds?bond=$sampleTextStepsBond');
    expect(find.text(_t('autochess.bond.stepsInText')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(RdSheetFrame),
        matching: _rich('단계: '),
      ),
      findsNothing,
    );
  });

  testWidgets('what the app concludes is marked as its reading',
      (tester) async {
    await open(tester, 'bonds?bond=$sampleHarmonyBond');
    expect(_rich(_t('autochess.bond.harmony')), findsOneWidget);
    expect(find.text(_t('autochess.reading')), findsOneWidget);
  });

  testWidgets('a mode names the enemies it leaves out and links them',
      (tester) async {
    final snapshot = searchFixture();
    final known = snapshot.enemies.firstWhere((enemy) => enemy.sortId > 0);
    EnemyCodex codexOf(String enemyId) => EnemyCodex.build(
          [
            EnemyEntry.fromJson({...known.toJson(), 'enemyId': enemyId}),
          ],
          snapshot.reference,
        );
    const missing = 'enemy_1024_mortar';
    for (final (id, isKnown) in const [(missing, true), ('other', false)]) {
      await open(
        tester,
        'info',
        overrides: [
          enemyCodexOfProvider.overrideWith((ref, _) async => codexOf(id)),
        ],
      );
      await tap(tester, _key('autochess-mode-$sampleShortMode'));
      expect(
        find.text(_t('autochess.mode.enemiesUnknown', {'count': 1})),
        isKnown ? findsNothing : findsOneWidget,
      );
      expect(
        _key('autochess-enemy-$missing'),
        isKnown ? findsOneWidget : findsNothing,
      );
      if (isKnown) {
        await tester.ensureVisible(_key('autochess-enemy-$missing'));
        await tester.pumpAndSettle();
        await tester.tap(_key('autochess-enemy-$missing'));
        await pumpToolFrames(tester);
        expect(toolTopLocation(tester), '/tools/enemies/$missing');
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a season of CN has the badge, its levels and its shop',
      (tester) async {
    useFixture();
    await open(tester, 'info', seasonId: act3);
    final season = autochessFixtureShards(RegionCode.kr)[act3]!.season!;
    expect(
      find.text(_t('autochess.info.ahead', {'region': 'CN'})),
      findsOneWidget,
    );
    final level = season.modes.firstWhere((mode) => (mode.factor ?? 0) > 1);
    expect(find.text(level.difficultyText), findsOneWidget);
    expect(find.text(_t('autochess.info.shop')), findsOneWidget);
    expect(find.text(_t('autochess.shop.prizes')), findsOneWidget);
    expect(_rich(_t('autochess.reward.renews')), findsOneWidget);

    await tap(tester, _key('autochess-mode-${level.id}'));
    expect(find.text(_t('autochess.reading')), findsOneWidget);
  });

  testWidgets('the season is CN\'s own in CN', (tester) async {
    useFixture(RegionCode.cn);
    await open(tester, 'info', seasonId: act3, region: RegionCode.cn);
    expect(
      find.text(const NexusI18n(RegionCode.cn).t('autochess.info.shop')),
      findsOneWidget,
    );
    expect(find.textContaining('CN'), findsNothing);
  });

  testWidgets('every step of the rewards is behind a tap', (tester) async {
    await open(tester, 'info');
    final caption = '${_t('autochess.reward.points')} 100';
    expect(find.text(caption), findsNothing);
    await tap(tester, _key('autochess-rewards-toggle'));
    expect(find.text(caption), findsOneWidget);
  });

  testWidgets('a season without data says so', (tester) async {
    await open(tester, 'bonds', seasonId: act1);
    expect(find.text(_t('kit.pack.notPublished')), findsOneWidget);
  });

  testWidgets('a season that fails can be tried again', (tester) async {
    final broken = _SeasonFails();
    putAutochessSample(broken);
    packs = broken;
    await open(tester, 'bonds');
    expect(find.byType(ToolFailureView), findsOneWidget);
    broken.isBroken = false;
    await tester.tap(
      find.descendant(
        of: find.byType(ToolFailureView),
        matching: find.byType(RdButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('염국'), findsWidgets);
  });

  test('the abilities of the real seasons have words for their moment', () {
    final keys = autochessExtraMessages['kr']!.keys.toSet();
    for (final region in [RegionCode.kr, RegionCode.cn]) {
      for (final data in autochessFixtureShards(region).values) {
        for (final piece in data.season?.pieces ?? const <AutochessPiece>[]) {
          for (final trait in [
            ...piece.normal.traits,
            ...piece.golden.traits,
          ]) {
            // A price has no moment.
            if (trait.triggerKind != 'SERVER_PRICE') {
              expect(keys, contains('autochess.trigger.${trait.triggerKind}'));
            }
          }
        }
      }
    }
  });
}

/// The index loads, the seasons do not until [isBroken] is off.
class _SeasonFails extends FakePackService {
  bool isBroken = true;

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    if (isBroken && shard != AutochessData.indexShard) {
      throw const NetworkFailure('offline');
    }
    return super.load(region, spec, shard: shard);
  }
}
