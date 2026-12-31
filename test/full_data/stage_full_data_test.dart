/// Normalizes every stage of the full upstream data, downloaded beforehand
/// with `dart run tool/fetch_gamedata.dart`. Skipped by default; run with
/// `flutter test --tags full-data --run-skipped`. Regions that were not
/// downloaded pass without checking anything.
@Tags(['full-data'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/level_data.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:arknight_nexus/services/normalizers/stage_rune_applier.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _root = 'build/gamedata';

/// Issues of the upstream data rather than of the models: reported but not
/// failing. The repository lacks the level files of some older events, and a
/// few walking routes have a checkpoint on a tile no walking way reaches
/// (special event tiles).
const _upstreamGaps = {'missing level file', 'walking path without a way'};

void main() {
  for (final region in RegionCode.values) {
    final dir = '$_root/${region.value}/gamedata';
    test(
      '${region.value}: every stage normalizes',
      () async {
        // `--run-skipped` would also run a `skip:`, so check here.
        if (!File('$dir/excel/stage_table.json').existsSync()) {
          // ignore: avoid_print
          print('${region.value}: not downloaded');
          return;
        }
        await _checkRegion(region.value, dir);
      },
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}

Future<void> _checkRegion(String region, String dir) async {
  const normalizer = StageNormalizer();
  final stageTable =
      RawStageTable.fromJson(_read('$dir/excel/stage_table.json'));
  final zoneTable = RawZoneTable.fromJson(_read('$dir/excel/zone_table.json'));
  final handbook = RawEnemyHandbookTable.fromJson(
    _read('$dir/excel/enemy_handbook_table.json'),
  );
  final database = RawEnemyDatabase.fromJson(
    _read('$dir/levels/enemydata/enemy_database.json'),
  );

  final enemies = {
    for (final enemy in normalizer.enemies(database, handbook))
      enemy.enemyId: enemy,
  };
  final summaries = normalizer.summaries(stageTable, zoneTable);
  final issues = <String, List<String>>{};
  void issue(String kind, String detail) => (issues[kind] ??= []).add(detail);

  var checked = 0;
  for (final stage in summaries) {
    final levelId = CachedStageService.playedLevelId(stage);
    if (levelId == null || levelId.isEmpty) {
      continue;
    }
    if (stage.zoneName == null) {
      issue('unknown zone', '${stage.stageId} (${stage.zoneId})');
    }
    final file = File('$dir/levels/${levelFilePath(levelId)}');
    if (!file.existsSync()) {
      issue(
        // The standard stage of a story environment is always there.
        stage.diffGroup == 'EASY'
            ? 'story environment without its level'
            : 'missing level file',
        '${stage.stageId} ($levelId)',
      );
      continue;
    }

    final RawLevelData level;
    final StageDetail detail;
    try {
      level = RawLevelData.fromJson(_read(file.path));
      // At the stage's own difficulty, as the app builds it: the rules of
      // Challenge Mode, Adverse Environment and the six-star stages apply.
      detail = normalizer.detail(
        stage.stageId,
        level,
        enemies,
        difficulty: stageRuneDifficulty(stage),
      );
    } catch (error) {
      issue('failed to normalize', '${stage.stageId}: $error');
      continue;
    }
    if (stage.diffGroup == 'EASY' && detail.rules.isEmpty) {
      issue('story environment without rules', stage.stageId);
    }
    checked++;
    _checkDetail(stage.stageId, level, detail, database, issue);
  }

  final report = StringBuffer(
    '$region: ${summaries.length} stages, '
    '$checked levels normalized\n',
  );
  for (final entry in issues.entries) {
    report.writeln('  ${entry.key}: ${entry.value.length}');
    for (final detail in entry.value.take(10)) {
      report.writeln('    $detail');
    }
  }
  // ignore: avoid_print
  print(report);

  expect(checked, greaterThan(0));
  expect(
    issues.keys.where((kind) => !_upstreamGaps.contains(kind)),
    isEmpty,
    reason: report.toString(),
  );
}

void _checkDetail(
  String stageId,
  RawLevelData level,
  StageDetail detail,
  RawEnemyDatabase database,
  void Function(String kind, String detail) issue,
) {
  final map = detail.map;
  if (level.mapData.map.any((row) => row.length != map.width)) {
    issue('ragged map', stageId);
  }
  if (map.tiles.length != map.width * map.height) {
    issue('tile count', stageId);
  }

  bool inside(GridPosition position) =>
      position.row >= 0 &&
      position.row < map.height &&
      position.col >= 0 &&
      position.col < map.width;

  for (final (index, path) in detail.paths.indexed) {
    final off = path.steps.where((step) => !inside(step.position));
    if (off.isNotEmpty) {
      final position = off.first.position;
      issue(
        'path off the map',
        '$stageId path $index (${position.row}, ${position.col})',
      );
    }
    if (path.motionMode != 'WALK') {
      continue;
    }
    // A walking step that is not next to the one before (and not a jump)
    // is where no way was found and the path falls back to a line.
    for (final (i, step) in path.steps.indexed.skip(1)) {
      final before = path.steps[i - 1].position;
      final far = (step.position.row - before.row).abs() > 1 ||
          (step.position.col - before.col).abs() > 1;
      if (far && !step.jump) {
        issue(
          'walking path without a way',
          '$stageId path $index (${before.row}, ${before.col}) → '
              '(${step.position.row}, ${step.position.col})',
        );
        break;
      }
    }
  }
  for (final spawn in detail.spawns) {
    if (spawn.pathIndex < 0 || spawn.pathIndex >= detail.paths.length) {
      issue('spawn on unknown path', '$stageId ${spawn.enemyId}');
    }
  }
  for (final (index, lane) in detail.lanes.indexed) {
    if (lane.pathIndexes.any((i) => detail.paths[i].laneIndex != index)) {
      issue('lane and path disagree', '$stageId lane $index');
    }
  }

  final refs = {for (final ref in level.enemyDbRefs) ref.id};
  for (final ref in level.enemyDbRefs) {
    if (ref.useDb && !database.enemies.containsKey(ref.id)) {
      issue('enemy not in database', '$stageId ${ref.id}');
    }
  }
  for (final wave in level.waves) {
    for (final fragment in wave.fragments) {
      for (final action in fragment.actions) {
        if (action.isSpawn && !refs.contains(action.key)) {
          issue('spawn without enemy ref', '$stageId ${action.key}');
        }
        if (action.isSpawn &&
            (action.routeIndex < 0 ||
                action.routeIndex >= level.routes.length)) {
          issue('spawn on unknown route', '$stageId ${action.key}');
        }
      }
    }
  }

  for (final enemy in detail.enemies) {
    if (enemy.count > 0 && enemy.stats.maxHp <= 0) {
      issue('spawned enemy without HP', '$stageId ${enemy.enemyId}');
    }
    // A stat the page would show as nonsense is a rule read wrong.
    final stats = enemy.stats.toJson();
    for (final field in enemy.ruleBase.keys) {
      final value = stats[field]! as num;
      if (!value.isFinite || value < 0) {
        issue('ruled stat out of range', '$stageId ${enemy.enemyId} $field');
      }
    }
  }

  final options = detail.options;
  if (options.characterLimit < 0 ||
      options.maxLifePoint < 0 ||
      options.initialCost < 0 ||
      options.maxCost < 0 ||
      !options.costIncreaseTime.isFinite ||
      options.costIncreaseTime < 0) {
    issue('battle number out of range', stageId);
  }
  for (final rune in [
    ...level.runes,
    for (final runes in level.optionalRunes.values) ...runes,
  ]) {
    if (!isKnownDifficultyMask(rune.difficultyMask)) {
      issue('unknown difficulty mask', '$stageId ${rune.difficultyMask}');
    }
  }
  // Nothing of a level's rules is dropped: what the page does not read is
  // listed as written.
  for (final rule in detail.rules) {
    if (rule.key.isEmpty) {
      issue('rule without a key', stageId);
    }
    if (rule.kind != StageRuleKind.other && rule.values.isEmpty) {
      issue('read rule without a value', '$stageId ${rule.key}');
    }
  }
  if (detail.rules.isEmpty && detail.baseOptions != null) {
    issue('changed numbers without a rule', stageId);
  }
}

Map<String, Object?> _read(String path) {
  return Map<String, Object?>.from(
    jsonDecode(File(path).readAsStringSync()) as Map,
  );
}
