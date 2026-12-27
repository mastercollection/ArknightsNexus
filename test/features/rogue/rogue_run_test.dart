import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/features/rogue/rogue_run.dart';
import 'package:arknight_nexus/features/rogue/rogue_tool.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/rogue/rogue_fixture.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'rogue_test_support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  test('stores ids without the part every one of a theme has', () {
    final held = {
      'rogue_3': {'rogue_3_relic_legacy_16', 'node_effect_R_E1_a'},
      'rogue_4': <String>{},
    };
    final json = rogueHeldToJson(held);
    expect(json, {
      'held': {
        'rogue_3': [':node_effect_R_E1_a', 'legacy_16'],
      },
    });
    expect(
      rogueHeldFromJson(jsonDecode(jsonEncode(json)) as Map<String, Object?>),
      {'rogue_3': held['rogue_3']},
    );
  });

  test('reads what is not a run as an empty one', () {
    expect(rogueHeldFromJson(null), isEmpty);
    expect(rogueHeldFromJson(const {'held': 3}), isEmpty);
    expect(
      rogueHeldFromJson(const {
        'held': {
          'rogue_1': [1, null, ''],
          'rogue_2': 'x',
        },
      }),
      isEmpty,
    );
  });

  test('every collectible of every theme fits what a tool may store', () {
    // The real themes have some 1,800 collectibles with ids like these.
    final held = {
      for (var topic = 1; topic <= 6; topic++)
        'rogue_$topic': {
          for (var i = 0; i < 320; i++) 'rogue_${topic}_relic_legacy_$i',
        },
    };
    expect(
      utf8.encode(jsonEncode(rogueHeldToJson(held))).length,
      lessThan(UserDataService.maxToolStateBytes),
    );
  });

  // A collectible of the fixture that changes a boss.
  final (topicId, relic) = [
    for (final MapEntry(key: id, value: guide) in rogueFixtureGuides.entries)
      for (final relic in guide.relics)
        if (relic.swaps.isNotEmpty) (id, relic),
  ].first;
  final guide = rogueFixtureGuides[topicId]!;
  final (from, to) = relic.swaps.first;

  test('names the boss a held collectible replaces', () {
    expect(rogueBossChanges(guide, const {}), isEmpty);
    final change = rogueBossChanges(guide, {relic.id}).first;
    expect((change.from, change.to), (from, to));
    expect(change.relics, [relic]);
  });

  testWidgets('counts held collectibles the list hides apart', (tester) async {
    const topicId = 'rogue_6';
    final own = rogueFixtureGuides[topicId]!.relics.first;
    final hidden = rogueAheadFixture.guides[topicId]!.relics
        .firstWhere((relic) => relic.unreleasedSource != null);
    final userData = UserDataService(HomeMemoryUserDataRepository());
    Future<void> pump({
      required Set<String> held,
      required bool includeUnreleased,
    }) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await userData.writeToolState(
        rogueTool.id,
        rogueHeldToJson({topicId: held}),
      );
      await pumpRogue(
        tester,
        location: roguePath(topicId, tab: RogueTab.relics),
        size: rogueSizes.first.$2,
        packs: rogueAheadFixture.packs(),
        includeUnreleased: includeUnreleased,
        overrides: [userDataServiceProvider.overrideWithValue(userData)],
      );
    }

    final note = find.text('이 목록에 보이지 않는 소장품 1개도 보유로 표시되어 있습니다.');

    await pump(held: {own.id, hidden.id}, includeUnreleased: true);
    expect(find.text('보유 2개'), findsOneWidget);
    expect(note, findsNothing);

    await pump(held: {own.id, hidden.id}, includeUnreleased: false);
    expect(find.text('보유 1개'), findsOneWidget);
    expect(note, findsOneWidget);

    // Nothing the list shows is held, and the mark can still be cleared.
    await pump(held: {hidden.id}, includeUnreleased: false);
    expect(find.text('보유 0개'), findsOneWidget);
    await tester.tap(_key('rogue-held-only'));
    await tester.pumpAndSettle();
    expect(find.text('보유로 표시한 소장품이 없습니다.'), findsOneWidget);
    await tester.tap(_key('rogue-run-new'));
    await tester.pumpAndSettle();
    await tester.tap(_key('rogue-run-clear'));
    await tester.pumpAndSettle();
    expect(note, findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (name, size) in rogueSizes) {
    testWidgets('marks, filters, warns and starts over on $name',
        (tester) async {
      final userData = UserDataService(HomeMemoryUserDataRepository());
      final path = roguePath(topicId, tab: RogueTab.relics);
      Future<void> pump() => pumpRogue(
            tester,
            location: path,
            size: size,
            overrides: [userDataServiceProvider.overrideWithValue(userData)],
          );
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await pump();
      // Found by its name, whatever is above it in the list.
      await tester.enterText(find.byType(EditableText), relic.name);
      await tester.pumpAndSettle();
      expect(find.text('보유 0개'), findsOneWidget);
      await tap(_key('rogue-held-${relic.id}'));
      expect(find.text('보유 1개'), findsOneWidget);
      expect(_key('rogue-run-swap-$from-$to'), findsOneWidget);

      // Kept over a restart.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(await userData.readToolState(rogueTool.id), isNotNull);
      await pump();
      expect(find.text('보유 1개'), findsOneWidget);

      await tap(_key('rogue-held-only'));
      expect(_key('rogue-relic-${relic.id}'), findsOneWidget);
      expect(
        find.textContaining('${guide.relics.length}개 중 1개'),
        findsOneWidget,
      );

      // The sheet has the same mark.
      await tap(_key('rogue-relic-${relic.id}'));
      expect(_key('rogue-relic-held'), findsOneWidget);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();

      await tap(_key('rogue-run-swap-$from-$to'));
      expect(toolTopLocation(tester), rogueOperationPath(topicId, to));
      toolRouter(tester).pop();
      await tester.pumpAndSettle();

      await tap(_key('rogue-run-new'));
      await tap(_key('rogue-run-clear'));
      expect(find.text('보유 0개'), findsOneWidget);
      expect(find.text('보유로 표시한 소장품이 없습니다.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1));
      expect(
        rogueHeldFromJson(await userData.readToolState(rogueTool.id)),
        isEmpty,
      );
    });
  }
}
