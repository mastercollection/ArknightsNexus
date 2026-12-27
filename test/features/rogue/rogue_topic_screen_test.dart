import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/rogue/rogue_topic_screen.dart';
import 'package:arknight_nexus/features/rogue/rogue_widgets.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    rogueTestI18n.t(key, params);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The vertical scroll view of the page or tab.
Finder get _list => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .last;

Future<void> _show(WidgetTester tester, Finder target) =>
    tester.scrollUntilVisible(target, 200, scrollable: _list);

void main() {
  for (final (label, size) in rogueSizes) {
    group('On $label', () {
      testWidgets('the list shows the themes, the newest first',
          (tester) async {
        await pumpRogue(tester, size: size);

        final topics = rogueFixtureIndex.topics;
        expect(topics.first.id, 'rogue_6');
        final first = tester.getTopLeft(_key('rogue-topic-${topics[0].id}'));
        final second = tester.getTopLeft(_key('rogue-topic-${topics[1].id}'));
        expect(first.dy < second.dy || first.dx < second.dx, isTrue);
        expect(find.text(topics.first.name), findsOneWidget);
        expect(
          find.text('${_t('rogue.tab.relics')} ${topics.first.counts.relics}'),
          findsWidgets,
        );

        await tester.tap(_key('rogue-topic-rogue_6'));
        await tester.pumpAndSettle();
        expect(toolTopLocation(tester), roguePath('rogue_6'));
        expect(tester.takeException(), isNull);
      });

      for (final tab in RogueTab.values) {
        testWidgets('every theme lays out its ${tab.name}', (tester) async {
          for (final topic in rogueFixtureIndex.topics) {
            await pumpRogue(
              tester,
              location: roguePath(topic.id, tab: tab),
              size: size,
            );
            expect(tester.takeException(), isNull, reason: topic.id);
            expect(find.text(topic.name), findsWidgets);
            // To the end of the tab, so that every entry was built.
            await tester.fling(_list, const Offset(0, -3000), 6000);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: topic.id);
            await tester.pumpWidget(const SizedBox());
          }
        });
      }

      testWidgets('a tab changes the address, not the page below',
          (tester) async {
        await pumpRogue(tester, size: size);
        await tester.tap(_key('rogue-topic-rogue_6'));
        await tester.pumpAndSettle();

        await tester.tap(_key('rogue-tab-relics'));
        await tester.pumpAndSettle();
        expect(find.byType(RdSearchField), findsOneWidget);

        // One step back is the list, whatever tabs were open.
        await tester.tap(find.byTooltip(_t('kit.back')));
        await tester.pumpAndSettle();
        expect(_key('rogue-topic-rogue_6'), findsOneWidget);
      });

      testWidgets('a collectible opens with its versions per grade',
          (tester) async {
        final relic = rogueFixtureGuides['rogue_3']!
            .relics
            .firstWhere((relic) => relic.id == 'rogue_3_relic_legacy_16');
        await pumpRogue(
          tester,
          location: roguePath('rogue_3', tab: RogueTab.relics),
          size: size,
        );
        await _show(tester, _key('rogue-relic-${relic.id}'));
        await tester.tap(_key('rogue-relic-${relic.id}'));
        await tester.pumpAndSettle();

        for (final grade in [0, 3, 6, 9]) {
          expect(
            find.text(_t('rogue.relic.fromGrade', {'grade': grade})),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a collectible leads to the boss operation it changes',
      (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_1', tab: RogueTab.relics),
    );
    await tester.enterText(find.byType(EditableText), '망가진 인형');
    await tester.pumpAndSettle();
    await tester.tap(_key('rogue-relic-rogue_1_relic_m16'));
    await tester.pumpAndSettle();

    expect(find.text('마지막 소원'), findsOneWidget);
    expect(find.text(_t('rogue.swap.from', {'name': '엎지른 물'})), findsOne);
    await tester.tap(_key('rogue-relic-op-ro1_b_7'));
    await pumpToolFrames(tester);
    expect(
      toolTopLocation(tester),
      rogueOperationPath('rogue_1', 'ro1_b_7'),
    );
  });

  testWidgets('a collectible leads to the event that names it', (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_1', tab: RogueTab.relics),
    );
    final relic = rogueFixtureGuides['rogue_1']!
        .relics
        .firstWhere((relic) => relic.events.contains('3'));
    await tester.enterText(find.byType(EditableText), relic.name);
    await tester.pumpAndSettle();
    await tester.tap(_key('rogue-relic-${relic.id}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('음악 도전'));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), rogueEventPath('rogue_1', '3'));
  });

  testWidgets('events of one title are told apart by their version',
      (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_4', tab: RogueTab.relics),
    );
    await tester.enterText(find.byType(EditableText), '영겁의 열쇠');
    await tester.pumpAndSettle();
    await tester.tap(_key('rogue-relic-rogue_4_relic_final_11'));
    await tester.pumpAndSettle();
    expect(find.text('건곤일척'), findsNWidgets(2));
    expect(find.text(_t('rogue.event.version', {'number': 1})), findsOneWidget);
    await tester.tap(find.text(_t('rogue.event.version', {'number': 2})));
    await tester.pumpAndSettle();
    expect(
      toolTopLocation(tester),
      rogueEventPath('rogue_4', 'ro4_fin5'),
    );
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('cards have room for all their lines at $scale x text',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final tab in [
        RogueTab.operations,
        RogueTab.relics,
        RogueTab.events,
      ]) {
        await pumpRogue(
          tester,
          location: roguePath('rogue_5', tab: tab),
          size: rogueSizes.first.$2,
        );
        final texts = find.byType(RogueCardText);
        expect(texts, findsWidgets);
        for (final element in texts.evaluate()) {
          final text = find.byElementPredicate((e) => e == element);
          final card = find.ancestor(
            of: text,
            matching: find.byType(RogueTapCard),
          );
          expect(
            tester.getRect(text).bottom,
            lessThanOrEqualTo(
              tester.getRect(card).bottom -
                  RogueTapCard.defaultPadding.bottom +
                  0.01,
            ),
            reason: tab.name,
          );
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('the filters last while other tabs are open', (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_1', tab: RogueTab.relics),
    );
    final relics = rogueFixtureGuides['rogue_1']!.relics;
    final rare =
        relics.where((relic) => relic.rarity == RogueRarity.superRare).length;
    await tester.tap(find.text(_t('rogue.rarity.superRare')));
    await tester.pumpAndSettle();
    final count = _t('rogue.count', {'shown': rare, 'total': relics.length});
    expect(rare, lessThan(relics.length));
    expect(find.text(count), findsOneWidget);

    await tester.tap(_key('rogue-tab-squads'));
    await tester.pumpAndSettle();
    expect(find.text(count), findsNothing);
    await tester.tap(_key('rogue-tab-relics'));
    await tester.pumpAndSettle();
    expect(find.text(count), findsOneWidget);
  });

  testWidgets('a phone has the collectible filters in a sheet', (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_1', tab: RogueTab.relics),
      size: rogueSizes.first.$2,
    );
    expect(find.text(_t('rogue.relic.rarity')), findsNothing);
    await tester.tap(find.byTooltip(_t('kit.filter.title')));
    await tester.pumpAndSettle();
    expect(find.text(_t('rogue.relic.rarity')), findsOneWidget);
  });

  testWidgets('operations narrow to a floor and show their badges',
      (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_1', tab: RogueTab.operations),
    );
    expect(find.text(_t('rogue.floor.number', {'number': 1})), findsOneWidget);
    expect(find.text('순찰대'), findsOneWidget);

    await tester.tap(find.text(_t('rogue.floor.number', {'number': 1})));
    await tester.pumpAndSettle();
    expect(find.text('순찰대'), findsNothing);
    expect(_key('rogue-op-ro1_n_1_1'), findsOneWidget);
    expect(find.text('긴급 작전'), findsOneWidget);
  });

  testWidgets('floors after the fifth carry no number', (tester) async {
    await pumpRogue(tester, location: roguePath('rogue_1'));
    final floors = rogueFixtureGuides['rogue_1']!.floors;
    expect(floors.map((floor) => floor.number), contains(6));
    expect(find.text(_t('rogue.floor.number', {'number': 5})), findsOneWidget);
    expect(find.text(_t('rogue.floor.number', {'number': 6})), findsNothing);
    expect(find.text(_t('rogue.floor.hidden')), findsWidgets);
  });

  testWidgets('a squad shows its upgrades and, on a tap, its outcomes',
      (tester) async {
    await pumpRogue(
      tester,
      location: roguePath('rogue_4', tab: RogueTab.squads),
    );
    final squad = rogueFixtureGuides['rogue_4']!
        .squads
        .firstWhere((squad) => squad.outcomes.isNotEmpty);
    final toggle = find.text(
      _t('rogue.squad.outcomes', {'count': squad.outcomes.length}),
    );
    await _show(tester, toggle);
    final before = find.byType(RdInset).evaluate().length;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      find.byType(RdInset).evaluate().length,
      before + squad.outcomes.length,
    );
  });

  testWidgets('a missing pack says so and can be tried again', (tester) async {
    final packs = rogueFixturePacks()
      ..fail(
        RegionCode.kr,
        rogueGuidePack.id,
        PackUnavailableReason.notPublished,
      );
    await pumpRogue(tester, location: roguePath('rogue_1'), packs: packs);
    expect(find.byType(ToolFailureView), findsOneWidget);

    // The list does not need the guide.
    await tester.tap(find.byTooltip(_t('kit.back')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/tools/rogue');
    expect(_key('rogue-topic-rogue_1'), findsOneWidget);
  });

  group('a linked collectible', () {
    final packs = withRogueLevels(rogueFixturePacks());
    for (final MapEntry(:key, :value) in rogueFixtureGuides.entries) {
      packs.put(RegionCode.cn, rogueGuidePack, value, shard: key);
    }
    packs.put(RegionCode.cn, roguePack, rogueFixtureIndex);
    final relic = rogueFixtureGuides['rogue_1']!.relics.first;
    final sheet = find.byWidgetPredicate(
      (widget) => '${widget.runtimeType}' == '_RelicSheet',
    );

    Future<void> select(WidgetTester tester, RegionCode region) async {
      ProviderScope.containerOf(
        tester.element(find.byType(RogueTopicScreen)),
        listen: false,
      ).read(regionProvider.notifier).state = region;
      await tester.pumpAndSettle();
    }

    testWidgets('stays closed when the server changes', (tester) async {
      await pumpRogue(
        tester,
        location: rogueRelicPath('rogue_1', relic.id),
        packs: packs,
      );
      expect(sheet, findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      for (final region in [RegionCode.cn, RegionCode.kr]) {
        await select(tester, region);
        expect(sheet, findsNothing);
      }
    });

    testWidgets('does not open twice when the server changes', (tester) async {
      await pumpRogue(
        tester,
        location: rogueRelicPath('rogue_1', relic.id),
        packs: packs,
      );
      for (final region in [RegionCode.cn, RegionCode.kr]) {
        await select(tester, region);
        expect(sheet, findsOneWidget);
      }
    });

    testWidgets('that does not exist is reported', (tester) async {
      await pumpRogue(tester, location: rogueRelicPath('rogue_1', 'nope'));
      expect(find.text(_t('rogue.relic.unknown')), findsOneWidget);
      expect(sheet, findsNothing);
    });
  });

  for (final path in [
    roguePath('rogue_99'),
    rogueOperationPath('rogue_99', 'ro1_n_1_1'),
    rogueEventPath('rogue_99', 'scene'),
  ]) {
    testWidgets('$path says the theme is not there', (tester) async {
      await pumpRogue(tester, location: path);
      expect(find.text(_t('rogue.topic.missing')), findsOneWidget);
      expect(find.byType(ToolFailureView), findsNothing);
      await tester.tap(find.text(_t('rogue.topic.toList')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), '/tools/rogue');
    });
  }

  for (final (path, tab) in [
    (rogueOperationPath('rogue_1', 'nope'), RogueTab.operations),
    (rogueEventPath('rogue_1', 'nope'), RogueTab.events),
  ]) {
    testWidgets('$path leads back to its tab', (tester) async {
      await pumpRogue(tester, location: path);
      await tester.tap(find.text(_t('kit.toList')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), roguePath('rogue_1', tab: tab));

      await tester.pumpWidget(const SizedBox());
      await pumpRogue(tester, location: path);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(toolLocation(tester), roguePath('rogue_1', tab: tab));
    });
  }
}
