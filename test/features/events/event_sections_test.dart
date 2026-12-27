import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/events/event_enemies_section.dart';
import 'package:arknight_nexus/features/events/event_releases_section.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/events/events_tool.dart';
import 'package:arknight_nexus/features/events/events_widgets.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/skins/skins_tool.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';
import '../../support/tool_test_support.dart';
import 'events_test_support.dart';

String _t(String key, [Map<String, Object?> params = const {}]) =>
    eventsTestI18n.t(key, params);

Finder _in<T>(Finder matching) =>
    find.descendant(of: find.byType(T), matching: matching);

EventLinkBox _box(WidgetTester tester, Finder of) =>
    tester.widget<EventLinkBox>(
      find.ancestor(of: of, matching: find.byType(EventLinkBox)).first,
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

final _tools = [
  fakeTool(enemiesTool.id),
  fakeTool(skinsTool.id),
  fakeTool(modulesTool.id),
];

void main() {
  final roster = EventsRosterFixture.load();
  final snapshot = eventsTestSnapshot(
    stages: roster.stages,
    enemies: roster.enemies,
  );
  final page = eventPath('act46side');

  for (final (label, size) in [
    ('a phone', eventsPhone),
    ('a desktop', eventsDesktop),
  ]) {
    group('The enemies of an event on $label', () {
      testWidgets('have their number of stages and open the codex',
          (tester) async {
        final packs = eventsFakePacks(levels: roster.levels);
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: snapshot,
          packs: packs,
          otherTools: _tools,
        );
        expect(tester.takeException(), isNull);
        expect(_in<EventEnemiesSection>(find.text('14')), findsOneWidget);
        expect(
          _in<EventEnemiesSection>(
            find.text(_t('events.detail.enemies.stages', {'count': 4})),
          ),
          findsOneWidget,
        );
        expect(
          _box(tester, find.text('눈의 악동')).target,
          enemyPath('enemy_10138_xdsnow_2'),
        );
        for (final enemy in roster.enemies) {
          final name = tester.renderObject<RenderParagraph>(
            _in<EventEnemiesSection>(find.text(enemy.name)),
          );
          expect(name.didExceedMaxLines, isFalse, reason: enemy.name);
        }
        // Only the shard the event's levels are in.
        expect(
          packs.loads.where((load) => load.contains('level_index')).toSet(),
          {'kr|level_index|activities'},
        );
        await _tap(tester, find.text('눈의 악동'));
        expect(eventsTopLocation(tester), enemyPath('enemy_10138_xdsnow_2'));
      });

      testWidgets('do not link without the codex', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: snapshot,
          packs: eventsFakePacks(levels: roster.levels),
        );
        expect(_box(tester, find.text('눈의 악동')).target, isNull);
      });

      testWidgets('of Adverse Environment stages are included, with a note',
          (tester) async {
        const level = 'obt/main/level_tough_ex01';
        Future<void> open(List<StageSummary> stages) => pumpEvents(
              tester,
              location: page,
              size: size,
              snapshot: eventsTestSnapshot(
                stages: stages,
                enemies: [
                  ...roster.enemies,
                  const EnemyEntry(
                    enemyId: 'enemy_1424_lrboom_2',
                    name: '악성 분진 원석충 α',
                    levelType: 'NORMAL',
                  ),
                ],
              ),
              packs: eventsFakePacks(levels: roster.levels)
                ..put(
                  RegionCode.kr,
                  levelIndexPack,
                  const LevelIndexShard(
                    levels: {
                      level: LevelIndexEntry(
                        levelId: level,
                        enemies: [
                          LevelIndexEnemy(
                            enemyId: 'enemy_1424_lrboom_2',
                            fixedCount: 1,
                          ),
                        ],
                      ),
                    },
                  ),
                  shard: 'obt_main',
                ),
            );
        final note = find.textContaining(_t('events.detail.enemies.adverse'));

        await open(roster.stages);
        expect(find.text('악성 분진 원석충 α'), findsNothing);
        expect(note, findsNothing);

        await tester.pumpWidget(const SizedBox());
        await open([
          ...roster.stages,
          const StageSummary(
            stageId: 'tough_ex01',
            code: 'OS-EX-1',
            name: '',
            zoneId: 'act46side_zone2',
            stageType: 'MAIN',
            difficulty: 'NORMAL',
            diffGroup: 'TOUGH',
            levelId: 'Obt/Main/level_tough_ex01',
            apCost: 0,
          ),
        ]);
        expect(find.text('악성 분진 원석충 α'), findsOneWidget);
        expect(note, findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('are left out when no level is in the index', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: snapshot,
          packs: eventsFakePacks(levels: const LevelIndexShard()),
        );
        expect(find.byType(EventEnemiesSection), findsNothing);
        expect(find.byType(ToolFailureView), findsNothing);
      });

      testWidgets('say why they cannot be shown, and load on a retry',
          (tester) async {
        final packs = eventsFakePacks();
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: snapshot,
          packs: packs,
        );
        expect(
          _in<EventEnemiesSection>(find.text(_t('kit.pack.notPublished'))),
          findsOneWidget,
        );
        // The rest of the page is there.
        expect(find.text('OS-EX-1'), findsOneWidget);

        packs.putLevels(roster.levels);
        await _tap(
          tester,
          _in<EventEnemiesSection>(find.text(_t('kit.retry'))),
        );
        expect(find.text('눈의 악동'), findsOneWidget);
      });

      testWidgets('show 24 until asked for all', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: _crowd(30),
          packs: eventsFakePacks(levels: _crowdLevels(30)),
        );
        expect(find.text('적 24'), findsOneWidget);
        expect(find.text('적 25'), findsNothing);
        await _tap(
          tester,
          find.text(_t('events.detail.missions.all', {'count': 30})),
        );
        expect(find.text('적 30'), findsOneWidget);
        await _tap(
          tester,
          _in<EventEnemiesSection>(
            find.text(_t('events.detail.missions.less')),
          ),
        );
        expect(find.text('적 25'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('add 200 at a time when there are more', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: _crowd(250),
          packs: eventsFakePacks(levels: _crowdLevels(250)),
        );
        final more =
            find.text(_t('events.detail.enemies.more', {'count': 200}));
        final all = find.text(_t('events.detail.missions.all', {'count': 250}));
        expect(find.text('적 24'), findsOneWidget);
        expect(find.text('적 25'), findsNothing);
        expect(all, findsNothing);
        await _tap(tester, more);
        expect(find.text('적 224'), findsOneWidget);
        expect(find.text('적 225'), findsNothing);
        expect(more, findsNothing);
        await _tap(tester, all);
        expect(find.text('적 250'), findsOneWidget);
        expect(all, findsNothing);
        await _tap(
          tester,
          _in<EventEnemiesSection>(
            find.text(_t('events.detail.missions.less')),
          ),
        );
        expect(find.text('적 24'), findsOneWidget);
        expect(find.text('적 25'), findsNothing);
        expect(more, findsOneWidget);
      });
    });

    group('What came out with an event on $label', () {
      final start = 1776132000;
      final released = eventsTestSnapshot(
        operators: [
          eventsTestOperator(
            'char_1019_siege2',
            '비나 빅토리아',
            modules: [
              eventsTestModule(
                'uniequip_003_siege2',
                "질서의 성'구'",
                typeIcon: 'aft-y',
                releaseTime: start,
              ),
            ],
          ),
        ],
      );
      final outfits = [
        eventsTestOutfit(
          'char_1019_siege2@epoque#50',
          '영광의 길',
          releasedAt: start,
        ),
      ];
      const lookup = EventsLookup(
        operators: {
          'char_1019_siege2': (name: '비나 빅토리아', unreleasedSource: null),
        },
      );

      testWidgets('is listed by operator under the period', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: released,
          lookup: lookup,
          packs: eventsFakePacks(outfits: outfits),
        );
        expect(tester.takeException(), isNull);
        expect(
          _in<EventReleasesSection>(find.text(_t('events.detail.releases'))),
          findsOneWidget,
        );
        expect(
          _box(
            tester,
            _in<EventReleasesSection>(find.text('비나 빅토리아')),
          ).target,
          '/operators/char_1019_siege2',
        );
        expect(find.text('AFT-Y'), findsOneWidget);
        expect(find.text("질서의 성'구'"), findsOneWidget);
        expect(find.text('영광의 길'), findsOneWidget);
      });

      testWidgets('has the outfits alone while modules have no dates',
          (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          lookup: lookup,
          snapshot: eventsTestSnapshot(
            operators: [
              eventsTestOperator(
                'char_1019_siege2',
                '비나 빅토리아',
                modules: [
                  eventsTestModule('m', "질서의 성'구'", typeIcon: 'aft-y'),
                ],
              ),
            ],
          ),
          packs: eventsFakePacks(outfits: outfits),
        );
        expect(find.text('영광의 길'), findsOneWidget);
        expect(find.text("질서의 성'구'"), findsNothing);
      });

      testWidgets('is left out when nothing did', (tester) async {
        await pumpEvents(tester, location: page, size: size);
        expect(find.byType(EventReleasesSection), findsNothing);
      });

      testWidgets('is left out for a rerun, whose page loads no outfits',
          (tester) async {
        final packs = eventsFakePacks(
          outfits: [
            eventsTestOutfit(
              'char_1019_siege2@epoque#50',
              '영광의 길',
              releasedAt: eventsFixtureData().event('act13sre')!.startTime,
            ),
          ],
        );
        await pumpEvents(
          tester,
          location: eventPath('act13sre'),
          size: size,
          packs: packs,
        );
        expect(find.byType(EventReleasesSection), findsNothing);
        expect(packs.loads, isNot(contains('kr|skins|')));
      });

      testWidgets('keeps the modules when the outfits cannot be loaded',
          (tester) async {
        final packs = eventsFakePacks()
          ..fail(RegionCode.kr, skinsPack.id, PackUnavailableReason.network);
        await pumpEvents(
          tester,
          location: page,
          size: size,
          snapshot: released,
          lookup: lookup,
          packs: packs,
        );
        expect(find.text("질서의 성'구'"), findsOneWidget);
        expect(
          _in<EventReleasesSection>(find.byType(ToolFailureView)),
          findsOneWidget,
        );
      });

      testWidgets('shows six operators until asked for all', (tester) async {
        await pumpEvents(
          tester,
          location: page,
          size: size,
          packs: eventsFakePacks(
            outfits: [
              for (var index = 1; index <= 8; index++)
                eventsTestOutfit(
                  'char_$index@epoque#50',
                  '컬렉션 $index',
                  releasedAt: start,
                ),
            ],
          ),
        );
        expect(find.text('컬렉션 6'), findsOneWidget);
        expect(find.text('컬렉션 7'), findsNothing);
        await _tap(
          tester,
          find.text(_t('events.detail.releases.all', {'count': 8})),
        );
        expect(find.text('컬렉션 8'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });

    group('The sanity of a stage on $label', () {
      const costs = EventsLookup(
        stageCosts: {'act13side_08': 18, 'act13side_ex01': 10},
      );
      Finder tile(String code) => find.ancestor(
            of: find.text(code),
            matching: find.byType(EventStageTile),
          );

      testWidgets('is the record\'s on the page that lists the record',
          (tester) async {
        final events = eventsFixtureWithCosts({'act13side_08': 12});
        await pumpEvents(
          tester,
          location: eventPath('act13side'),
          size: size,
          lookup: costs,
          packs: eventsFakePacks(events: events),
        );
        expect(
          find.descendant(
            of: tile('NL-8').first,
            matching: find.text(_t('stages.ap', {'ap': 12})),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(_t('events.detail.stages.cost.record')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('is the event\'s, with a word on it, without those costs',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act13side'),
          size: size,
          lookup: costs,
          packs: eventsFakePacks(events: eventsFixtureWithCosts(const {})),
        );
        expect(
          find.descendant(
            of: tile('NL-8').first,
            matching: find.text(_t('stages.ap', {'ap': 18})),
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining(_t('events.detail.stages.cost.eventOnly')),
          findsOneWidget,
        );
      });

      testWidgets('is the event\'s on the page of a run, which names others',
          (tester) async {
        await pumpEvents(
          tester,
          location: eventPath('act13sre'),
          size: size,
          lookup: costs,
          packs: eventsFakePacks(
            events: eventsFixtureWithCosts({'act13side_08': 12}),
          ),
        );
        expect(find.text(_t('stages.ap', {'ap': 18})), findsOneWidget);
        expect(
          find.textContaining(
            _t('events.detail.stages.cost.differs', {'stages': 'NL-8 12'}),
          ),
          findsOneWidget,
        );
      });
    });
  }
}

/// Snapshot and level index of `act46side` with [count] enemies in OS-7.
RegionSnapshot _crowd(int count) => eventsTestSnapshot(
      stages: EventsRosterFixture.load().stages,
      enemies: [
        for (var index = 1; index <= count; index++)
          EnemyEntry(
            enemyId: 'enemy_$index',
            name: '적 $index',
            levelType: 'NORMAL',
            sortId: index,
          ),
      ],
    );

LevelIndexShard _crowdLevels(int count) {
  const level = 'activities/act46side/level_act46side_07';
  return LevelIndexShard(
    levels: {
      level: LevelIndexEntry(
        levelId: level,
        enemies: [
          for (var index = 1; index <= count; index++)
            LevelIndexEnemy(enemyId: 'enemy_$index', fixedCount: 1),
        ],
      ),
    },
  );
}
