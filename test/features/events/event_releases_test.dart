import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/event_releases.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/events/events_fixture.dart';
import 'events_test_support.dart';

const _day = 24 * 60 * 60;

void main() {
  final event = eventsFixtureData().event('act46side')!;
  final start = event.startTime;
  final end = event.endTime;

  group('released modules', () {
    test('have a date, an operator of the region and are no first badge', () {
      final modules = releasedModulesOf([
        eventsTestOperator(
          'char_4051_akkord',
          '아코르트',
          modules: [
            eventsTestModule(
              'uniequip_001_akkord',
              '아코르트의 배지',
              typeIcon: 'original',
              releaseTime: start,
            ),
            eventsTestModule(
              'uniequip_002_akkord',
              '이동식 오르골',
              typeIcon: 'bla-x',
              releaseTime: start,
            ),
          ],
        ),
        eventsTestOperator(
          'char_4025_aprot2',
          '샬렘',
          modules: [
            eventsTestModule(
              'uniequip_001_aprot2',
              '샬렘의 배지',
              typeIcon: 'Original',
              releaseTime: start,
            ),
            // As every module is while the snapshot has no dates.
            eventsTestModule(
              'uniequip_002_aprot2',
              '티켓 보관첩',
              typeIcon: 'ast-x',
            ),
          ],
        ),
        // Not out in KR: the date is the one of CN.
        eventsTestOperator(
          'char_4236_renatu',
          '',
          unreleasedSource: 'cn',
          modules: [
            eventsTestModule(
              'uniequip_002_renatu',
              '',
              typeIcon: 'hex-x',
              releaseTime: start,
            ),
          ],
        ),
      ]);
      expect(
        [
          for (final entry in modules)
            (entry.operatorId, entry.module.uniEquipId),
        ],
        [('char_4051_akkord', 'uniequip_002_akkord')],
      );
    });
  });

  group('the releases of an event', () {
    ReleasedModule module(String operatorId, int at) => ReleasedModule(
          operatorId: operatorId,
          module: eventsTestModule('m_$operatorId', '', typeIcon: 'ast-x'),
          releasedAt: at,
        );

    test('are those from its first to its last second, by operator', () {
      final groups = eventReleases(
        event,
        modules: [
          module('char_late', end),
          module('char_1019_siege2', start),
          module('char_before', start - 1),
          module('char_after', end + 1),
        ],
        outfits: [
          eventsTestOutfit(
            'char_127_estell@epoque#50',
            '화관의 왈츠',
            releasedAt: 1776538800,
          ),
          eventsTestOutfit(
            'char_1019_siege2@epoque#50',
            '영광의 길',
            releasedAt: 1776132000,
          ),
        ],
      );
      expect(
        [
          for (final group in groups)
            (group.operatorId, group.modules.length, group.outfits.length),
        ],
        [
          ('char_1019_siege2', 1, 1),
          ('char_127_estell', 0, 1),
          ('char_late', 1, 0),
        ],
      );
    });

    test('leave out an outfit the region does not have yet', () {
      expect(
        eventReleases(
          event,
          outfits: [
            eventsTestOutfit(
              'char_1@a#1',
              '',
              releasedAt: start,
              unreleasedSource: 'cn',
            ),
          ],
        ),
        isEmpty,
      );
    });

    EventEntry changed(void Function(Map<String, Object?>) change) =>
        eventsFixtureWith('act46side', change).event('act46side')!;
    final modules = [module('char_1', start)];

    test('need an event that is no rerun', () {
      expect(eventReleases(event, modules: modules), hasLength(1));
      expect(
        eventReleases(changed((e) => e['rerun'] = true), modules: modules),
        isEmpty,
      );
    });

    test('need an event with stages', () {
      expect(
        eventReleases(changed((e) => e.remove('zones')), modules: modules),
        isEmpty,
      );
    });

    test('need an event of at most 120 days', () {
      EventEntry lasting(int seconds) =>
          changed((e) => e['end'] = start + seconds);
      expect(eventListsReleases(lasting(120 * _day)), isTrue);
      expect(eventListsReleases(lasting(120 * _day + 1)), isFalse);
      expect(
        eventReleases(lasting(120 * _day + 1), modules: modules),
        isEmpty,
      );
    });
  });
}
