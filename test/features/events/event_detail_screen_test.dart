import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/packs/skins.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/events/events_widgets.dart';
import 'package:arknight_nexus/features/farm/farm_tool.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/stories_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:arknight_nexus/widgets/cached_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/autochess_sample.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/tool_test_support.dart';
import '../stages/stages_ahead_fixture.dart';
import 'events_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    eventsTestI18n.t(key, params);

Finder _within(Finder of, Finder matching) =>
    find.descendant(of: of, matching: matching);

/// The section headed [titleKey].
Finder _section(String titleKey) => find.ancestor(
      of: find.text(_t(titleKey)),
      matching: find.byType(EventSection),
    );

Finder _link(String eventId) => find.byKey(ValueKey('event-link-$eventId'));

/// The box a chip or a stage tile named [text] is drawn in.
EventLinkBox _box(WidgetTester tester, Finder of) =>
    tester.widget<EventLinkBox>(
      find.ancestor(of: of, matching: find.byType(EventLinkBox)).first,
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
}

void main() {
  final fixture = eventsFixtureData();

  for (final (label, size) in [
    ('a phone', eventsPhone),
    ('a desktop', eventsDesktop),
  ]) {
    group('The page of an event on $label', () {
      testWidgets(
          'has its dates, schedule, zones, drops, rewards and '
          'missions', (tester) async {
        final event = fixture.event('act46side')!;
        await pumpEvents(tester, location: eventPath('act46side'), size: size);

        expect(tester.takeException(), isNull);
        expect(find.text('설산 강림 1101'), findsOneWidget);
        expect(find.text(_t('events.kind.sideStory')), findsOneWidget);
        expect(
          find.text(formatEventDateTimeRange(event.startTime, event.endTime)),
          findsOneWidget,
        );
        // The rewards stay a week after the stages close.
        expect(find.text(_t('events.detail.rewardEnd')), findsOneWidget);
        expect(
          find.text(formatEventDateTime(event.rewardEndTime)),
          findsOneWidget,
        );
        expect(event.rewardEndTime, greaterThan(event.endTime));

        // The schedule: one line for each opening.
        final schedule = _section('events.detail.schedule');
        for (final node in event.timeline) {
          expect(_within(schedule, find.text(node.title)), findsOneWidget);
          expect(
            _within(schedule, find.text(formatEventDateTime(node.at))),
            findsOneWidget,
          );
        }

        // Zones with their unlock text and opening day.
        final stages = _section('events.detail.stages');
        expect(_within(stages, find.text('순례의 여정')), findsOneWidget);
        expect(_within(stages, find.text('개혁의 길')), findsOneWidget);
        expect(_within(stages, find.text('성산의 마음')), findsOneWidget);
        expect(
          _within(stages, find.text('[순례의 여정] 완료 후 개방')),
          findsNWidgets(2),
        );
        expect(
          _within(
            stages,
            find.text(
              _t('events.detail.zone.opens', {
                'date': formatEventDateTime(event.zones[1].openAt!),
              }),
            ),
          ),
          findsOneWidget,
        );
        // The first zone opens with the event and says nothing of it.
        expect(
          _within(
            stages,
            find.text(
              _t('events.detail.zone.opens', {
                'date': formatEventDateTime(event.zones[0].openAt!),
              }),
            ),
          ),
          findsNothing,
        );
        for (final code in ['OS-ST-1', 'OS-TR-1', 'OS-EX-2', 'OS-S-2']) {
          expect(_within(stages, find.text(code)), findsOneWidget);
        }

        // The material of tier 3 and the stage it drops in.
        final drops = _section('events.detail.drops');
        expect(_within(drops, find.text('당 팩')), findsOneWidget);
        expect(_within(drops, find.text('OS-7')), findsOneWidget);
        expect(
          _within(drops, find.text(_t('events.detail.drops.note'))),
          findsOneWidget,
        );

        expect(
          _within(
            _section('events.detail.operators'),
            find.text('아스트젠 더 라이트체이서'),
          ),
          findsOneWidget,
        );
        expect(
          _within(
            _section('events.detail.currencies'),
            find.text('설원용 다목적 탐지기'),
          ),
          findsOneWidget,
        );

        final missions = _section('events.detail.missions');
        for (final text in ['OS-1 클리어', 'OS-3 클리어', 'OS-5 클리어']) {
          expect(_within(missions, find.text(text)), findsOneWidget);
        }
        // A reward the snapshot does not know keeps the pack's name.
        expect(
          _within(missions, find.textContaining('금 문양 커튼', findRichText: true)),
          findsOneWidget,
        );
        expect(
          _within(
            missions,
            find.textContaining('설원용 다목적 탐지기 ×50', findRichText: true),
          ),
          findsNWidgets(2),
        );
      });

      testWidgets('a stage with a page opens it, one without does not link',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act46side'), size: size);

        expect(
          _box(tester, find.text('OS-EX-1')).target,
          StagesScreen.detailPath('act46side_ex01'),
        );
        expect(_box(tester, find.text('OS-EX-2')).target, isNull);
        expect(_box(tester, find.text('OS-ST-1')).target, isNull);

        await _tap(tester, find.text('OS-EX-1'));
        await pumpToolFrames(tester);
        expect(
          eventsTopLocation(tester),
          StagesScreen.detailPath('act46side_ex01'),
        );
      });

      testWidgets(
          'items and operators link to their pages when the snapshot '
          'has them', (tester) async {
        await pumpEvents(tester, location: eventPath('act46side'), size: size);

        final drops = _section('events.detail.drops');
        expect(
          _box(tester, _within(drops, find.text('당 팩'))).target,
          '/items/30023',
        );
        expect(
          _box(
            tester,
            _within(
              _section('events.detail.operators'),
              find.text('아스트젠 더 라이트체이서'),
            ),
          ).target,
          '/operators/char_1047_halo2',
        );
      });

      testWidgets(
          'without a snapshot it shows the pack\'s own names and no '
          'links', (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          lookup: EventsLookup.empty,
        );

        expect(tester.takeException(), isNull);
        final drops = _section('events.detail.drops');
        // Only the id is known of a material.
        expect(_box(tester, _within(drops, find.text('30023'))).target, isNull);
        expect(_box(tester, find.text('OS-EX-1')).target, isNull);
        final operator = _within(
          _section('events.detail.operators'),
          find.text('아스트젠 더 라이트체이서'),
        );
        expect(_box(tester, operator).target, isNull);
        expect(
          _within(
            _section('events.detail.currencies'),
            find.text('설원용 다목적 탐지기'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('a rerun links to the first run, which links back',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act13sre'), size: size);

        expect(find.text(_t('events.rerun')), findsOneWidget);
        expect(find.text(_t('events.detail.original')), findsOneWidget);
        expect(_link('act13side'), findsOneWidget);

        await _tap(tester, _link('act13side'));
        await tester.pumpAndSettle();

        expect(eventsTopLocation(tester), eventPath('act13side'));
        expect(find.text(_t('events.detail.rerunOf')), findsOneWidget);
        expect(_link('act13sre'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'says when the event went to Record Restoration and what '
          'its stars give', (tester) async {
        final retro = fixture.retros[fixture.event('act13side')!.retroId]!;
        await pumpEvents(tester, location: eventPath('act13side'), size: size);

        expect(find.text(_t('events.detail.record')), findsOneWidget);
        expect(
          find.text(
            _t('events.detail.record.since', {
              'name': retro.name,
              'date': formatEventDate(retro.startTime),
            }),
          ),
          findsOneWidget,
        );
        // Its stages are the record's: the note says so.
        expect(
          find.text(_t('events.detail.stages.fromRecord')),
          findsOneWidget,
        );
        expect(find.text(_t('events.detail.drops.noteRecord')), findsOneWidget);

        final trail = _section('events.detail.trail');
        expect(retro.trail, hasLength(5));
        for (final step in retro.trail) {
          expect(_within(trail, find.text('★ ${step.stars}')), findsOneWidget);
        }
        expect(_within(trail, find.byType(EventRewardChip)), findsNWidgets(5));
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          'says that the stages of a record open the pages of the '
          'rerun', (tester) async {
        final linked = fixture.event('act13side')!.drops.first.stageIds.first;
        await pumpEvents(
          tester,
          location: eventPath('act13side'),
          size: size,
          lookup: EventsLookup(stageIds: {linked}),
        );

        // Beside the stage tiles and beside the drops.
        expect(
          find.textContaining(_t('events.detail.stages.rerunPages')),
          findsNWidgets(2),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('leaves out a zone without stages and counts on without it',
          (tester) async {
        final events = eventsFixtureWith('act46side', (entry) {
          final zones = (entry['zones']! as List).cast<Map<String, Object?>>();
          zones[0]
            ..['name'] = '빈 구역'
            ..remove('stages');
          zones[1].remove('name');
          zones[2].remove('name');
        });
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: eventsFakePacks(events: events),
        );

        expect(find.text('빈 구역'), findsNothing);
        for (final index in [1, 2]) {
          expect(
            find.text(_t('events.detail.zone.unnamed', {'index': index})),
            findsOneWidget,
          );
        }
        expect(
          find.text(_t('events.detail.zone.unnamed', {'index': 3})),
          findsNothing,
        );
      });

      testWidgets('a stage without a code shows the end of its id',
          (tester) async {
        final events = eventsFixtureWith('act7d5', (entry) {
          final zones = (entry['zones']! as List).cast<Map<String, Object?>>();
          zones.first['stages'] = [
            ['act3autochess_m01', ''],
          ];
        });
        await pumpEvents(
          tester,
          location: eventPath('act7d5'),
          size: size,
          packs: eventsFakePacks(events: events),
        );

        expect(find.text('M01'), findsOneWidget);
      });

      testWidgets('a season of the Stronghold Protocol leads to its guide',
          (tester) async {
        final events = eventsFixtureWith('act7d5', (entry) {
          entry['id'] = autochessSampleInfo.id;
          (entry['zones']! as List).cast<Map<String, Object?>>().first
            ..['stages'] = [
              ['act2autochess_m02', ''],
            ];
        });
        final packs = eventsFakePacks(events: events);
        putAutochessSample(packs);
        await pumpEvents(
          tester,
          location: eventPath(autochessSampleInfo.id),
          size: size,
          packs: packs,
          otherTools: const [autochessTool],
        );

        expect(
          _box(tester, find.text('M02')).target,
          autochessMapPath(autochessSampleInfo.id, 'act2autochess_m02'),
        );
        await _tap(tester, find.byKey(const Key('event-autochess')));
        await tester.pump();
        expect(
          eventsTopLocation(tester),
          autochessSeasonPath(autochessSampleInfo.id),
        );
      });

      testWidgets('other events do not ask for the Stronghold Protocol',
          (tester) async {
        final packs = eventsFakePacks();
        putAutochessSample(packs);
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: packs,
          otherTools: const [autochessTool],
        );
        expect(find.byKey(const Key('event-autochess')), findsNothing);
        expect(
            packs.loads.where((load) => load.contains('autochess')), isEmpty);
      });

      testWidgets('a mode that stays has no end and no countdown',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act59sign'),
          size: size,
          packs: eventsFakePacks(
            events: eventsFixtureWith(
              'act59sign',
              (entry) => entry
                ..['end'] = eventsNoEnd
                ..['rewardEnd'] = eventsNoEnd + 1,
            ),
          ),
        );

        expect(find.byType(RdCountdownChip), findsNothing);
        expect(find.textContaining('2099'), findsNothing);
        expect(find.text(_t('events.detail.rewardEnd')), findsNothing);
        expect(find.text(_t('events.period.running')), findsOneWidget);
        expect(
          find.text(
            _t('events.detail.period.permanent', {
              'date': formatEventDateTime(
                fixture.event('act59sign')!.startTime,
              ),
            }),
          ),
          findsOneWidget,
        );
      });

      testWidgets('an upcoming mode that stays has no end either',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act53side'),
          size: size,
          packs: eventsFakePacks(
            events: eventsFixtureWith(
              'act53side',
              (entry) => entry['end'] = eventsNoEnd,
            ),
          ),
        );

        expect(find.textContaining('2099'), findsNothing);
        expect(
          find.text(
            _t('events.detail.period.permanent', {
              'date': formatEventDateTime(
                fixture.upcomingEvent('act53side')!.sourceStartTime,
              ),
            }),
          ),
          findsOneWidget,
        );
      });

      testWidgets('an upcoming event has no page when the user left them out',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act53side'),
          size: size,
          includeUnreleased: false,
        );

        expect(find.text(_t('events.detail.missing.title')), findsOneWidget);
        expect(find.byType(UnreleasedBadge), findsNothing);
      });

      testWidgets('says when the stages are those of the rerun',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act17d0'), size: size);

        expect(find.text(_t('events.detail.stages.fromRerun')), findsOneWidget);
        expect(find.text('OD-EX-1'), findsOneWidget);
      });

      testWidgets('an outfit leads to the outfits of its operator',
          (tester) async {
        Widget chip({required bool isOutfit}) => EventOperatorChip(
              operatorId: 'char_128_plosis',
              name: '프틸롭시스',
              i18n: const NexusI18n(RegionCode.kr),
              isOutfit: isOutfit,
              linked: true,
            );
        Future<List<String?>> targets(List<NexusTool> tools) async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [nexusToolsProvider.overrideWithValue(tools)],
              child: MaterialApp(
                home: Material(
                  child: Column(
                    children: [chip(isOutfit: true), chip(isOutfit: false)],
                  ),
                ),
              ),
            ),
          );
          return [
            for (final box in tester.widgetList<EventLinkBox>(
              find.byType(EventLinkBox),
            ))
              box.target,
          ];
        }

        const operator = '/operators/char_128_plosis';
        expect(
          await targets(const [skinsTool]),
          [skinsOperatorPath('char_128_plosis'), operator],
        );
        expect(await targets(const []), [operator, operator]);
      });

      testWidgets('a rare drop is marked', (tester) async {
        await pumpEvents(tester, location: eventPath('act3mainss'), size: size);

        final drops = _section('events.detail.drops');
        expect(_within(drops, find.byType(EventItemChip)), findsNWidgets(2));
        expect(
          _within(drops, find.text(_t('stages.drop.SPECIAL'))),
          findsOneWidget,
        );
        // The unlock text of the game, without its colour markup.
        expect(find.text('3-8 클리어 후 진행 가능'), findsOneWidget);
      });

      testWidgets('an only zone without a name gets no heading',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act7d5'), size: size);

        expect(find.text('SA-1'), findsOneWidget);
        expect(
          find.text(_t('events.detail.zone.unnamed', {'index': 1})),
          findsNothing,
        );
        // An outfit, not an operator.
        expect(
          find.text(_t('events.reward.outfit', {'name': '프틸롭시스'})),
          findsOneWidget,
        );
        // No missions, no deadline after the end: neither is shown.
        expect(find.text(_t('events.detail.missions')), findsNothing);
        expect(find.text(_t('events.detail.rewardEnd')), findsNothing);
      });

      testWidgets('a sign-in sums up what it gives', (tester) async {
        await pumpEvents(tester, location: eventPath('act59sign'), size: size);

        final signIn = _section('events.detail.signIn');
        expect(
          _within(
            signIn,
            find.text(_t('events.detail.signIn.days', {'count': 10})),
          ),
          findsOneWidget,
        );
        expect(
          _within(
            signIn,
            find.text(_t('events.detail.signIn.orundum', {'count': 600})),
          ),
          findsOneWidget,
        );
        expect(
          _within(signIn, find.byType(EventRewardChip)),
          findsNWidgets(18),
        );
        expect(find.text('GALLUS²'), findsWidgets);
        expect(find.text(_t('events.detail.stages')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a running event counts down to its end', (tester) async {
        await pumpEvents(tester, location: eventPath('act4signvs'), size: size);

        expect(find.byType(RdCountdownChip), findsOneWidget);
        expect(
          find.textContaining(_t('events.status.endsIn')),
          findsOneWidget,
        );
      });

      testWidgets('an event just over says its rewards can still be claimed',
          (tester) async {
        final event = fixture.event('act46side')!;
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          nowSeconds: event.endTime + 3600,
        );

        expect(find.byType(RdCountdownChip), findsNothing);
        expect(find.text(_t('events.status.claimable')), findsOneWidget);
      });

      testWidgets('an event long over has no status', (tester) async {
        await pumpEvents(tester, location: eventPath('act46side'), size: size);

        expect(find.byType(RdCountdownChip), findsNothing);
        expect(find.text(_t('events.status.claimable')), findsNothing);
      });

      testWidgets('shows a few missions until asked for all', (tester) async {
        final missions = EventMissionsData(
          missions: {
            'act46side': [
              for (var index = 1; index <= 11; index++)
                EventMission(
                  description: '임무 $index',
                  rewards: const [
                    EventReward(
                      type: 'ACTIVITY_ITEM',
                      id: 'act46side_token_detector',
                      count: 10,
                    ),
                  ],
                ),
            ],
          },
        );
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: eventsFakePacks(missions: missions),
        );

        expect(find.text('임무 8'), findsOneWidget);
        expect(find.text('임무 9'), findsNothing);

        await _tap(
          tester,
          find.text(_t('events.detail.missions.all', {'count': 11})),
        );
        await tester.pumpAndSettle();
        expect(find.text('임무 11'), findsOneWidget);

        await _tap(tester, find.text(_t('events.detail.missions.less')));
        await tester.pumpAndSettle();
        expect(find.text('임무 9'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('missions that cannot be loaded leave the rest of the page',
          (tester) async {
        final packs = FakePackService()
          ..put(RegionCode.kr, eventsPack, eventsFixtureData())
          ..put(RegionCode.kr, skinsPack, SkinsData());
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: packs,
        );

        final missions = _section('events.detail.missions');
        expect(
          _within(missions, find.text(_t('kit.pack.notPublished'))),
          findsOneWidget,
        );
        expect(find.text('OS-EX-1'), findsOneWidget);

        packs.put(
          RegionCode.kr,
          eventsMissionsPack,
          eventMissionsFixtureData(),
        );
        await _tap(tester, _within(missions, find.text(_t('kit.retry'))));
        await tester.pumpAndSettle();

        expect(find.text('OS-1 클리어'), findsOneWidget);
        expect(find.text(_t('kit.pack.notPublished')), findsNothing);
      });

      testWidgets('says so when the missions pack is older than the events',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: eventsFakePacks(missions: const EventMissionsData()),
        );

        expect(find.text(_t('events.detail.missions.none')), findsOneWidget);
      });

      testWidgets(
          'an upcoming event shows what its source tells, marked as '
          'such', (tester) async {
        final event = fixture.upcomingEvent('act53side')!;
        await pumpEvents(tester, location: eventPath('act53side'), size: size);

        expect(tester.takeException(), isNull);
        expect(find.text('直到大地变成一颗酸橙'), findsOneWidget);
        expect(
          tester.widget<UnreleasedBadge>(find.byType(UnreleasedBadge)).label,
          unreleasedLabel(eventsTestI18n, 'cn'),
        );
        expect(
          find.text(_t('events.upcoming.detail.note', {'source': 'CN'})),
          findsOneWidget,
        );
        expect(
          find.text(
            _t('events.upcoming.detail.sourcePeriod', {'source': 'CN'}),
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            formatEventDateTimeRange(
              event.sourceStartTime,
              event.sourceEndTime,
            ),
          ),
          findsOneWidget,
        );
        // The month is an estimate and says so.
        expect(
          find.text(
            _t('events.upcoming.estimate', {
              'month': formatEventMonth(
                eventsTestI18n,
                event.estimatedStartTime!,
              ),
            }),
          ),
          findsOneWidget,
        );
        expect(
          find.text(_t('events.upcoming.detail.hasStages')),
          findsOneWidget,
        );

        // The operator keeps its CN name and links to its page.
        expect(
          _box(tester, find.text('时隙')).target,
          '/operators/char_4236_tmslot',
        );
        // Nothing of the released page.
        expect(find.byType(EventSection), findsOneWidget);
      });

      testWidgets('an id the region does not have leads back to the list',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act99side'), size: size);

        expect(find.text(_t('events.detail.missing.title')), findsOneWidget);

        await tester.tap(find.text(_t('events.detail.missing.action')));
        await tester.pumpAndSettle();
        expect(toolLocation(tester), eventsTool.path);
        expect(find.text(_t('events.released.title')), findsOneWidget);
      });

      testWidgets('explains a pack that cannot be loaded and retries',
          (tester) async {
        final packs = FakePackService();
        await pumpEvents(
          tester,
          location: eventPath('act46side'),
          size: size,
          packs: packs,
        );

        expect(find.byType(ToolFailureView), findsOneWidget);
        expect(find.text(_t('kit.pack.notPublished')), findsOneWidget);

        packs
          ..put(RegionCode.kr, eventsPack, eventsFixtureData())
          ..put(RegionCode.kr, eventsMissionsPack, eventMissionsFixtureData());
        await tester.tap(find.text(_t('kit.retry')));
        await tester.pumpAndSettle();

        expect(find.text('설산 강림 1101'), findsOneWidget);
        expect(find.text('OS-EX-1'), findsOneWidget);
      });

      testWidgets('opened by its address, back goes to the list',
          (tester) async {
        await pumpEvents(tester, location: eventPath('act46side'), size: size);

        await tester.tap(find.byTooltip(_t('kit.back')));
        await tester.pumpAndSettle();

        expect(toolLocation(tester), eventsTool.path);
        expect(find.text(_t('events.released.title')), findsOneWidget);
      });
    });
  }

  group('Links to other tools', () {
    final story = find.byKey(const Key('event-story'));
    final farm = find.byKey(const Key('event-farm'));
    FakePackService packs() => eventsFakePacks()
      ..put(
        RegionCode.kr,
        storiesPack,
        StoriesData(
          sets: const [
            StorySet(
              id: 'main_14',
              kind: StoryKind.main,
              episodes: [
                StoryEpisode(
                  script: 'obt/main/level_main_14-01_beg',
                  stageId: 'main_14-01',
                ),
              ],
            ),
            StorySet(id: 'act46side', kind: StoryKind.event),
          ],
        ),
      );
    const tools = [storiesTool, farmTool];

    for (final (id, set) in [
      ('act46side', 'act46side'),
      // A chapter has another id in the archive: its stages tell.
      ('act1mainss', 'main_14'),
    ]) {
      testWidgets('leads from $id to its story', (tester) async {
        await pumpEvents(
          tester,
          location: eventPath(id),
          packs: packs(),
          otherTools: tools,
        );
        await _tap(tester, story);
        await pumpToolFrames(tester);
        expect(eventsTopLocation(tester), storySetPath(set));
      });
    }

    testWidgets('an event without a story has no link', (tester) async {
      await pumpEvents(
        tester,
        location: eventPath('act4signvs'),
        packs: packs(),
        otherTools: tools,
      );
      expect(story, findsNothing);
      expect(farm, findsNothing);
    });

    testWidgets('leads to the farming planner while the event runs',
        (tester) async {
      final event = fixture.event('act46side')!;
      await pumpEvents(
        tester,
        location: eventPath(event.id),
        nowSeconds: event.startTime,
        otherTools: tools,
      );
      await _tap(tester, farm);
      await pumpToolFrames(tester);
      expect(eventsTopLocation(tester), Uri.parse(farmEventsPath).path);

      await tester.pumpWidget(const SizedBox());
      await pumpEvents(
        tester,
        location: eventPath(event.id),
        nowSeconds: event.endTime + 1,
        otherTools: tools,
      );
      expect(farm, findsNothing);
    });

    testWidgets('leads there from an upcoming event with drops',
        (tester) async {
      final upcoming =
          fixture.upcoming.firstWhere((event) => event.farmStages.isNotEmpty);
      await pumpEvents(
        tester,
        location: eventPath(upcoming.id),
        otherTools: tools,
      );
      await _tap(tester, farm);
      await pumpToolFrames(tester);
      expect(eventsTopLocation(tester), Uri.parse(farmEventsPath).path);
    });

    testWidgets('leads from an upcoming event to its story and its stages',
        (tester) async {
      final ahead = StagesAheadFixture.read();
      final packs = eventsFakePacks(
        events: EventsData(
          events: fixture.events,
          zoneNames: fixture.zoneNames,
          annihilations: fixture.annihilations,
          retros: fixture.retros,
          upcoming: ahead.upcoming,
        ),
      )
        ..put(
          RegionCode.kr,
          storiesPack,
          StoriesData(
            sets: const [
              StorySet(
                id: 'act56side',
                kind: StoryKind.event,
                unreleasedSource: 'cn',
              ),
            ],
          ),
        )
        ..put(
          RegionCode.kr,
          previewPack,
          ahead.data,
          shard: PreviewShard.stages,
        );
      await pumpEvents(
        tester,
        location: eventPath('act56side'),
        packs: packs,
        otherTools: tools,
      );
      final stages = find.byKey(const Key('event-upcoming-stages'));
      expect(
        [
          for (final tile in tester.widgetList<EventStageTile>(
            _within(stages, find.byType(EventStageTile)),
          ))
            tile.stage.code,
        ],
        // Not the Challenge Mode of DS-EX-1.
        ['DS-ST-1', 'DS-1', 'DS-EX-1'],
      );
      expect(
        _box(tester, find.text('DS-1')).target,
        StagesScreen.detailPath('act56side_01'),
      );
      expect(tester.takeException(), isNull);

      await _tap(tester, story);
      await pumpToolFrames(tester);
      expect(eventsTopLocation(tester), storySetPath('act56side'));

      // Stages of another event only.
      await tester.pumpWidget(const SizedBox());
      await pumpEvents(
        tester,
        location: eventPath('act54side'),
        packs: packs,
        otherTools: tools,
      );
      expect(story, findsNothing);
      expect(
        tester
            .widgetList<EventStageTile>(
              _within(stages, find.byType(EventStageTile)),
            )
            .map((tile) => tile.stage.code),
        ['SR-1'],
      );
    });

    testWidgets('are not there without the tools', (tester) async {
      await pumpEvents(
        tester,
        location: eventPath('act46side'),
        nowSeconds: fixture.event('act46side')!.startTime,
        packs: packs(),
      );
      expect(story, findsNothing);
      expect(farm, findsNothing);
    });
  });

  testWidgets('A pack this version cannot read is explained on the page',
      (tester) async {
    final packs = eventsFakePacks()
      ..fail(RegionCode.kr, 'events', PackUnavailableReason.formatMismatch);
    await pumpEvents(tester, location: eventPath('act46side'), packs: packs);

    expect(find.text(_t('kit.pack.formatMismatch')), findsOneWidget);
  });

  testWidgets('A wide window puts what the event gives beside its stages',
      (tester) async {
    await pumpEvents(tester, location: eventPath('act46side'));

    final stages = tester.getRect(_section('events.detail.stages'));
    final operators = tester.getRect(_section('events.detail.operators'));
    expect(operators.left, greaterThan(stages.right));
  });

  testWidgets('The picture is the map of the first battle past the tutorials',
      (tester) async {
    await pumpEvents(tester, location: eventPath('act46side'));

    final image = tester.widget<CachedImage>(
      _within(
        find.byType(EventArt),
        find.byWidgetPredicate(
          (widget) =>
              widget is CachedImage &&
              widget.kind == CachedImageKind.mapPreview,
        ),
      ),
    );
    // act46side_tr01 comes first.
    expect(image.id, 'act46side_07');
  });

  testWidgets('A phone puts what the event gives above its stages',
      (tester) async {
    await pumpEvents(
      tester,
      location: eventPath('act46side'),
      size: eventsPhone,
    );

    final stages = tester.getRect(_section('events.detail.stages'));
    final operators = tester.getRect(_section('events.detail.operators'));
    expect(operators.bottom, lessThanOrEqualTo(stages.top));
    expect(operators.left, stages.left);
  });
}
