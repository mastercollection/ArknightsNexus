import 'package:arknight_nexus/features/rogue/rogue_filter.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/features/rogue/rogue_widgets.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import 'rogue_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    rogueTestI18n.t(key, params);

void main() {
  for (final (label, size) in rogueSizes) {
    testWidgets('$label shows every event of the fixture', (tester) async {
      for (final MapEntry(key: topicId, value: events)
          in rogueFixtureEvents.entries) {
        for (final event in events.events) {
          await pumpRogue(
            tester,
            location: rogueEventPath(topicId, event.id),
            size: size,
          );
          expect(tester.takeException(), isNull, reason: event.id);
          expect(find.text(event.title), findsWidgets);
          expect(
            find.byWidgetPredicate(
              (widget) =>
                  widget.key is ValueKey<String> &&
                  (widget.key! as ValueKey<String>)
                      .value
                      .startsWith('rogue-choice-'),
            ),
            findsNWidgets(event.choices.length),
          );
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  }

  testWidgets('a choice shows the scenes it leads to on a tap', (tester) async {
    final (topicId, event, index) = [
      for (final MapEntry(:key, :value) in rogueFixtureEvents.entries)
        for (final event in value.events)
          for (final (index, choice) in event.choices.indexed)
            if (choice.next.length == 1) (key, event, index),
    ].first;
    await pumpRogue(tester, location: rogueEventPath(topicId, event.id));

    final card = find.byKey(ValueKey('rogue-choice-$index'));
    final toggle = find.descendant(
      of: card,
      matching: find.text(_t('rogue.event.showNext')),
    );
    await tester.ensureVisible(toggle);
    expect(
      find.descendant(of: card, matching: find.byType(RdInset)),
      findsNothing,
    );
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: card, matching: find.byType(RdInset)),
      findsOneWidget,
    );
    final scene = event.scenes[event.choices[index].next.single];
    expect(
      find.descendant(
        of: card,
        matching: find.textContaining(
          stripRogueMarkup(scene.text).split('\n').first,
          findRichText: true,
        ),
      ),
      findsWidgets,
    );
  });

  testWidgets('says that the kind is inferred and lists unlinked scenes',
      (tester) async {
    await pumpRogue(tester, location: rogueEventPath('rogue_1', '3'));
    expect(find.textContaining(_t('rogue.event.kind')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(_t('rogue.event.others')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a choice opens the collectible it names', (tester) async {
    await pumpRogue(tester, location: rogueEventPath('rogue_1', '3'));
    final relic = rogueFixtureGuides['rogue_1']!.relic('rogue_1_relic_m03')!;
    final link = find.text(relic.name);
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsOneWidget);
    expect(find.text('No.${relic.number}'), findsOneWidget);
  });

  testWidgets('a choice links every collectible its effect names',
      (tester) async {
    await pumpRogue(tester, location: rogueEventPath('rogue_4', 'ro4_fin4'));
    final links = find.descendant(
      of: find.byKey(const ValueKey('rogue-choice-0')),
      matching: find.byType(RogueLink),
    );
    expect(
      [for (final link in tester.widgetList<RogueLink>(links)) link.label],
      ['종결의 뼈대', '영겁의 열쇠'],
    );
  });

  testWidgets('an unknown event says so and leads back to the tab',
      (tester) async {
    await pumpRogue(tester, location: rogueEventPath('rogue_1', 'nothing'));
    expect(find.text(_t('rogue.event.missing')), findsOneWidget);
    await tester.tap(find.byTooltip(_t('kit.back')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), roguePath('rogue_1', tab: RogueTab.events));
  });
}
