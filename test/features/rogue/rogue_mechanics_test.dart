import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/packs/rogue_mechanics.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/rogue/rogue_filter.dart';
import 'package:arknight_nexus/features/rogue/rogue_mechanics_tab.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/rogue/rogue_widgets.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_mechanics_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Finder get _list => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .last;

String _t(String key, [Map<String, Object?> params = const {}]) =>
    rogueTestI18n.t(key, params);

Future<void> _pump(
  WidgetTester tester,
  String topicId, {
  required Size size,
  FakePackService? packs,
  bool includeUnreleased = true,
}) =>
    pumpRogue(
      tester,
      location: roguePath(topicId, tab: RogueTab.mechanics),
      size: size,
      packs: packs,
      includeUnreleased: includeUnreleased,
    );

Future<void> _pick(WidgetTester tester, String section) async {
  await tester.tap(
    find.descendant(
      of: find.byType(RdFacetChips<String>),
      matching: find.text(_t('rogue.mech.$section')),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the filter', () {
    final mechanics = rogueFixture.mechanics['rogue_4']!;

    test('counts the matches of every section and narrows to one', () {
      final all = applyRogueMechanicFilter(
        mechanics,
        const RogueMechanicFilter(),
      );
      expect(all.shown, all.total);
      expect(all.sections, hasLength(mechanics.sections.length));

      final one = applyRogueMechanicFilter(
        mechanics,
        const RogueMechanicFilter(section: 'ages'),
      );
      expect(one.sections.single.id, 'ages');
      expect(one.counts, all.counts);
      expect(one.total, all.total);
    });

    test('finds a name, an effect, the text of a step and a label', () {
      List<String> found(String query) => [
            for (final section in applyRogueMechanicFilter(
              mechanics,
              RogueMechanicFilter(query: query),
              textOf: (text) => rogueMechanicText(rogueTestI18n, text),
            ).sections)
              section.id,
          ];
      expect(found('재앙 시대'), ['ages']);
      expect(found('흐느낌의 가시'), ['ages']);
      expect(found('바벨의 서약'), ['thoughts', 'formulas']);
      expect(found(_t('rogue.mech.code.rarity.SUPER_RARE')), [
        'interpretation',
      ]);
      expect(found('SUPER_RARE'), isEmpty);
    });
  });

  test('a code without a string shows its own last part', () {
    expect(rogueMechanicText(rogueTestI18n, '@area.SKY'), 'SKY');
    expect(rogueMechanicText(rogueTestI18n, '염원'), '염원');
  });

  for (final (label, size) in rogueSizes) {
    group('On $label', () {
      for (final MapEntry(key: id, value: mechanics)
          in rogueFixture.mechanics.entries) {
        testWidgets('every section of $id lays out', (tester) async {
          await _pump(tester, id, size: size);
          for (final section in mechanics.sections) {
            await _pick(tester, section.id);
            expect(_key('rogue-mech-${section.id}'), findsOneWidget);
            expect(
              _key('rogue-mech-${section.id}-${section.entries.first.id}'),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            await _pick(tester, section.id);
          }
        });
      }

      testWidgets('a search narrows the list and can end it', (tester) async {
        await _pump(tester, 'rogue_3', size: size);
        await tester.enterText(find.byType(EditableText), '배척');
        await tester.pumpAndSettle();
        expect(
          _key('rogue-mech-foldartals-rogue_3_totem_R_L1'),
          findsOneWidget,
        );
        expect(_key('rogue-mech-flairs'), findsNothing);

        await tester.enterText(find.byType(EditableText), 'zzz');
        await tester.pumpAndSettle();
        expect(find.byType(RdStatePanel), findsOneWidget);
      });

      testWidgets('a combination opens the collectible it makes',
          (tester) async {
        await _pump(tester, 'rogue_4', size: size);
        await _pick(tester, 'formulas');
        final link = _key('rogue-mech-relic-rogue_4_relic_final_1');
        await tester.scrollUntilVisible(link, 200, scrollable: _list);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(RdSheetFrame), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('what only CN has is marked, and hidden when not wanted',
      (tester) async {
    const size = Size(1440, 900);
    final packs = rogueAheadFixture.packs();
    const part = 'rogue-mech-parts-rogue_6_scrap_M_13';

    await _pump(tester, 'rogue_6', size: size, packs: packs);
    await _pick(tester, 'parts');
    expect(
      find.descendant(
        of: _key(part),
        matching: find.byType(RogueUnreleasedBadge),
      ),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      'rogue_6',
      size: size,
      packs: packs,
      includeUnreleased: false,
    );
    await _pick(tester, 'parts');
    expect(_key(part), findsNothing);
    expect(find.byType(RogueUnreleasedBadge), findsNothing);
  });

  for (final (label, size) in rogueSizes) {
    testWidgets('the rewards of a challenge lead to the items on $label',
        (tester) async {
      await pumpRogue(
        tester,
        location: roguePath('rogue_1', tab: RogueTab.mechanics),
        size: size,
        overrides: [
          eventsLookupOfProvider.overrideWith(
            (ref, region) async => EventsLookup(
              items: {
                for (final (id, name) in [('4001', '용문폐'), ('30115', '중합체')])
                  id: ItemEntry(
                    itemId: id,
                    name: name,
                    description: '',
                    rarity: 'TIER_4',
                    iconId: id,
                    sortId: 1,
                    usage: '',
                    obtainApproach: '',
                    classifyType: 'NONE',
                    itemType: 'MATERIAL',
                  ),
              },
            ),
          ),
        ],
      );
      await _pick(tester, 'challenges');
      expect(find.text(_t('rogue.mech.rewards')), findsOneWidget);
      final lmd = _key('rogue-mech-reward-4001');
      await tester.scrollUntilVisible(lmd, 200, scrollable: _list);
      expect(
        find.descendant(of: lmd, matching: find.text('용문폐 ×10,000')),
        findsOneWidget,
      );
      // An item the region's data lacks keeps its id and leads nowhere.
      expect(
        find.descendant(
          of: _key('rogue-mech-reward-3301'),
          matching: find.text('3301 ×15'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(lmd);
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), '/items/4001');
    });

    testWidgets('a monthly squad says how its tokens are read on $label',
        (tester) async {
      await _pump(tester, 'rogue_6', size: size);
      await _pick(tester, 'monthly');
      expect(find.text(_t('rogue.mech.note.monthly')), findsOneWidget);
      expect(
        find.text('rogue_6_token_bp ×1,000', skipOffstage: false),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a value read into the data is labelled as an estimate',
      (tester) async {
    await _pump(tester, 'rogue_4', size: const Size(1440, 900));
    await _pick(tester, 'interpretation');
    expect(find.text(_t('rogue.estimate')), findsOneWidget);
    expect(find.text(_t('rogue.mech.note.interpretation')), findsOneWidget);
  });

  testWidgets('says so when the mechanics are not published', (tester) async {
    final packs = rogueFixturePacks();
    final without = FakePackService()
      ..put(RegionCode.kr, roguePack, rogueFixture.index)
      ..put(
        RegionCode.kr,
        rogueGuidePack,
        rogueFixture.guides['rogue_6']!,
        shard: 'rogue_6',
      );
    await _pump(
      tester,
      'rogue_6',
      size: const Size(1440, 900),
      packs: without,
    );
    expect(find.byType(ToolFailureView), findsOneWidget);

    without.put<RogueMechanics>(
      RegionCode.kr,
      rogueMechanicsPack,
      await packs.load(RegionCode.kr, rogueMechanicsPack, shard: 'rogue_6'),
      shard: 'rogue_6',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(ToolFailureView),
        matching: find.byType(RdButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(_key('rogue-mech-weather'), findsOneWidget);
  });
}
