import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/features/events/events_screen.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/events/events_widgets.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/events/events_fixture.dart';
import 'events_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    eventsTestI18n.t(key, params);

Finder _card(String id) => find.byKey(ValueKey('event-card-$id'));
Finder _upcoming(String id) => find.byKey(ValueKey('event-upcoming-$id'));

Finder _within(Finder of, Finder matching) =>
    find.descendant(of: of, matching: matching);

String _count(int shown) =>
    _t('events.list.count', {'shown': shown, 'total': 17});

Finder get _listScrollable =>
    _within(find.byType(CustomScrollView), find.byType(Scrollable)).first;

/// The fixture with [count] upcoming events: copies of the first.
EventsData _withUpcoming(int count) {
  final json = jsonDecode(jsonEncode(eventsPack.encode(eventsFixtureData())))
      as Map<String, Object?>;
  final upcoming = (json['upcoming']! as List).cast<Map<String, Object?>>();
  json['upcoming'] = [
    for (var index = 0; index < count; index++)
      {...upcoming.first, 'id': 'act${70 + index}side'},
  ];
  return eventsPack.decode(json);
}

void main() {
  for (final (label, size) in [
    ('a phone', eventsPhone),
    ('a desktop', eventsDesktop),
  ]) {
    group('The event list on $label', () {
      testWidgets('lists upcoming events, then the released ones newest first',
          (tester) async {
        await pumpEvents(tester, size: size);

        expect(tester.takeException(), isNull);
        expect(find.text(_t('events.tool.title')), findsWidgets);
        expect(find.text(_t('events.upcoming.title')), findsOneWidget);
        expect(find.text(_t('events.upcoming.note')), findsOneWidget);
        expect(_upcoming('act53side'), findsOneWidget);
        expect(_upcoming('act60sign'), findsOneWidget);
        expect(find.text(_t('events.released.title')), findsOneWidget);

        // The newest released event is the first card.
        await tester.scrollUntilVisible(
          _card('act4signvs'),
          120,
          scrollable: _listScrollable,
        );
        await tester.scrollUntilVisible(
          _card('act59sign'),
          120,
          scrollable: _listScrollable,
        );
        expect(
          tester.getTopLeft(_card('act4signvs')).dy,
          lessThanOrEqualTo(tester.getTopLeft(_card('act59sign')).dy),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a card says what the event is and has', (tester) async {
        await pumpEvents(tester, size: size);
        final card = _card('act13sre');
        await tester.scrollUntilVisible(card, 150, scrollable: _listScrollable);

        final event = eventsFixtureData().event('act13sre')!;
        expect(_within(card, find.text('니어 라이트 (재개방)')), findsOneWidget);
        expect(
          _within(card, find.text(_t('events.kind.sideStory'))),
          findsOneWidget,
        );
        expect(_within(card, find.text(_t('events.rerun'))), findsOneWidget);
        // Six battles (the story stage is not counted), one currency, one
        // material of tier 3 or above.
        expect(
          _within(
            card,
            find.text(
              [
                _t('events.card.stages', {'count': 6}),
                _t('events.card.currencies', {'count': 1}),
                _t('events.card.drops', {'count': 1}),
              ].join(' · '),
            ),
          ),
          findsOneWidget,
        );
        expect(event.stageCount, 6);
        expect(_within(card, find.text('와일드메인')), findsOneWidget);
        expect(_within(card, find.byType(RdCountdownChip)), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a running event counts down to its end', (tester) async {
        await pumpEvents(tester, size: size);
        final card = _card('act4signvs');
        await tester.scrollUntilVisible(card, 120, scrollable: _listScrollable);

        expect(_within(card, find.byType(RdCountdownChip)), findsOneWidget);
        expect(
          _within(card, find.textContaining(_t('events.status.endsIn'))),
          findsOneWidget,
        );
        expect(
          _within(card, find.text(_t('events.card.orundum', {'count': 200}))),
          findsOneWidget,
        );
      });

      testWidgets('a mode that stays has no end and no countdown',
          (tester) async {
        await pumpEvents(
          tester,
          size: size,
          packs: eventsFakePacks(
            events: eventsFixtureWith(
              'act59sign',
              (entry) => entry['end'] = eventsNoEnd,
            ),
          ),
        );
        final card = _card('act59sign');
        await tester.scrollUntilVisible(card, 120, scrollable: _listScrollable);

        expect(_within(card, find.byType(RdCountdownChip)), findsNothing);
        expect(_within(card, find.textContaining('2099')), findsNothing);
        expect(
          _within(
            card,
            find.text(
              _t('events.dates.permanent', {
                'date': formatEventDate(
                  eventsFixtureData().event('act59sign')!.startTime,
                ),
              }),
            ),
          ),
          findsOneWidget,
        );
        expect(
          _within(card, find.text(_t('events.period.running'))),
          findsOneWidget,
        );
      });

      testWidgets('cards load no map preview', (tester) async {
        await pumpEvents(tester, size: size);
        await tester.scrollUntilVisible(
          _card('act46side'),
          150,
          scrollable: _listScrollable,
        );

        expect(find.byType(EventIcon), findsWidgets);
        expect(find.byType(EventArt), findsNothing);
      });

      testWidgets('leaves upcoming events out when the user does',
          (tester) async {
        await pumpEvents(tester, size: size, includeUnreleased: false);

        expect(find.text(_t('events.upcoming.title')), findsNothing);
        expect(_upcoming('act53side'), findsNothing);
        expect(_card('act4signvs'), findsOneWidget);
        if (size == eventsDesktop) {
          expect(
            find.text(_t('events.list.count', {'shown': 15, 'total': 15})),
            findsOneWidget,
          );
        }
      });

      for (final scale in [1.3, 2.0]) {
        testWidgets('fits text $scale times as large', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(
            tester.platformDispatcher.clearTextScaleFactorTestValue,
          );
          await pumpEvents(tester, size: size);
          expect(tester.takeException(), isNull);

          // Past every card, to the oldest event.
          await tester.scrollUntilVisible(
            _card('act7d5'),
            200,
            scrollable: _listScrollable,
          );
          expect(tester.takeException(), isNull);
        });
      }

      testWidgets('a card opens the page of its event', (tester) async {
        await pumpEvents(tester, size: size);
        final card = _card('act4signvs');
        await tester.scrollUntilVisible(card, 120, scrollable: _listScrollable);

        await tester.tap(card);
        await tester.pumpAndSettle();

        expect(eventsTopLocation(tester), eventPath('act4signvs'));
        expect(find.text("'햇빛이여 비추소서' 출석 이벤트"), findsOneWidget);
      });

      testWidgets('searching narrows the list and the result count',
          (tester) async {
        await pumpEvents(tester, size: size);

        await tester.enterText(find.byType(TextField), '니어');
        await tester.pumpAndSettle();

        expect(_card('act13sre'), findsOneWidget);
        expect(_card('act13side'), findsOneWidget);
        expect(_card('act4signvs'), findsNothing);
        // No upcoming event matches, so their section is gone.
        expect(find.text(_t('events.upcoming.title')), findsNothing);

        // By a currency and by a reward operator.
        await tester.enterText(find.byType(TextField), '부싯돌');
        await tester.pumpAndSettle();
        expect(_card('act3mainss'), findsOneWidget);
        expect(_card('act13sre'), findsNothing);

        await tester.enterText(find.byType(TextField), '와일드메인');
        await tester.pumpAndSettle();
        expect(_card('act13sre'), findsOneWidget);
        expect(_card('act3mainss'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('says so when nothing matches', (tester) async {
        await pumpEvents(tester, size: size);

        await tester.enterText(find.byType(TextField), '없는 이벤트');
        await tester.pumpAndSettle();

        expect(find.text(_t('events.empty.title')), findsOneWidget);
        expect(find.text(_t('events.empty.filtered')), findsOneWidget);
        expect(find.byType(CustomScrollView), findsNothing);
      });

      testWidgets(
          'an upcoming event is dimmed, in its source name, with an '
          'estimate marked as one', (tester) async {
        await pumpEvents(tester, size: size);
        final tile = _upcoming('act53side');

        expect(_within(tile, find.text('直到大地变成一颗酸橙')), findsOneWidget);
        expect(
          tester
              .widget<UnreleasedBadge>(
                _within(tile, find.byType(UnreleasedBadge)),
              )
              .label,
          unreleasedLabel(eventsTestI18n, 'cn'),
        );
        expect(
          tester.widget<Opacity>(_within(tile, find.byType(Opacity))).opacity,
          lessThan(1),
        );
        // "2027년 1월 예상 (추정)" and the operator it gives.
        final estimate = _within(tile, find.textContaining('(추정)'));
        expect(estimate, findsOneWidget);
        expect(
          tester.widget<Text>(estimate).textSpan?.toPlainText(),
          contains('时隙'),
        );

        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(eventsTopLocation(tester), eventPath('act53side'));
      });

      testWidgets('shows a few upcoming events until asked for all',
          (tester) async {
        final packs = eventsFakePacks(events: _withUpcoming(7));
        await pumpEvents(tester, size: size, packs: packs);
        final preview = EventsScreen.upcomingPreview(
          size.width < 720 ? RdLayout.compact : RdLayout.expanded,
        );

        expect(_upcoming('act70side'), findsOneWidget);
        expect(_upcoming('act${70 + preview}side'), findsNothing);

        await tester.tap(find.text(_t('events.upcoming.all', {'count': 7})));
        await tester.pumpAndSettle();
        expect(_upcoming('act${70 + preview}side'), findsOneWidget);

        await tester.tap(find.text(_t('events.upcoming.less')));
        await tester.pumpAndSettle();
        expect(_upcoming('act${70 + preview}side'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('explains a pack that is not published and retries',
          (tester) async {
        final packs = FakePackService();
        await pumpEvents(tester, size: size, packs: packs);

        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(find.text(_t('kit.pack.notPublished')), findsOneWidget);
        expect(find.byType(CustomScrollView), findsNothing);

        packs.put(RegionCode.kr, eventsPack, eventsFixtureData());
        await tester.tap(find.text(_t('kit.retry')));
        await tester.pumpAndSettle();

        expect(find.byType(ToolFailureView), findsNothing);
        expect(_upcoming('act53side'), findsOneWidget);
      });

      testWidgets('explains a pack this version cannot read', (tester) async {
        final packs = eventsFakePacks()
          ..fail(RegionCode.kr, 'events', PackUnavailableReason.formatMismatch);
        await pumpEvents(tester, size: size, packs: packs);

        expect(find.text(_t('kit.pack.formatMismatch')), findsOneWidget);
      });

      testWidgets('says so when the region has no events', (tester) async {
        final packs = eventsFakePacks(events: EventsData());
        await pumpEvents(tester, size: size, packs: packs);

        expect(find.text(_t('events.empty.title')), findsOneWidget);
        expect(find.text(_t('events.empty.none')), findsOneWidget);
      });

      testWidgets('works without a snapshot to look names up in',
          (tester) async {
        await pumpEvents(tester, size: size, lookup: EventsLookup.empty);

        expect(tester.takeException(), isNull);
        expect(
          _within(_upcoming('act53side'), find.textContaining('时隙')),
          findsNothing,
        );
        // The pack names the operators of released events itself.
        final card = _card('act13sre');
        await tester.scrollUntilVisible(card, 150, scrollable: _listScrollable);
        expect(_within(card, find.text('와일드메인')), findsOneWidget);
      });
    });
  }

  group('The filters on a desktop', () {
    Finder panel() => find.byType(RdFilterPanel);
    Finder chip(String key) => _within(panel(), find.text(_t(key)));

    testWidgets('sit beside the list with the result count', (tester) async {
      await pumpEvents(tester);

      expect(panel(), findsOneWidget);
      expect(_within(panel(), find.text(_count(17))), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsNothing);
      for (final kind in EventKind.values) {
        expect(chip('events.kind.${kind.name}'), findsOneWidget);
      }
    });

    testWidgets('filter by kind, and reset', (tester) async {
      await pumpEvents(tester);

      await tester.tap(chip('events.kind.vignette'));
      await tester.pumpAndSettle();

      expect(_card('act19mini'), findsOneWidget);
      expect(_card('act7d5'), findsOneWidget);
      expect(_card('act4signvs'), findsNothing);
      expect(find.text(_t('events.upcoming.title')), findsNothing);
      expect(_within(panel(), find.text(_count(2))), findsOneWidget);

      // A second kind widens the list.
      await tester.tap(chip('events.kind.mainStory'));
      await tester.pumpAndSettle();
      expect(_card('act3mainss'), findsOneWidget);
      expect(_within(panel(), find.text(_count(4))), findsOneWidget);

      await tester.tap(_within(panel(), find.text(_t('kit.filter.reset'))));
      await tester.pumpAndSettle();
      expect(_card('act4signvs'), findsOneWidget);
      expect(_within(panel(), find.text(_count(17))), findsOneWidget);
    });

    testWidgets('filter by contents: every chosen one has to be there',
        (tester) async {
      await pumpEvents(tester);

      await tester.tap(chip('events.content.rerun'));
      await tester.pumpAndSettle();
      expect(_card('act1r6sre'), findsOneWidget);
      expect(_card('act13sre'), findsOneWidget);
      expect(_within(panel(), find.text(_count(2))), findsOneWidget);

      await tester.tap(chip('events.content.record'));
      await tester.pumpAndSettle();
      expect(_card('act1r6sre'), findsNothing);
      expect(_card('act13sre'), findsOneWidget);
      expect(_within(panel(), find.text(_count(1))), findsOneWidget);
    });

    testWidgets('filter by period against the pages\' clock', (tester) async {
      await pumpEvents(tester);

      await tester.tap(chip('events.period.running'));
      await tester.pumpAndSettle();
      expect(_card('act4signvs'), findsOneWidget);
      expect(_card('act59sign'), findsNothing);
      expect(_within(panel(), find.text(_count(1))), findsOneWidget);

      // One period at a time: upcoming events are the scheduled ones.
      await tester.tap(chip('events.period.scheduled'));
      await tester.pumpAndSettle();
      expect(_card('act4signvs'), findsNothing);
      expect(_upcoming('act53side'), findsOneWidget);
      expect(_within(panel(), find.text(_count(2))), findsOneWidget);
    });

    testWidgets('an empty result offers to reset the filters', (tester) async {
      await pumpEvents(tester);

      await tester.tap(chip('events.kind.intermezzo'));
      await tester.pumpAndSettle();
      expect(find.text(_t('events.empty.filtered')), findsOneWidget);

      await tester.tap(
        _within(
          find.byType(RdStatePanel),
          find.text(_t('kit.filter.reset')),
        ),
      );
      await tester.pumpAndSettle();
      expect(_card('act4signvs'), findsOneWidget);
    });
  });

  group('The filters on a phone', () {
    testWidgets('open in a sheet with the result count', (tester) async {
      await pumpEvents(tester, size: eventsPhone);

      expect(find.byType(RdFilterPanel), findsNothing);
      await tester.tap(find.byTooltip(_t('kit.filter.title')));
      await tester.pumpAndSettle();

      final panel = find.byType(RdFilterPanel);
      expect(panel, findsOneWidget);
      expect(_within(panel, find.text(_count(17))), findsOneWidget);

      await tester.tap(_within(panel, find.text(_t('events.period.running'))));
      await tester.pumpAndSettle();

      expect(_within(panel, find.text(_count(1))), findsOneWidget);
      expect(_card('act4signvs'), findsOneWidget);
      expect(_upcoming('act53side'), findsNothing);
      // The button says a filter is on.
      expect(
        find.byTooltip(_t('kit.filter.active', {'count': 1})),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('The list reads in English too', (tester) async {
    final packs = FakePackService()
      ..put(RegionCode.en, eventsPack, eventsFixtureData());
    await pumpEvents(tester, packs: packs, region: RegionCode.en);

    expect(find.text('Events'), findsWidgets);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Showing 17 of 17'), findsOneWidget);
    expect(find.textContaining('(estimate)'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
