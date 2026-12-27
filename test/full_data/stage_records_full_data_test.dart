/// Compares the stages of every downloaded region with their copies in the
/// permanent records (Record Restoration), for what the stage page takes as
/// given about them. Needs `retro_table.json` and `stage_table.json`
/// under `build/gamedata/<region>/gamedata/excel`.
/// Skipped by default; run with `flutter test --tags full-data
/// --run-skipped`. Regions without the tables pass without checking anything.
@Tags(['full-data'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final region in RegionCode.values) {
    final dir = 'build/gamedata/${region.value}/gamedata/excel';
    test('${region.value}: a record with a cost of its own gives 10 for each',
        () {
      final files = {
        for (final name in ['retro_table', 'stage_table'])
          name: File('$dir/$name.json'),
      };
      if (files.values.any((file) => !file.existsSync())) {
        // `--run-skipped` would also run a `skip:`, so check here.
        // ignore: avoid_print
        print('${region.value}: not downloaded');
        return;
      }
      Map<String, Object?> table(String name, String key) => (jsonDecode(
            files[name]!.readAsStringSync(),
          ) as Map<String, Object?>)[key]! as Map<String, Object?>;

      final stages = table('stage_table', 'stages');
      var checked = 0;
      for (final MapEntry(key: stageId, :value)
          in table('retro_table', 'stageList').entries) {
        final record = value! as Map<String, Object?>;
        final stage = stages[stageId] as Map<String, Object?>?;
        if (stage == null) {
          continue;
        }
        final cost = record['apCost']! as int;
        final gains = (record['expGain'], record['goldGain']);
        if (cost == stage['apCost']) {
          expect(gains, (stage['expGain'], stage['goldGain']), reason: stageId);
          continue;
        }
        final shown = StageRecord.of(
          StageSummary(
            stageId: stageId,
            code: stage['code']! as String,
            name: '',
            zoneId: stage['zoneId']! as String,
            stageType: stage['stageType']! as String,
            difficulty: stage['difficulty']! as String,
            diffGroup: '',
            apCost: stage['apCost']! as int,
            expGain: stage['expGain']! as int,
            goldGain: stage['goldGain']! as int,
          ),
          EventsData(recordCosts: {stageId: cost}),
        ).stage;
        expect((shown.expGain, shown.goldGain), gains, reason: stageId);
        checked++;
      }
      // ignore: avoid_print
      print('${region.value}: $checked records with a cost of their own');
      expect(checked, greaterThan(0));
    });
  }
}
