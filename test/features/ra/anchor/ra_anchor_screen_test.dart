import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/operators/operator_detail_widgets.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_paths.dart';
import 'package:arknight_nexus/features/ra/anchor/ra_anchor_screen.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/ra_anchor_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';
import '../../../support/text_fit.dart';
import '../../../support/tool_test_support.dart';
import 'ra_anchor_test_support.dart';

/// The parts of the tabs, and whether KR shows Chinese texts there.
const _sections = {
  RaAnchorTab.recipes: {
    'processing': false,
    'blueprints': false,
    'cooking': true,
  },
  RaAnchorTab.buildings: {'base': false, 'field': false, 'levels': true},
  RaAnchorTab.shops: {'field': false, 'base': false, 'sell': false},
  RaAnchorTab.animals: {'wild': false, 'base': false},
  RaAnchorTab.stages: {'stages': true, 'rules': true},
  RaAnchorTab.plans: {'tree': true, 'merits': true},
  RaAnchorTab.events: {'tasks': true, 'scenes': true, 'story': true},
};

final _notice = byKey('ra-anchor-source');

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.pumpAndSettle();
}

/// Brings a tab to the middle of its strip, clear of the strip's arrows.
Future<void> _showTab(WidgetTester tester, Finder chip) async {
  await Scrollable.ensureVisible(tester.element(chip), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  for (final (label, size) in raAnchorSizes) {
    testWidgets('$label opens every part of every tab', (tester) async {
      await pumpAnchor(tester, raAnchorPath, size: size);
      expect(find.text('목재'), findsOneWidget);
      expect(_notice, findsNothing);

      for (final MapEntry(key: tab, value: sections) in _sections.entries) {
        final chip = byKey('ra-anchor-tab-${tab.name}');
        await _showTab(tester, chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(toolLocation(tester), raAnchorTabPath(tab));

        for (final MapEntry(key: id, value: chinese) in sections.entries) {
          await tester.tap(byKey('ra-anchor-section-$id'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: id);
          expect(
            _notice,
            chinese ? findsOneWidget : findsNothing,
            reason: id,
          );
          // Every key of the interface has its string.
          expect(find.textContaining('ra_anchor.'), findsNothing, reason: id);
        }
      }
    });

    testWidgets('$label scrolls every list to its end', (tester) async {
      for (final MapEntry(key: tab, value: sections) in _sections.entries) {
        await pumpAnchor(tester, raAnchorTabPath(tab), size: size);
        for (final id in sections.keys) {
          await tester.tap(byKey('ra-anchor-section-$id'));
          await tester.pumpAndSettle();
          final list = find.descendant(
            of: find.byType(RaAnchorScreen),
            matching: find.byType(ListView),
          );
          await tester.fling(list, const Offset(0, -9000), 9000);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: id);
        }
      }
    });

    testWidgets('$label searches every tab with the one box', (tester) async {
      await pumpAnchor(tester, raAnchorPath, size: size);
      await _search(tester, 'RA-5');
      expect(find.text(t('ra.empty')), findsOneWidget);
      expect(
        find.text('${t('ra_anchor.tab.stages')} 1'),
        findsNWidgets(2),
      );

      // The empty tab leads to where there is something.
      expect(find.text(t('ra.elsewhere')), findsOneWidget);
      await tester.tap(byKey('ra-anchor-elsewhere-stages'));
      await tester.pumpAndSettle();
      expect(byKey('ra-anchor-stage-sandbox_2_05'), findsOneWidget);
      expect(byKey('ra-anchor-stage-sandbox_2_01'), findsNothing);
      expect(find.text('RA-5'), findsWidgets);

      await tester.tap(byKey('ra-anchor-stage-sandbox_2_05'));
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raAnchorStagePath('sandbox_2_05'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(byKey('ra-anchor-stage-sandbox_2_01'), findsNothing);

      await _search(tester, '');
      expect(byKey('ra-anchor-stage-sandbox_2_01'), findsOneWidget);
      expect(find.text(t('ra_anchor.tab.stages')), findsWidgets);
    });

    testWidgets('$label keeps a filter while another tab is open', (
      tester,
    ) async {
      await pumpAnchor(tester, raAnchorPath, size: size);
      final chip = byKey('ra-anchor-type-food');
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(byKey('ra-anchor-item-sandbox_2_wood'), findsNothing);
      expect(byKey('ra-anchor-item-sandbox_2_wheat'), findsOneWidget);

      await tester.tap(byKey('ra-anchor-tab-recipes'));
      await tester.pumpAndSettle();
      await _showTab(tester, byKey('ra-anchor-tab-items'));
      await tester.tap(byKey('ra-anchor-tab-items'));
      await tester.pumpAndSettle();
      expect(byKey('ra-anchor-item-sandbox_2_wood'), findsNothing);
      expect(byKey('ra-anchor-item-sandbox_2_wheat'), findsOneWidget);
    });

    testWidgets('$label narrows the tasks by kind and difficulty', (
      tester,
    ) async {
      await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.events), size: size);
      expect(find.text('交付5份木材'), findsOneWidget);
      await tester.ensureVisible(byKey('ra-anchor-task-kind-explore'));
      await tester.pumpAndSettle();
      await tester.tap(byKey('ra-anchor-task-kind-explore'));
      await tester.tap(byKey('ra-anchor-task-difficulty-HARD'));
      await tester.pumpAndSettle();
      expect(find.text('交付5份木材'), findsNothing);
      expect(find.text('累计击败1个领袖敌人'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label shows a node of the plans in a sheet', (tester) async {
      await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.plans), size: size);
      await tester.tap(byKey('ra-anchor-plan-sandbox_2_tech_explore_1'));
      await tester.pumpAndSettle();
      final sheet = find.byType(RdSheetFrame);
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text(t('ra_anchor.plans.cost')),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip(t('kit.viewer.close')));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
    });
  }

  for (final (label, size) in raAnchorSizes) {
    testWidgets('$label shows the production line and leads to a building', (
      tester,
    ) async {
      await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.energy), size: size);
      expect(_notice, findsNothing);
      expect(find.text('Lv.1  건설 부품 ×0.1'), findsOneWidget);
      await scrollTo(tester, find.text('Lv.1  ×1.2'));
      expect(find.byType(RangeGrid), findsWidgets);
      expect(tester.takeException(), isNull);
      await scrollAndTap(
        tester,
        byKey('ra-anchor-energy-sandbox_2_building_base_pdline_39'),
      );
      expect(
        toolTopLocation(tester),
        raAnchorItemPath('sandbox_2_building_base_pdline_39'),
      );
    });
  }

  testWidgets('the shop of the base says price, stock and what opens a good', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.shops));
    await tester.tap(byKey('ra-anchor-section-base'));
    await tester.pumpAndSettle();
    await _search(tester, 'RA-EX-3');
    expect(find.text('RA-EX-3 클리어'), findsOneWidget);
    expect(find.text(t('ra_anchor.shops.stock', {'count': 1})), findsOneWidget);
    await _search(tester, '基地等级5');
    expect(find.text('신기지 레벨 5'), findsOneWidget);
    expect(find.text(t('ra_anchor.shops.unlimited')), findsOneWidget);
  });

  testWidgets('a wild animal says how likely a shiny one is', (tester) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.animals));
    expect(find.text('10%'), findsNWidgets(3));
    expect(byKey('ra-anchor-enemy-enemy_7004_xbdeer'), findsOneWidget);
  });

  testWidgets('a task tells certain rewards from drawn ones', (tester) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.events));
    final certain = find.text(t('ra_anchor.rewards'));
    final one = find.text(t('ra_anchor.task.oneOf'));
    final three = find.text(t('ra_anchor.task.draws', {'count': 3}));

    // Three pools with one row each.
    await _search(tester, '制作至少4个支援轰隆隆');
    expect(certain, findsOneWidget);
    expect(one, findsNothing);
    expect(find.text('×40'), findsOneWidget);
    expect(find.text('×30'), findsOneWidget);
    expect(find.text('×20'), findsOneWidget);

    // One pool three times.
    await _search(tester, '捕捉至少10只任意野生动物');
    expect(certain, findsNothing);
    expect(one, findsNothing);
    expect(three, findsOneWidget);
  });

  testWidgets('a base level says what it opens', (tester) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.buildings));
    await tester.tap(byKey('ra-anchor-section-levels'));
    await tester.pumpAndSettle();
    await _search(tester, '核心能源基站等级上限提升');
    expect(find.text(t('ra_anchor.unlocks')), findsOneWidget);
    expect(find.text('核心能源基站等级上限提升 · Lv.2'), findsOneWidget);
  });

  testWidgets('a search lists the plans it finds and drops the tree', (
    tester,
  ) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.plans));
    await _search(tester, '阳光聚能');
    expect(byKey('ra-anchor-plan-sandbox_2_tech_explore_4'), findsOneWidget);
    expect(byKey('ra-anchor-plan-sandbox_2_tech_explore_1'), findsNothing);
    expect(
      find.text('${t('ra_anchor.plans.tree')} 1'),
      findsOneWidget,
    );
  });

  testWidgets('the numbers of a processing line are whole on a phone', (
    tester,
  ) async {
    await pumpAnchor(
      tester,
      raAnchorTabPath(RaAnchorTab.recipes),
      size: const Size(390, 844),
    );
    expectTextsWhole(tester, byKey('ra-anchor-process-sandbox_2_p_plank_wood'));
  });

  for (final region in [RegionCode.cn, RegionCode.tw]) {
    testWidgets('${region.value} has its own texts and no notice', (
      tester,
    ) async {
      await pumpAnchor(
        tester,
        raAnchorTabPath(RaAnchorTab.stages),
        region: region,
      );
      expect(byKey('ra-anchor-stage-sandbox_2_01'), findsOneWidget);
      expect(_notice, findsNothing);
    });
  }

  testWidgets('en names the areas in English', (tester) async {
    await pumpAnchor(
      tester,
      raAnchorTabPath(RaAnchorTab.stages),
      region: RegionCode.en,
    );
    expect(find.text('Green Valley'), findsOneWidget);
    expect(_notice, findsOneWidget);
  });

  testWidgets('a guide that does not load says so and loads on a retry', (
    tester,
  ) async {
    final packs = FakePackService()
      ..fail(
        RegionCode.kr,
        raAnchorPack.id,
        PackUnavailableReason.network,
      );
    await pumpAnchor(tester, raAnchorPath, packs: packs);
    expect(find.text('목재'), findsNothing);
    final loads = packs.loads.length;

    await tester.tap(find.byType(RdButton).first);
    await tester.pumpAndSettle();
    expect(packs.loads.length, greaterThan(loads));
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unpublished guide is not an error', (tester) async {
    await pumpAnchor(tester, raAnchorPath, packs: FakePackService());
    expect(find.byType(RdStatePanel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back leads to the tool', (tester) async {
    await pumpAnchor(tester, raAnchorTabPath(RaAnchorTab.stages));
    await tester.tap(find.byTooltip(t('kit.back')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), raTool.path);
  });

  test('the fixture is what the tests above count on', () {
    expect(raAnchorFixtureGuide(RegionCode.kr).textRegion, 'cn');
    expect(raAnchorFixtureGuide(RegionCode.tw).textRegion, 'tw');
  });
}
