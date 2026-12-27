import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter_test/flutter_test.dart';

import '../search_test_support.dart';

const _kr = NexusI18n(RegionCode.kr);

void main() {
  group('stages', () {
    test('by code: the stage, its variant after it, then longer codes',
        () async {
      final found = await searchHits(searchContainer(), 'stages', '1-1');
      expect(hitIds(found), ['main_01-01', 'main_01-10', 'main_01-12']);
      final seven = await searchHits(searchContainer(), 'stages', '1-7');
      expect(hitIds(seven), ['main_01-07', 'main_01-07#f#']);
      expect(seven[0].label, '');
      expect(seven[1].label, _kr.t('stages.difficulty.challenge'));
      expect(seven[0].code, '1-7');
      expect(seven[0].subtitle, '에피소드 1 암흑 시대·하');
    });

    test('full-width digits work, story copies are left out', () async {
      final found = await searchHits(searchContainer(), 'stages', '１０－１７');
      expect(hitIds(found), ['main_10-15', 'tough_10-15']);
      expect(found[1].label, _kr.t('stages.difficulty.tough'));
    });

    test('by name, by zone, and code with name', () async {
      expect(
        hitIds(await searchHits(searchContainer(), 'stages', '폭군')),
        ['main_01-07', 'main_01-07#f#'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'stages', '섀터')),
        ['main_10-15', 'tough_10-15'],
      );
      expect(
        hitIds(await searchHits(searchContainer(), 'stages', '1-7 폭군')).first,
        'main_01-07',
      );
    });

    test('the versions of a boss stage are told apart', () async {
      final found = await searchHits(searchContainer(), 'stages', 'TN-1');
      expect(found, hasLength(3));
      expect(found.map((hit) => hit.subtitle).toSet(), hasLength(3));
    });

    test('a code without its hyphen is another text', () async {
      expect(await searchHits(searchContainer(), 'stages', '1017'), isEmpty);
    });

    test('a nameless zone takes its name from the events', () async {
      expect(
        (await searchHits(searchContainer(), 'stages', 'LT-8')).single.subtitle,
        '',
      );
      final named = searchContainer(
        overrides: [
          eventsDataOfProvider.overrideWith(
            (ref, _) async => EventsData(
              events: const [],
              zoneNames: const {'tower_n_04': '어느 탑'},
            ),
          ),
        ],
      );
      expect(
        (await searchHits(named, 'stages', 'LT-8')).single.subtitle,
        '어느 탑',
      );
      // The name its row shows finds it as well.
      final byZone = await searchHits(named, 'stages', '어느');
      expect(hitIds(byZone), ['lt_04_08']);
      expect(byZone.single.subtitle, '어느 탑');
      expect(await searchHits(searchContainer(), 'stages', '어느'), isEmpty);
    });

    test('events that fail to load leave the stages usable', () async {
      final without = searchContainer(
        overrides: [
          eventsDataOfProvider.overrideWith(
            (ref, _) async => throw StateError('test'),
          ),
        ],
      );
      expect(hitIds(await searchHits(without, 'stages', 'LT-8')), ['lt_04_08']);
    });
  });
}
