import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/story_cast.dart';
import 'package:arknight_nexus/features/stories/cast/story_cast_section.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/i18n/extra/story_cast.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/story_cast_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/stories/stories_fixture.dart';
import '../../../support/text_fit.dart';
import '../../../support/tool_test_support.dart';
import '../stories_test_support.dart';

const _kr = RegionCode.kr;

/// `act9d0` with fifteen speakers, two of them operators, `main_1` with two.
final _cast = StoryCastData(
  names: [
    '아미야',
    '로도스 아일랜드 외근 오퍼레이터 A&B',
    '로프',
    for (var i = 4; i <= 15; i++) '용병 $i',
  ],
  operators: const {0: 'char_002_amiya', 2: 'char_236_rope'},
  sets: {
    'act9d0': {
      'level_act9d0_01_beg': [
        1, 1200, 0, 640, //
        for (var i = 3; i < 15; i++) ...[i, 40 - i],
      ],
      'level_act9d0_01_end': [0, 700, 2, 1],
    },
    'main_1': {
      'level_main_01-01_beg': [0, 5, 3, 2],
    },
  },
);

void main() {
  final t = storiesI18n.t;
  final toggle = find.byKey(const Key('story-cast-toggle'));

  FakePackService packs([StoryCastData? cast]) {
    final packs = FakePackService()
      ..put(_kr, storiesPack, storiesFixtureData());
    if (cast != null) {
      packs.put(_kr, storyCastPack, cast);
    }
    return packs;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await pumpToolFrames(tester);
  }

  test('has every string in every language', () {
    final keys = storyCastExtraMessages['kr']!.keys.toSet();
    expect(storyCastExtraMessages, hasLength(5));
    for (final messages in storyCastExtraMessages.values) {
      expect(messages.keys.toSet(), keys);
    }
  });

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('shows the cast after a tap at ${size.width.toInt()}',
        (tester) async {
      final harness = StoriesHarness()..packs = packs(_cast);
      await harness.pump(
        tester,
        location: storySetPath('act9d0'),
        size: size,
      );

      // Closed, it says nothing of the story and downloads nothing.
      expect(
        (harness.packs as FakePackService)
            .loads
            .where((load) => load.contains(storyCastPack.id)),
        isEmpty,
      );
      expect(find.text(t('story_cast.title')), findsOneWidget);
      expect(find.text(t('story_cast.spoiler')), findsOneWidget);
      expect(find.text('아미야'), findsNothing);

      await tap(tester, toggle);
      final section = find.byType(StoryCastSection);
      expect(find.text(t('story_cast.spoiler')), findsNothing);
      expect(
        find.text(t('story_cast.most', {'count': storyCastShown})),
        findsOneWidget,
      );
      // The sum of the episodes, most lines first.
      expect(
          find.text(t('story_cast.lines', {'count': '1,340'})), findsOneWidget);
      expect(find.text('용병 12'), findsOneWidget);
      expect(find.text('용병 14'), findsNothing);
      expect(find.text('로프'), findsNothing);
      expect(
        find.descendant(
          of: section,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is RdPortrait && widget.charId == 'char_002_amiya',
          ),
        ),
        findsOneWidget,
      );
      // What the numbers leave out is said here, not only in the sheet.
      expect(find.text(t('story_cast.note')), findsOneWidget);
      expectTextsWhole(tester, section);

      // The rest in the sheet, down to the last.
      await tap(tester, find.byKey(const Key('story-cast-all')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('story-cast-list')),
          matching: find.text(t('story_cast.note')),
        ),
        findsOneWidget,
      );
      final rope = find.byKey(const ValueKey('story-cast-char_236_rope'));
      await tester.dragUntilVisible(
        rope,
        find.byKey(const Key('story-cast-list')),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(rope);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('story-cast-list')), findsNothing);
      expect(toolTopLocation(tester), '/operators/char_236_rope');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('shows a small cast whole and leads to an operator',
      (tester) async {
    final harness = StoriesHarness()..packs = packs(_cast);
    await harness.pump(tester, location: storySetPath('main_1'));
    await tap(tester, toggle);

    expect(find.text('용병 4'), findsOneWidget);
    expect(find.text(t('story_cast.note')), findsOneWidget);
    expect(find.byKey(const Key('story-cast-all')), findsNothing);
    // Nobody to open.
    await tap(tester, find.text('용병 4'));
    expect(toolTopLocation(tester), storySetPath('main_1'));

    await tap(tester, find.byKey(const ValueKey('story-cast-char_002_amiya')));
    expect(toolTopLocation(tester), '/operators/char_002_amiya');
    toolRouter(tester).pop();
    await tester.pumpAndSettle();
    // Still open, and closed by another tap.
    await tap(tester, toggle);
    expect(find.text('용병 4'), findsNothing);
  });

  testWidgets('leaves no gap where there is no cast', (tester) async {
    final harness = StoriesHarness()..packs = packs();
    await harness.pump(tester, location: storySetPath('story_rope_set_1'));
    expect(find.byType(StoryCastSection), findsNothing);
    await harness.close(tester);

    // The pack has nothing of a region ahead.
    final ahead = FakePackService()
      ..put(_kr, storiesPack, storiesAheadFixtureData())
      ..put(_kr, storyCastPack, _cast);
    final set = storiesAheadFixtureData()
        .sets
        .firstWhere((set) => set.unreleasedSource != null);
    final aheadHarness = StoriesHarness()..packs = ahead;
    await aheadHarness.pump(tester, location: storySetPath(set.id));
    expect(find.byType(StoryCastSection), findsNothing);
  });

  testWidgets('says that nobody is recorded for a set', (tester) async {
    final harness = StoriesHarness()..packs = packs(_cast);
    await harness.pump(tester, location: storySetPath('story_rope_set_1'));
    await tap(tester, toggle);
    expect(find.text(t('story_cast.nobody')), findsOneWidget);
  });

  testWidgets('says that it could not be loaded and tries again',
      (tester) async {
    final failing = packs(_cast)
      ..fail(_kr, storyCastPack.id, PackUnavailableReason.network);
    final harness = StoriesHarness()..packs = failing;
    await harness.pump(tester, location: storySetPath('act9d0'));

    expect(find.text(t('story_cast.failed')), findsNothing);
    await tap(tester, toggle);
    expect(find.text(t('story_cast.failed')), findsOneWidget);
    expect(find.text(t('kit.pack.network')), findsOneWidget);
    final asked = failing.loads.length;
    await tap(tester, find.byKey(const Key('story-cast-retry')));
    await tester.pumpAndSettle();
    expect(failing.loads.length, asked + 1);
    expect(find.text(t('story_cast.failed')), findsOneWidget);
  });

  testWidgets('explains a pack this version cannot read', (tester) async {
    final harness = StoriesHarness()
      ..packs = (packs()
        ..fail(_kr, storyCastPack.id, PackUnavailableReason.formatMismatch));
    await harness.pump(tester, location: storySetPath('act9d0'));
    await tap(tester, toggle);

    expect(find.text(t('story_cast.failed')), findsOneWidget);
    expect(find.text(t('kit.pack.formatMismatch')), findsOneWidget);
    expectTextsWhole(tester, find.byType(StoryCastSection));
  });

  testWidgets('has room for large text on a phone', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final harness = StoriesHarness()..packs = packs(_cast);
    await harness.pump(tester, location: storySetPath('act9d0'));
    await tap(tester, toggle);

    expect(find.text('아미야'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
