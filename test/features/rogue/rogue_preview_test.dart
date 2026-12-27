import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

/// The sixth theme as KR has it, with what CN is ahead by.
void main() {
  final guide = rogueAheadFixture.guides['rogue_6']!;
  final own = rogueFixtureGuides['rogue_6']!;
  final counts = rogueFixtureIndex.topic('rogue_6')!.counts;
  final ahead = rogueAheadFixture.index.topic('rogue_6')!.ahead['cn']!;
  final badges = find.text('미실장 · CN');

  Future<void> pump(
    WidgetTester tester, {
    required Size size,
    required bool includeUnreleased,
    String? location,
  }) =>
      pumpRogue(
        tester,
        size: size,
        location: location,
        packs: rogueAheadFixture.packs(),
        includeUnreleased: includeUnreleased,
      );

  for (final (label, size) in rogueSizes) {
    testWidgets('on $label a theme card counts the additions apart',
        (tester) async {
      await pump(tester, size: size, includeUnreleased: true);
      final added = find.byKey(const ValueKey('rogue-ahead-rogue_6-relics'));
      expect(
        find.descendant(of: added, matching: find.text('+${ahead.relics} CN')),
        findsOneWidget,
      );
      expect(find.textContaining(RegExp(r'^\+\d+ CN$')), findsNWidgets(5));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());

      await pump(tester, size: size, includeUnreleased: false);
      expect(find.textContaining('CN'), findsNothing);
    });

    testWidgets('on $label the lists agree with the card in both settings',
        (tester) async {
      for (final include in [true, false]) {
        final extra = include ? ahead : counts - counts;
        await pump(
          tester,
          size: size,
          includeUnreleased: include,
          location: roguePath('rogue_6', tab: RogueTab.relics),
        );
        final relics = counts.relics + extra.relics;
        expect(
          find.text(
            rogueTestI18n.t('rogue.count', {'shown': relics, 'total': relics}),
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox());

        await pump(
          tester,
          size: size,
          includeUnreleased: include,
          location: roguePath('rogue_6', tab: RogueTab.events),
        );
        final events = counts.events + extra.events;
        expect(
          find.text(
            rogueTestI18n.t('rogue.count', {'shown': events, 'total': events}),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('on $label the added entries are marked, or not there',
        (tester) async {
      for (final (tab, name) in [
        (RogueTab.overview, '盲目者所见'),
        (RogueTab.operations, '贫瘠行军'),
        (RogueTab.relics, '谒日之祈'),
        (RogueTab.events, '大红按钮'),
        (RogueTab.squads, '团结阵线分队'),
        (RogueTab.difficulty, null),
        (RogueTab.endings, '旧日重燃'),
      ]) {
        final location = roguePath('rogue_6', tab: tab);
        await pump(
          tester,
          size: size,
          includeUnreleased: true,
          location: location,
        );
        final entry = name == null ? badges : find.text(name);
        final list = find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first;
        for (var turn = 0; turn < 40 && entry.evaluate().isEmpty; turn++) {
          await tester.drag(list, const Offset(0, -300));
          await tester.pump();
        }
        expect(entry, findsWidgets, reason: tab.name);
        expect(badges, findsWidgets, reason: tab.name);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());

        await pump(
          tester,
          size: size,
          includeUnreleased: false,
          location: location,
        );
        expect(badges, findsNothing, reason: tab.name);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets('an encounter marks the choices and scenes KR lacks',
      (tester) async {
    final location = rogueEventPath('rogue_6', 'ro6_final1');
    final ownChoices =
        rogueFixtureEvents['rogue_6']!.event('ro6_final1')!.choices.length;
    Finder choice(int index) => find.byKey(ValueKey('rogue-choice-$index'));

    await pump(
      tester,
      size: rogueSizes.last.$2,
      includeUnreleased: true,
      location: location,
    );
    // The choice, the collectible it gives and its scene.
    expect(badges, findsNWidgets(3));
    expect(choice(ownChoices), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await pump(
      tester,
      size: rogueSizes.last.$2,
      includeUnreleased: false,
      location: location,
    );
    expect(badges, findsNothing);
    expect(choice(ownChoices), findsNothing);
    expect(choice(ownChoices - 1), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // A whole encounter of CN opens from a link in either setting.
    await pump(
      tester,
      size: rogueSizes.first.$2,
      includeUnreleased: false,
      location: rogueEventPath('rogue_6', 'ro6_end4'),
    );
    expect(find.text('大红按钮'), findsWidgets);
    expect(badges, findsOneWidget);
  });

  testWidgets('a link opens a collectible over its tab', (tester) async {
    final relic = own.relics.first;
    await pump(
      tester,
      size: rogueSizes.first.$2,
      includeUnreleased: false,
      location: rogueRelicPath('rogue_6', relic.id),
    );
    // In the list and in the sheet.
    expect(find.text(relic.name), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());

    final hidden = guide.relics.last;
    await pump(
      tester,
      size: rogueSizes.first.$2,
      includeUnreleased: false,
      location: rogueRelicPath('rogue_6', hidden.id),
    );
    expect(find.text(hidden.name), findsOneWidget);
    expect(badges, findsOneWidget);
    expect(
      toolLocation(tester),
      startsWith(roguePath('rogue_6', tab: RogueTab.relics)),
    );
  });
}
