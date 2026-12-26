import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/rogue.dart';
import 'package:arknight_nexus/domain/packs/rogue_events.dart';
import 'package:arknight_nexus/domain/packs/rogue_guide.dart';
import 'package:arknight_nexus/services/normalizers/packs/rogue_pack.dart';

import '../../../fake_pack_service.dart';

const rogueTable = 'roguelike_topic_table.json';

/// The KR `roguelike_topic_table.json` of 2026-12, trimmed: of each of the
/// six themes a few operations, items and encounters, the difficulty grades
/// 0, 2 and 12, only the fields the packs read, and long prose cut after its
/// first sentence.
Map<String, Object?> rogueFixtureTable() => jsonDecode(
      File('test/support/fixtures/packs/rogue/kr/$rogueTable')
          .readAsStringSync(),
    ) as Map<String, Object?>;

/// What the generator hands the packs for KR; [table] replaces the fixture.
PackInput rogueFixtureInput([Map<String, Object?>? table]) => PackInput(
      region: RegionCode.kr,
      version: DataVersion.parse('VersionControl:68.2.0\n'),
      tables: {rogueTable: table ?? rogueFixtureTable()},
    );

final _input = rogueFixtureInput();

/// The packs of the fixture, through their own encoding as the app gets
/// them.
final RogueIndex rogueFixtureIndex =
    _throughJson(roguePack, roguePack.normalize(_input)['']!);

final Map<String, RogueGuide> rogueFixtureGuides = {
  for (final MapEntry(:key, :value) in rogueGuidePack.normalize(_input).entries)
    key: _throughJson(rogueGuidePack, value),
};

final Map<String, RogueEvents> rogueFixtureEvents = {
  for (final MapEntry(:key, :value)
      in rogueEventsPack.normalize(_input).entries)
    key: _throughJson(rogueEventsPack, value),
};

/// A pack service that has the fixture published for [region].
FakePackService rogueFixturePacks({RegionCode region = RegionCode.kr}) {
  final packs = FakePackService()..put(region, roguePack, rogueFixtureIndex);
  for (final MapEntry(key: shard, :value) in rogueFixtureGuides.entries) {
    packs.put(region, rogueGuidePack, value, shard: shard);
  }
  for (final MapEntry(key: shard, :value) in rogueFixtureEvents.entries) {
    packs.put(region, rogueEventsPack, value, shard: shard);
  }
  return packs;
}

T _throughJson<T>(PackSpec<T> spec, T data) => spec.decode(
      jsonDecode(jsonEncode(spec.encode(data))) as Map<String, Object?>,
    );
