/// Normalizes the whole snapshot of every downloaded region the way the app
/// does and checks the blocks beside the tables' rows. The data comes from
/// `dart run tool/fetch_gamedata.dart`. Skipped by default; run with
/// `flutter test --tags full-data --run-skipped`. Regions that were not
/// downloaded pass without checking anything.
@Tags(['full-data'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/arknights_data_source.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/services/region_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http_client.dart';

const _root = 'build/gamedata';

/// Operators public recruitment offered when this was written. A region
/// that adds some later has more, never fewer.
const _poolSizes = {RegionCode.cn: 163};
const _defaultPoolSize = 158;

void main() {
  for (final region in RegionCode.values) {
    final dir = '$_root/${region.value}/gamedata';
    test(
      '${region.value}: the snapshot normalizes with its blocks',
      () async {
        // `--run-skipped` would also run a `skip:`, so check here.
        if (!File('$dir/excel/character_table.json').existsSync()) {
          // ignore: avoid_print
          print('${region.value}: not downloaded');
          return;
        }
        await _checkRegion(region, dir);
      },
      timeout: const Timeout(Duration(minutes: 10)),
    );
  }
}

Future<void> _checkRegion(RegionCode region, String dir) async {
  void report(String line) {
    // ignore: avoid_print
    print('${region.value}: $line');
  }

  final bodies = <String, String>{};
  for (final file in ArknightsDataSource.requiredTableFiles) {
    final path = file == ArknightsDataSource.enemyDatabaseFile
        ? '$dir/levels/enemydata/$file'
        : '$dir/excel/$file';
    final table = File(path);
    if (!table.existsSync()) {
      // An older download, from before the tool fetched every table.
      report('$file is not downloaded; run tool/fetch_gamedata.dart again');
      return;
    }
    bodies[file] = await table.readAsString();
  }

  // The module stories are no longer stored, and the tool recomputes the BA
  // tags of borrowed operators without them. That is only right while no
  // story links a term.
  final uniequip =
      jsonDecode(bodies[ArknightsDataSource.uniequipTableFile]!) as Map;
  final marked = [
    for (final MapEntry(:key, :value) in (uniequip['equipDict'] as Map).entries)
      if (value case {'uniEquipDesc': final String story}
          when story.contains('<@') || story.contains(r'<$'))
        key,
  ];
  expect(marked, isEmpty, reason: 'module stories with markup');

  // Exactly what a sync does with the downloaded tables.
  final normalized =
      await RegionSource(httpClient: FakeHttpClient()).normalizeInBackground(
    region,
    const DataVersion(versionControl: 'full-data'),
    DownloadedTables(bodies: bodies, revisions: const {}),
  );
  final snapshot = normalized.snapshot;
  final encoded = jsonEncode(snapshot.toJson());
  report(
    'snapshot ${(utf8.encode(encoded).length / (1024 * 1024)).toStringAsFixed(2)} MiB, '
    '${snapshot.operators.length} operators, '
    '${snapshot.stages.length} stages, ${snapshot.enemies.length} enemies',
  );

  // What was written is what is read back.
  final decoded = RegionSnapshot.fromJson(
    jsonDecode(encoded) as Map<String, Object?>,
  );
  expect(jsonEncode(decoded.toJson()), encoded);

  final recruit = snapshot.recruit;
  report(
    'recruit pool ${recruit.pool.length}, tags ${recruit.tags.length}, '
    'bands ${recruit.bands.length}, problem: ${recruit.problem}',
  );
  expect(recruit.problem, isNull);
  expect(recruit.isUsable, isTrue);
  expect(
    recruit.pool.length,
    greaterThanOrEqualTo(_poolSizes[region] ?? _defaultPoolSize),
  );
  final operators = {
    for (final operator in snapshot.operators) operator.id: operator,
  };
  final tagIds = {for (final tag in recruit.tags) tag.id};
  for (final entry in recruit.pool) {
    final operator = operators[entry.operatorId];
    expect(operator, isNotNull, reason: entry.operatorId);
    expect(operator!.rarity, entry.rarity, reason: entry.operatorId);
    expect(operator.facets.recruitable, isTrue, reason: entry.operatorId);
    // At least a class and a position.
    expect(
      entry.tagIds.length,
      greaterThanOrEqualTo(2),
      reason: entry.operatorId,
    );
    expect(tagIds, containsAll(entry.tagIds), reason: entry.operatorId);
  }
  // No tag is a choice that finds no one (the tables also list a male and a
  // female tag recruitment never offers).
  expect(tagIds, {for (final entry in recruit.pool) ...entry.tagIds});
  expect(
    snapshot.operators.where((operator) => operator.facets.recruitable).length,
    recruit.pool.length,
  );
  // 1 to 3 stars up to 3:50, 2 to 5 stars from 4:00, 3 to 5 stars from 7:40.
  expect(
    recruit.bands.map((band) => (band.minRarity, band.maxRarity)),
    [(1, 4), (2, 5), (3, 5)],
  );
  expect(recruit.bands.last.maxMinutes, 540);
  expect(recruit.specialTagRarities, {
    11: [6],
    14: [5],
  });

  final withBaseSkills = snapshot.operators
      .where((operator) => operator.baseSkills.isNotEmpty)
      .length;
  report('base skills on $withBaseSkills of ${snapshot.operators.length}');
  expect(withBaseSkills, greaterThan(snapshot.operators.length * 0.9));

  final reference = snapshot.reference;
  report(
    'reference: ${reference.powers.length} powers, '
    '${reference.subProfessions.length} branches, '
    '${reference.rooms.length} rooms, ${reference.races.length} races, '
    '${reference.enemyGrades.length} grades, ${reference.tiles.length} tiles, '
    '${reference.traps.length} devices '
    '(${reference.trapDescriptions.length} with a text), '
    '${reference.zoneOpenDays.length} weekly zones, '
    '${reference.forcedOpen.length} forced openings',
  );
  expect(reference.powers, isNotEmpty);
  expect(reference.subProfessions, isNotEmpty);
  expect(reference.rooms, isNotEmpty);
  expect(reference.races, isNotEmpty);
  expect(reference.enemyGrades, isNotEmpty);
  expect(reference.tiles, isNotEmpty);
  expect(reference.traps, isNotEmpty);
  expect(reference.trapDescriptions, isNotEmpty);
  expect(reference.traps.keys, containsAll(reference.trapDescriptions.keys));
  expect(reference.zoneOpenDays, isNotEmpty);
  for (final days in reference.zoneOpenDays.values) {
    expect(days, everyElement(inInclusiveRange(1, 7)));
  }

  // The ids the facets and base skills carry are named by the reference
  // block.
  final unnamed = <String>{};
  for (final operator in snapshot.operators) {
    final facets = operator.facets;
    expect(facets.position, isNotEmpty, reason: operator.id);
    expect(facets.maxHp, greaterThan(0), reason: operator.id);
    for (final id in [facets.nationId, facets.groupId, facets.teamId]) {
      if (id != null && !reference.powers.containsKey(id)) {
        unnamed.add('power $id');
      }
    }
    if (!reference.subProfessions.containsKey(facets.subProfessionId)) {
      unnamed.add('branch ${facets.subProfessionId}');
    }
    for (final skill in operator.baseSkills) {
      if (!reference.rooms.containsKey(skill.roomType)) {
        unnamed.add('room ${skill.roomType}');
      }
    }
    for (final skill in operator.skills) {
      for (final level in skill.levels) {
        expect(level.maxCharges, greaterThanOrEqualTo(1), reason: skill.id);
      }
    }
  }
  report(
    'facet and base skill ids without a name: '
    '${unnamed.isEmpty ? 'none' : unnamed}',
  );
  expect(unnamed, isEmpty);

  final modules = [
    for (final operator in snapshot.operators) ...operator.modules,
  ];
  final released = modules.where((module) => module.releaseTime != null).length;
  final ranges = modules.where((module) => module.attackRange != null).length;
  report(
    'modules ${modules.length}, $released with a date, '
    '$ranges with an attack range',
  );
  expect(released, greaterThan(modules.length * 0.9));
  expect(ranges, greaterThan(0));

  final races = <String>{};
  var withSp = 0;
  var definingNothing = 0;
  for (final enemy in snapshot.enemies) {
    for (final stats in enemy.levels.values) {
      races.addAll(stats.enemyTags);
      if (stats.sp != null) {
        withSp++;
      }
    }
    if (enemy.levels[0]?.definedAttributes.isEmpty ?? false) {
      definingNothing++;
    }
  }
  final unnamedRaces = races.difference(reference.races.keys.toSet());
  report(
    'enemy races ${races.length} (without a name: '
    '${unnamedRaces.isEmpty ? 'none' : unnamedRaces}), '
    'level rows with skill points $withSp, '
    'enemies whose base row defines no stat $definingNothing',
  );
  expect(withSp, greaterThan(0));
  // A few event enemies (the racing slugs) leave every stat at its default.
  expect(definingNothing, lessThan(snapshot.enemies.length * 0.05));

  final sixStar =
      snapshot.stages.where((stage) => stage.sixStarRules.isNotEmpty).length;
  final withHard =
      snapshot.stages.where((stage) => stage.hardStageId != null).length;
  report(
    'stages with six-star conditions $sixStar, with a hard stage $withHard',
  );
  expect(withHard, greaterThan(0));
  final stageIds = {for (final stage in snapshot.stages) stage.stageId};
  for (final stage in snapshot.stages) {
    for (final id in [stage.hardStageId, stage.sixStarStageId]) {
      if (id != null) {
        expect(stageIds, contains(id), reason: stage.stageId);
      }
    }
  }

  expect(
    snapshot.items
        .where((item) => item.expValue > 0)
        .map((item) => item.itemId),
    containsAll(['2001', '2002', '2003', '2004']),
  );
}
