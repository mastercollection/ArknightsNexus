import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/event_enemies.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';
import 'events_test_support.dart';

void main() {
  final roster = EventsRosterFixture.load();
  final event = eventsFixtureData().event('act46side')!;

  EventEnemyRoster build({
    EventEntry? of,
    Map<String, LevelIndexEntry>? levels,
    List<EnemyEntry>? enemies,
  }) =>
      eventEnemyRoster(
        event: of ?? event,
        levelIds: eventLevelIds(of ?? event, roster.stages),
        levels: levels ?? roster.levels.levels,
        enemies: enemies ?? roster.enemies,
      );

  test('the levels are those of the stages the event lists', () {
    expect(eventLevelIds(event, roster.stages), {
      'act46side_tr01': 'Activities/act46side/level_act46side_tr01',
      'act46side_07': 'Activities/act46side/level_act46side_07',
      'act46side_ex01': 'Activities/act46side/level_act46side_ex01',
      'act46side_ex02': 'Activities/act46side/level_act46side_ex02',
      'act46side_s01': 'Activities/act46side/level_act46side_sub-1-1',
      'act46side_s02': 'Activities/act46side/level_act46side_sub-1-2',
    });
  });

  test('counts the stages of each enemy, elites first, then by stages', () {
    final built = build();
    expect(
      [
        for (final entry in built.enemies)
          (entry.enemy.enemyId, entry.stageCount),
      ],
      [
        ('enemy_10142_xdturt_2', 3),
        ('enemy_10144_xdelk_2', 2),
        ('enemy_10145_xdrock_2', 2),
        ('enemy_1385_winbom', 1),
        ('enemy_10142_xdturt', 1),
        ('enemy_10143_xdmush', 1),
        ('enemy_10143_xdmush_2', 1),
        ('enemy_10138_xdsnow_2', 4),
        ('enemy_10139_xdseal_2', 3),
        ('enemy_10141_xdpeng_2', 3),
        ('enemy_1383_windog', 1),
        ('enemy_10138_xdsnow', 1),
        ('enemy_10139_xdseal', 1),
        ('enemy_10140_xdbird_2', 1),
      ],
    );
    expect(built.missingStages, 0);
    expect(built.variantCount, 0);
  });

  test('a boss comes before the elites', () {
    final built = build(
      enemies: [
        for (final enemy in roster.enemies)
          enemy.enemyId == 'enemy_1383_windog'
              ? EnemyEntry(
                  enemyId: enemy.enemyId,
                  name: enemy.name,
                  levelType: 'BOSS',
                )
              : enemy,
      ],
    );
    expect(built.enemies.first.enemy.enemyId, 'enemy_1383_windog');
  });

  test('a stage whose level the index lacks is skipped and counted', () {
    final built = build(
      levels: {...roster.levels.levels}
        ..remove('activities/act46side/level_act46side_ex01'),
    );
    expect(built.missingStages, 1);
    expect(
      built.enemies
          .firstWhere((e) => e.enemy.enemyId == 'enemy_10138_xdsnow_2')
          .stageCount,
      3,
    );
  });

  test('without any level there is no enemy', () {
    final built = build(levels: const {});
    expect(built.isEmpty, isTrue);
    // Six battles; the story stage has no level to miss.
    expect(built.missingStages, 6);
  });

  test('an enemy the region has no entry of is counted, not listed', () {
    final built = build(
      enemies: [
        for (final enemy in roster.enemies)
          if (enemy.enemyId != 'enemy_1385_winbom') enemy,
      ],
    );
    expect(built.enemies, hasLength(13));
    expect(built.variantCount, 1);
  });
}
