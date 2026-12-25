import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/enemy_service.dart';

/// `fixtures/enemies_kr.json`: 24 real enemies cut from the KR snapshot,
/// with the race names, the grade rows and the battle terms they use.
///
/// 21 of them are in the archive. `enemy_10082_mpweak` is hidden there,
/// `enemy_7502_rslm` and `enemy_1324_wdsdw` have no place in it.
class EnemyFixture {
  EnemyFixture._(this.enemies, this.reference, this.terms, this.termNames);

  factory EnemyFixture.load() {
    final json = jsonDecode(
      File('test/features/enemies/fixtures/enemies_kr.json').readAsStringSync(),
    ) as Map<String, Object?>;
    return EnemyFixture._(
      [
        for (final enemy in json['enemies']! as List)
          EnemyEntry.fromJson(Map<String, Object?>.from(enemy as Map)),
      ],
      RegionReference.fromJson(json['reference']),
      Map<String, String>.from(json['terms']! as Map),
      Map<String, String>.from(json['termNames']! as Map),
    );
  }

  final List<EnemyEntry> enemies;
  final RegionReference reference;
  final Map<String, String> terms;
  final Map<String, String> termNames;

  EnemyCodex get codex => EnemyCodex.build(enemies, reference);

  EnemyEntry enemy(String id) =>
      enemies.firstWhere((enemy) => enemy.enemyId == id);

  /// A snapshot with nothing but the fixture's blocks.
  RegionSnapshot snapshot({RegionCode region = RegionCode.kr}) {
    return RegionSnapshot(
      schemaVersionValue: RegionSnapshot.schemaVersion,
      region: region,
      sourceRevision: 'test',
      sourceVersion: const DataVersion(versionControl: '1.0.0'),
      fetchedAt: DateTime.utc(2026),
      enemies: enemies,
      reference: reference,
      terms: terms,
      termNames: termNames,
    );
  }
}

/// The ids of [enemies], for comparing lists.
List<String> enemyIds(Iterable<EnemyEntry> enemies) =>
    [for (final enemy in enemies) enemy.enemyId];

/// An operator that applies the battle terms [applied].
OperatorSummary applyingOperator(String id, String name, List<String> applied) {
  return OperatorSummary(
    id: id,
    name: name,
    rarity: 6,
    profession: 'Caster',
    branch: '',
    baApplied: applied,
    thumbnailHue: 0,
  );
}
