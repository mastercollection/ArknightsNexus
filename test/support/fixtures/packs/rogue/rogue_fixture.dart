import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/rogue.dart';
import 'package:arknight_nexus/domain/packs/rogue_events.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/domain/packs/rogue_mechanics.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_mechanics_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';

import '../../../fake_pack_service.dart';

const rogueTable = 'roguelike_topic_table.json';

/// The KR `roguelike_topic_table.json` of 2026-12, trimmed: of each of the
/// six themes a few operations, items and encounters, the difficulty grades
/// 0, 2 and 12 (and 16 to 18 of the second theme), only the fields the packs
/// read, and long prose cut after its first sentence.
///
/// For [RegionCode.cn] the same entries of the sixth theme from the CN table
/// with a few of those KR has not released.
Map<String, Object?> rogueFixtureTable([RegionCode region = RegionCode.kr]) =>
    jsonDecode(
      File('test/support/fixtures/packs/rogue/${region.name}/$rogueTable')
          .readAsStringSync(),
    ) as Map<String, Object?>;

/// What the generator hands the packs for KR; [table] replaces the fixture.
/// With [ahead] it is the source region CN.
PackInput rogueFixtureInput([
  Map<String, Object?>? table,
  Map<String, Object?>? ahead,
]) {
  final version = DataVersion.parse('VersionControl:68.2.0\n');
  return PackInput(
    region: RegionCode.kr,
    version: version,
    tables: {rogueTable: table ?? rogueFixtureTable()},
    sources: {
      if (ahead != null)
        RegionCode.cn: PackSource(
          version: version,
          tables: {rogueTable: ahead},
        ),
    },
  );
}

/// The packs built from one input, through their own encoding as the app gets
/// them.
final class RogueFixture {
  RogueFixture(PackInput input)
      : index = _throughJson(roguePack, roguePack.normalize(input)['']!),
        guides = _shards(rogueGuidePack, input),
        events = _shards(rogueEventsPack, input),
        mechanics = _shards(rogueMechanicsPack, input);

  final RogueIndex index;
  final Map<String, RogueGuide> guides;
  final Map<String, RogueEvents> events;
  final Map<String, RogueMechanics> mechanics;

  /// A pack service that has the packs published for [region].
  FakePackService packs({RegionCode region = RegionCode.kr}) {
    final packs = FakePackService()..put(region, roguePack, index);
    for (final MapEntry(key: shard, :value) in guides.entries) {
      packs.put(region, rogueGuidePack, value, shard: shard);
    }
    for (final MapEntry(key: shard, :value) in events.entries) {
      packs.put(region, rogueEventsPack, value, shard: shard);
    }
    for (final MapEntry(key: shard, :value) in mechanics.entries) {
      packs.put(region, rogueMechanicsPack, value, shard: shard);
    }
    return packs;
  }
}

/// KR alone.
final rogueFixture = RogueFixture(rogueFixtureInput());

/// KR with what CN is ahead by in the sixth theme.
final rogueAheadFixture = RogueFixture(
  rogueFixtureInput(null, rogueFixtureTable(RegionCode.cn)),
);

final RogueIndex rogueFixtureIndex = rogueFixture.index;
final Map<String, RogueGuide> rogueFixtureGuides = rogueFixture.guides;
final Map<String, RogueEvents> rogueFixtureEvents = rogueFixture.events;

/// A pack service that has the fixture published for [region].
FakePackService rogueFixturePacks({RegionCode region = RegionCode.kr}) =>
    rogueFixture.packs(region: region);

/// The level index of a few of the fixture's operations and the enemies they
/// name, both from what the generator built of the KR tables of 2026-12.
final Map<String, Object?> _enemies = jsonDecode(
  File('test/support/fixtures/packs/rogue/kr/enemies.json').readAsStringSync(),
) as Map<String, Object?>;

final rogueFixtureLevels = LevelIndexShard.fromJson(_enemies);

/// A snapshot with the enemies alone.
final rogueFixtureSnapshot = RegionSnapshot(
  schemaVersionValue: RegionSnapshot.schemaVersion,
  region: RegionCode.kr,
  sourceRevision: 'test',
  sourceVersion: DataVersion.parse('VersionControl:68.2.0\n'),
  fetchedAt: DateTime.utc(2026, 12, 20),
  enemies: [
    for (final enemy in _enemies['enemies']! as List)
      EnemyEntry.fromJson(enemy as Map<String, Object?>),
  ],
);

/// [packs] with [rogueFixtureLevels] published for KR.
FakePackService withRogueLevels(FakePackService packs) => packs
  ..put(
    RegionCode.kr,
    levelIndexPack,
    rogueFixtureLevels,
    shard: 'obt_roguelike',
  );

Map<String, T> _shards<T>(PackSpec<T> spec, PackInput input) => {
      for (final MapEntry(:key, :value) in spec.normalize(input).entries)
        key: _throughJson(spec, value),
    };

T _throughJson<T>(PackSpec<T> spec, T data) => spec.decode(
      jsonDecode(jsonEncode(spec.encode(data))) as Map<String, Object?>,
    );
