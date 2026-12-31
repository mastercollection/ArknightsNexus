import 'dart:async';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/gallery/gallery_tool.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show unreleasedLabel;
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/services/story_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'stories_test_support.dart';

void main() {
  final t = storiesI18n.t;

  /// Without waiting for the opened page, which may be loading for good.
  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await pumpToolFrames(tester);
  }

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('shows the set and its way on at ${size.width.toInt()}',
        (tester) async {
      final harness = StoriesHarness()
        ..events = const [
          EventEntry(
            id: 'act9d0',
            name: '흑야의 회고록',
            kind: EventKind.sideStory,
            type: 'TYPE_ACT9D0',
            startTime: 0,
            endTime: 1,
          ),
        ];
      harness.http.script(
        '[uc]info/activities/act9d0/level_act9d0_01_beg',
        '{@nickname} 박사는 매장을 보았다.',
      );
      await harness.pump(
        tester,
        location: storySetPath('act9d0'),
        size: size,
      );

      expect(find.textContaining('W와 동료들의 이야기다.'), findsOneWidget);
      expect(find.text('비기너'), findsOneWidget);
      expect(find.text('방주'), findsOneWidget);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('stories-set-lineBefore')),
        findsNothing,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('stories-episode-level_act9d0_01_beg')),
      );
      await tester.pumpAndSettle();
      expect(find.text('DM-1 매장'), findsWidgets);
      expect(find.text('박사는 매장을 보았다.'), findsOneWidget);

      await tap(tester, 'stories-set-event');
      expect(toolTopLocation(tester), eventPath('act9d0'));
      toolRouter(tester).pop();
      await tester.pumpAndSettle();
      await tap(tester, 'stories-set-gallery');
      expect(
        toolTopLocation(tester),
        galleryGroupPath('setId_ssLine_act9d0'),
      );
      toolRouter(tester).pop();
      await tester.pumpAndSettle();
      await tap(tester, 'stories-after-act9d0-main_7');
      expect(toolTopLocation(tester), storySetPath('main_7'));
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in [storiesPhone, storiesDesktop]) {
    testWidgets('shows a set of a region ahead at ${size.width.toInt()}',
        (tester) async {
      final harness = StoriesHarness()
        ..addAhead()
        ..upcoming = const [
          UpcomingEvent(
            id: 'act52side',
            name: '昨日海',
            kind: EventKind.sideStory,
            type: 'TYPE_ACT52SIDE',
            sourceStartTime: 1791500400,
            sourceEndTime: 1791500401,
            unreleasedSource: 'cn',
          ),
        ];
      harness.http.script(
        '[uc]info/activities/act52side/level_act52side_st01',
        '博士{@nickname}来到了海边。',
        region: RegionCode.cn,
      );
      await harness.pump(
        tester,
        location: storySetPath('act52side'),
        size: size,
      );
      expect(find.text(unreleasedLabel(storiesI18n, 'cn')), findsOneWidget);
      expect(
        find.text(t('stories.unreleased.note', {'source': 'CN'})),
        findsOneWidget,
      );
      expect(find.textContaining('CN 서버 2026'), findsOneWidget);
      // Its place is no number of the region's storyline.
      expect(find.byKey(const Key('stories-set-line')), findsOneWidget);
      expect(find.textContaining(' / '), findsNothing);
      await tester.ensureVisible(
        find.byKey(const ValueKey('stories-episode-level_act52side_st01')),
      );
      await tester.pumpAndSettle();
      expect(find.text('YW-ST-1 羽兽盘旋'), findsOneWidget);
      // Called as the CN scripts call the player.
      expect(find.text('博士来到了海边。'), findsOneWidget);
      expect(
        harness.http.requests.map((uri) => uri.toString()),
        everyElement(contains('/cn/gamedata/')),
      );
      expect(tester.takeException(), isNull);

      await tap(tester, 'stories-set-event');
      expect(toolTopLocation(tester), eventPath('act52side'));
    });
  }

  testWidgets('marks a set of a region ahead next on the storyline',
      (tester) async {
    final harness = StoriesHarness()..addAhead();
    await harness.pump(tester, location: storySetPath('1stact'));
    expect(find.text('1 / 1'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stories-set-lineAfter')),
        matching: find.text(unreleasedLabel(storiesI18n, 'cn')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('leads from a chapter to the event it opened as', (tester) async {
    EventEntry event(String id, int start) => EventEntry(
          id: id,
          name: id,
          kind: EventKind.mainStory,
          type: 'MAINLINE',
          startTime: start,
          endTime: start + 1,
          zones: const [
            EventZone(
              zoneId: 'main_14',
              stages: [EventStage(stageId: 'main_14-20', code: '14-21')],
            ),
          ],
        );
    final harness = StoriesHarness()
      ..events = [event('act9again', 5), event('act1mainss', 3)];
    await harness.pump(tester, location: storySetPath('main_14'));
    await tap(tester, 'stories-set-event');
    expect(toolTopLocation(tester), eventPath('act1mainss'));
    await harness.close(tester);

    // The early chapters were never events.
    await harness.pump(tester, location: storySetPath('main_1'));
    expect(find.byKey(const Key('stories-set-event')), findsNothing);
  });

  testWidgets('links to no page that is not there', (tester) async {
    final harness = StoriesHarness();
    await harness.pump(
      tester,
      location: storySetPath('act9d0'),
      gallery: false,
    );
    expect(find.byKey(const Key('stories-set-event')), findsNothing);
    expect(find.byKey(const Key('stories-set-gallery')), findsNothing);
  });

  testWidgets('leads to the operator of a record', (tester) async {
    final harness = StoriesHarness();
    await harness.pump(tester, location: storySetPath('story_rope_set_1'));
    expect(find.text(t('stories.synopsis.none')), findsNWidgets(2));
    await tap(tester, 'stories-set-operator');
    expect(toolTopLocation(tester), '/operators/char_236_rope');
  });

  testWidgets('starts, then goes on where it was left', (tester) async {
    final harness = StoriesHarness();
    await harness.pump(tester, location: storySetPath('main_1'));
    expect(find.text(t('stories.resume.start')), findsOneWidget);
    await harness.close(tester);

    await harness.userData.writeToolState('stories', {
      'sets': [
        ['main_1', 'level_main_01-01_end', 2],
      ],
    });
    await harness.pump(tester, location: storySetPath('main_1'));
    expect(find.text(t('stories.episode.current')), findsOneWidget);
    expect(find.text(t('stories.resume.continue')), findsOneWidget);
    await tap(tester, 'stories-set-read');
    expect(
      toolTopLocation(tester),
      storyEpisodePath('main_1', 'level_main_01-01_end'),
    );
  });

  testWidgets('asks for at most four synopses at a time, of this set only',
      (tester) async {
    final harness = StoriesHarness();
    final gate = harness.http.gate = Completer<void>();
    await harness.pump(
      tester,
      location: storySetPath('act5d0'),
      size: storiesDesktop,
      settle: false,
    );
    await pumpToolFrames(tester);
    expect(
      harness.http.requests,
      hasLength(StoryService.maxSynopsisRequests),
    );
    expect(
      harness.http.requests.map((uri) => uri.toString()),
      everyElement(contains('act5d0')),
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(harness.http.requests, hasLength(5));
  });

  testWidgets('tries a synopsis again that could not be loaded',
      (tester) async {
    final harness = StoriesHarness();
    harness.http.failure = const NetworkFailure('offline');
    await harness.pump(tester, location: storySetPath('story_doberm_set_1'));
    final failed = find.textContaining(t('stories.synopsis.failed'));
    expect(failed, findsOneWidget);

    harness.http.failure = null;
    await tester.tap(failed);
    await tester.pumpAndSettle();
    expect(find.text(t('stories.synopsis.none')), findsOneWidget);
  });

  testWidgets('says that the region lacks the set', (tester) async {
    final harness = StoriesHarness();
    await harness.pump(tester, location: storySetPath('act99side'));
    expect(find.text(t('stories.set.missing')), findsOneWidget);
    await tester.tap(find.widgetWithText(RdButton, t('stories.set.toList')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), storiesTool.path);
  });
}
