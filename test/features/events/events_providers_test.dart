import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'events_test_support.dart';

void main() {
  Future<EventsLookup> lookupOf(RegionSnapshot? snapshot) {
    final container = ProviderContainer(
      overrides: [
        regionSnapshotOfProvider.overrideWith((ref, _) async => snapshot),
      ],
    );
    addTearDown(container.dispose);
    return container.read(eventsLookupOfProvider(RegionCode.kr).future);
  }

  StageSummary stage(String id, int apCost) => StageSummary(
        stageId: id,
        code: id,
        name: '',
        zoneId: '',
        stageType: 'ACTIVITY',
        difficulty: 'NORMAL',
        diffGroup: 'NONE',
        apCost: apCost,
      );

  test('the lookup has what the snapshot says of stages and operators',
      () async {
    final lookup = await lookupOf(
      eventsTestSnapshot(
        // The tables have -1 for a few stages of the first events.
        stages: [stage('act46side_s01', 15), stage('a003_f01', -1)],
        operators: [
          eventsTestOperator('char_1', '하나'),
          eventsTestOperator('char_2', '둘', unreleasedSource: 'cn'),
        ],
      ),
    );
    expect(lookup.stageCosts, {'act46side_s01': 15, 'a003_f01': -1});
    expect(lookup.stageIds, {'act46side_s01', 'a003_f01'});
    expect(lookup.operators, {
      'char_1': (name: '하나', unreleasedSource: null),
      'char_2': (name: '둘', unreleasedSource: 'cn'),
    });
  });

  test('the lookup is empty while the region has no data', () async {
    final lookup = await lookupOf(null);
    expect(lookup.stageCosts, isEmpty);
    expect(lookup.stageIds, isEmpty);
  });
}
