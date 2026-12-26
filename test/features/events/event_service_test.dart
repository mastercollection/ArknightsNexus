import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/event_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'events_test_support.dart';

void main() {
  group('EventService', () {
    test('loads the events of a region from the events pack', () async {
      final packs = eventsFakePacks();
      final service = EventService(packs);

      final data = await service.load(RegionCode.kr);

      expect(data.events, hasLength(15));
      expect(data.upcoming, hasLength(2));
      expect(packs.loads, ['kr|events|']);
    });

    test('loads missions from their own pack, only when asked', () async {
      final packs = eventsFakePacks();
      final service = EventService(packs);

      final missions = await service.missionsOf(RegionCode.kr, 'act46side');

      expect(missions, hasLength(3));
      expect(missions.first.description, 'OS-1 클리어');
      expect(packs.loads, ['kr|events_missions|']);
      expect(await service.missionsOf(RegionCode.kr, 'act19mini'), isEmpty);
      expect(await service.missionsOf(RegionCode.kr, 'no_such'), isEmpty);
    });

    test('finds an event by id and has none for an unknown id', () async {
      final service = EventService(eventsFakePacks());

      expect(
        (await service.event(RegionCode.kr, 'act13sre'))?.name,
        '니어 라이트 (재개방)',
      );
      expect(await service.event(RegionCode.kr, 'act99side'), isNull);
    });

    test('lists the events running at a moment', () async {
      final service = EventService(eventsFakePacks());

      final open = await service.openEvents(
        RegionCode.kr,
        now: eventsTestNow(),
      );
      expect([for (final event in open) event.id], ['act4signvs']);

      // Between two events nothing runs.
      final none = await service.openEvents(
        RegionCode.kr,
        now: EventService.dateTimeOf(1780000000),
      );
      expect(none, isEmpty);
    });

    test('lists a mode that stays only when asked for', () async {
      final service = EventService(
        eventsFakePacks(
          events: eventsFixtureWith(
            'act59sign',
            (entry) => entry['end'] = eventsNoEnd,
          ),
        ),
      );

      Future<List<String>> open({required bool includePermanent}) async => [
            for (final event in await service.openEvents(
              RegionCode.kr,
              now: eventsTestNow(),
              includePermanent: includePermanent,
            ))
              event.id,
          ];
      expect(await open(includePermanent: false), ['act4signvs']);
      expect(
        await open(includePermanent: true),
        ['act4signvs', 'act59sign'],
      );
    });

    test('names the event of a stage zone', () async {
      final service = EventService(eventsFakePacks());

      expect(
        (await service.eventOfZone(RegionCode.kr, 'act46side_zone2'))?.id,
        'act46side',
      );
      expect(await service.eventOfZone(RegionCode.kr, 'main_0'), isNull);
      expect(
        await service.zoneTitle(RegionCode.kr, 'act46side_zone2'),
        isNotNull,
      );
      expect(await service.zoneTitle(RegionCode.kr, 'no_such_zone'), isNull);
    });

    test('passes on why a pack could not be loaded', () async {
      final packs = eventsFakePacks()
        ..fail(RegionCode.kr, 'events', PackUnavailableReason.formatMismatch);
      final service = EventService(packs);

      await expectLater(
        service.load(RegionCode.kr),
        throwsA(
          isA<PackUnavailableFailure>()
              .having((e) => e.packId, 'packId', 'events')
              .having(
                (e) => e.reason,
                'reason',
                PackUnavailableReason.formatMismatch,
              ),
        ),
      );
      // A region nothing was published for.
      await expectLater(
        service.load(RegionCode.jp),
        throwsA(isA<PackUnavailableFailure>()),
      );
    });

    test('converts between the pack\'s seconds and a time', () {
      final time = DateTime(2026, 4, 14, 11, 30, 15, 900);
      final seconds = EventService.epochSecondsOf(time);

      expect(seconds, time.millisecondsSinceEpoch ~/ 1000);
      expect(
        EventService.dateTimeOf(seconds),
        DateTime(2026, 4, 14, 11, 30, 15),
      );
    });

    test('its provider reads the app\'s pack service', () async {
      final packs = eventsFakePacks();
      final container = ProviderContainer(
        overrides: [packServiceProvider.overrideWithValue(packs)],
      );
      addTearDown(container.dispose);

      final data = await container.read(eventServiceProvider).load(
            RegionCode.kr,
          );

      expect(data.event('act46side')?.name, '설산 강림 1101');
    });
  });
}
