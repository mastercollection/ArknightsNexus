import 'package:arknight_nexus/i18n/nexus_i18n.dart' show regionProvider;
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart'
    show unreleasedLabel;
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/stories/stories_fixture.dart';
import '../../support/tool_test_support.dart';
import 'stories_test_support.dart';

void main() {
  final t = storiesI18n.t;

  Finder set(String id) => find.byKey(ValueKey('stories-set-$id'));

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  final list = find.descendant(
    of: find.byType(CustomScrollView),
    matching: find.byType(Scrollable),
  );
  Finder badge(Finder of, String source) => find.descendant(
        of: of,
        matching: find.text(unreleasedLabel(storiesI18n, source)),
      );

  for (final size in [storiesPhone, storiesDesktop]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('lists the archive by kind, without a download',
          (tester) async {
        final harness = StoriesHarness();
        await harness.pump(tester, size: size);

        expect(set('main_1'), findsOneWidget);
        expect(find.text('에피소드 1'), findsOneWidget);
        expect(set('act9d0'), findsNothing);

        await tap(tester, 'stories-tab-event');
        expect(set('act9d0'), findsOneWidget);
        expect(set('main_1'), findsNothing);

        await tap(tester, 'stories-tab-mini');
        expect(set('act8mini'), findsOneWidget);

        await tap(tester, 'stories-tab-record');
        expect(
          find.descendant(
            of: set('story_rope_set_1'),
            matching: find.text('로프'),
          ),
          findsOneWidget,
        );
        expect(harness.http.requests, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows the storylines in the game\'s order', (tester) async {
        final harness = StoriesHarness();
        await harness.pump(tester, size: size);
        await tap(tester, 'stories-tab-lines');

        expect(find.text(t('stories.lines.note')), findsOneWidget);
        expect(find.text('HOUR OF AN AWAKENING'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const ValueKey('stories-before-main_7-act9d0')),
        );
        expect(find.text(t('stories.lines.before')), findsOneWidget);

        // Closes the first line and opens the second.
        await tap(tester, 'stories-line-mainLine');
        expect(find.text('HOUR OF AN AWAKENING'), findsNothing);
        await tap(tester, 'stories-line-ssLine_1');
        await tap(tester, 'stories-step-act8mini');
        expect(toolTopLocation(tester), storySetPath('act8mini'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('searches sets and episodes', (tester) async {
        final harness = StoriesHarness();
        await harness.pump(tester, size: size);
        final field = find.byKey(const Key('stories-search'));

        await tester.enterText(field, '빙원');
        await tester.pumpAndSettle();
        expect(set('main_6'), findsOneWidget);
        expect(set('main_1'), findsNothing);
        await tap(tester, 'stories-found-level_main_06-12_end');
        expect(
          toolTopLocation(tester),
          storyEpisodePath('main_6', 'level_main_06-12_end'),
        );

        toolRouter(tester).pop();
        await tester.pumpAndSettle();
        await tester.enterText(field, '없는 말');
        await tester.pumpAndSettle();
        expect(find.text(t('stories.search.none')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists what the regions ahead have by itself, marked',
          (tester) async {
        final harness = StoriesHarness()..addAhead();
        await harness.pump(tester, size: size);
        await tap(tester, 'stories-tab-event');
        // Neither among the region's own nor in their number.
        expect(set('act52side'), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('stories-tab-event')),
            matching: find.text('3'),
          ),
          findsOneWidget,
        );

        await tap(tester, 'stories-tab-ahead');
        expect(find.text(t('stories.ahead.note')), findsOneWidget);
        await tester.ensureVisible(set('act53side'));
        expect(badge(set('act53side'), 'CN'), findsOneWidget);
        expect(find.text('直到大地变成一颗酸橙'), findsOneWidget);
        await tester.scrollUntilVisible(
          set('act21mini'),
          200,
          scrollable: list,
        );
        expect(badge(set('act21mini'), 'EN'), findsOneWidget);
        await tester.scrollUntilVisible(
          set('story_nights_set_2'),
          200,
          scrollable: list,
        );
        expect(badge(set('story_nights_set_2'), 'CN'), findsOneWidget);
        expect(harness.http.requests, isEmpty);
        expect(tester.takeException(), isNull);
      });

      testWidgets('shows sets of a region ahead on a storyline, not counted',
          (tester) async {
        final harness = StoriesHarness()..addAhead();
        await harness.pump(tester, size: size);
        await tap(tester, 'stories-tab-lines');
        await tap(tester, 'stories-line-mainLine');
        await tap(tester, 'stories-line-ssLine_8');
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('stories-line-ssLine_8')),
            matching: find.text(t('stories.lines.count', {'count': 1})),
          ),
          findsOneWidget,
        );
        final step = find.byKey(const ValueKey('stories-step-act52side'));
        await tester.ensureVisible(step);
        expect(badge(step, 'CN'), findsOneWidget);
        expect(
          find.descendant(of: step, matching: find.text('2')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('finds the stories of a region ahead', (tester) async {
    final harness = StoriesHarness()..addAhead();
    await harness.pump(tester);
    final field = find.byKey(const Key('stories-search'));
    await tester.enterText(field, '昨日海');
    await tester.pumpAndSettle();
    expect(badge(set('act52side'), 'CN'), findsOneWidget);
    await tester.enterText(field, 'YW-1');
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stories-found-level_act52side_01_beg')),
      findsOneWidget,
    );
  });

  testWidgets('shows nothing of a region ahead while the setting is off',
      (tester) async {
    final harness = StoriesHarness()
      ..addAhead()
      ..includeUnreleased = false;
    await harness.pump(tester);
    expect(
      find.byKey(const ValueKey('stories-tab-ahead'), skipOffstage: false),
      findsNothing,
    );
    await tester.enterText(find.byKey(const Key('stories-search')), '昨日海');
    await tester.pumpAndSettle();
    expect(find.text(t('stories.search.none')), findsOneWidget);
    await harness.close(tester);

    await harness.pump(tester, location: storySetPath('act52side'));
    expect(find.text(t('stories.set.missing')), findsOneWidget);
    await harness.close(tester);
    await harness.pump(
      tester,
      location: storyEpisodePath('act52side', 'level_act52side_st01'),
    );
    expect(find.text(t('stories.set.missing')), findsOneWidget);
    expect(harness.http.requests, isEmpty);
  });

  testWidgets('leaves the list of the regions ahead with the last of them',
      (tester) async {
    final harness = StoriesHarness()..addAhead();
    (harness.packs as FakePackService)
        .put(RegionCode.cn, storiesPack, storiesFixtureData());
    await harness.pump(tester);
    await tap(tester, 'stories-tab-ahead');
    ProviderScope.containerOf(tester.element(find.byType(RdToolPage)))
        .read(regionProvider.notifier)
        .state = RegionCode.cn;
    await tester.pumpAndSettle();
    expect(set('main_1'), findsOneWidget);
    expect(find.byKey(const ValueKey('stories-tab-ahead')), findsNothing);
  });

  testWidgets('goes on with the story read last', (tester) async {
    final harness = StoriesHarness();
    await harness.userData.writeToolState('stories', {
      'sets': [
        ['main_1', 'level_main_01-01_beg', 3],
        ['main_6', 'level_main_06-10_end', -1],
        // Of another region.
        ['act99side', 'level_act99side_01_beg', 1],
      ],
    });
    await harness.pump(tester);

    expect(find.text(t('stories.resume.next')), findsOneWidget);
    await tap(tester, 'stories-resume');
    expect(
      toolTopLocation(tester),
      storyEpisodePath('main_6', 'level_main_06-11_beg'),
    );
  });

  testWidgets('says that the data is missing, and tries again', (tester) async {
    final harness = StoriesHarness()..packs = FakePackService();
    await harness.pump(tester);
    expect(find.byType(ToolFailureView), findsOneWidget);

    (harness.packs as FakePackService)
        .put(RegionCode.kr, storiesPack, storiesFixtureData());
    await tester.tap(find.text(t('kit.retry')));
    await tester.pumpAndSettle();
    expect(set('main_1'), findsOneWidget);
  });

  testWidgets('says that a region has none of a kind', (tester) async {
    final harness = StoriesHarness()
      ..packs = (FakePackService()
        ..put(
          RegionCode.kr,
          storiesPack,
          StoriesData(
            sets: [storiesFixtureData().set('main_1')!],
          ),
        ));
    await harness.pump(tester);
    for (final tab in ['mini', 'lines']) {
      await tap(tester, 'stories-tab-$tab');
      expect(find.text(t('stories.empty')), findsOneWidget);
    }
  });

  testWidgets('follows the region', (tester) async {
    final harness = StoriesHarness();
    await harness.pump(tester);
    ProviderScope.containerOf(tester.element(find.byType(RdToolPage)))
        .read(regionProvider.notifier)
        .state = RegionCode.en;
    await tester.pumpAndSettle();
    // Nothing is published for it here.
    expect(find.byType(ToolFailureView), findsOneWidget);
    expect(set('main_1'), findsNothing);
  });
}
