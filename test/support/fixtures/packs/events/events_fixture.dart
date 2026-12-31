import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/events_pack.dart';

const _root = 'test/support/fixtures/packs/events';

/// The tables under `test/support/fixtures/packs/events/<region>`: the KR
/// tables of 2026-12 trimmed to fifteen events (stages, drops and missions
/// thinned out, only the fields the packs read) and five seasons of the
/// permanent modes, and the CN activity table
/// trimmed to fourteen of them, two newer ones and one old event KR never
/// had.
Map<String, Map<String, Object?>> eventsFixtureTables(String region) {
  final directory = Directory('$_root/$region');
  return {
    for (final file in directory.listSync().whereType<File>())
      if (file.path.endsWith('.json'))
        file.uri.pathSegments.last:
            jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  };
}

final _version = DataVersion.parse(
  'Stream://torappu-data/v068/rel68.0\n'
  'Change:100033 on 2026/12/09\n'
  'VersionControl:68.2.0\n',
);

/// What the generator hands the event packs for KR, with CN as the region
/// ahead unless [withSource] is false.
PackInput eventsFixtureInput({bool withSource = true}) {
  return PackInput(
    region: RegionCode.kr,
    version: _version,
    tables: eventsFixtureTables('kr'),
    sources: {
      if (withSource)
        RegionCode.cn: PackSource(
          version: _version,
          tables: eventsFixtureTables('cn'),
        ),
    },
  );
}

/// The `events` pack of the fixture, through its own encoding as the app
/// gets it.
EventsData eventsFixtureData({bool withSource = true}) {
  final data =
      eventsPack.normalize(eventsFixtureInput(withSource: withSource))['']!;
  return eventsPack.decode(_throughJson(eventsPack.encode(data)));
}

/// The `events_missions` pack of the fixture.
EventMissionsData eventMissionsFixtureData() {
  final data = eventsMissionsPack.normalize(eventsFixtureInput())['']!;
  return eventsMissionsPack.decode(
    _throughJson(eventsMissionsPack.encode(data)),
  );
}

Map<String, Object?> _throughJson(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;
