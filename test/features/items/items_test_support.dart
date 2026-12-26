import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';

const _fixtures = 'test/features/items/fixtures';

/// The day after the rerun of `act43side` started in Korea (2026-12-26).
final itemsFixtureNow = DateTime.utc(2026, 12, 26, 12);

int get itemsFixtureNowSeconds =>
    itemsFixtureNow.millisecondsSinceEpoch ~/ 1000;

Map<String, Object?> _read(String name) =>
    jsonDecode(File('$_fixtures/$name').readAsStringSync())
        as Map<String, Object?>;

/// KR `snapshot.json` (schema 10) cut down to some forty items of every
/// kind, twenty of their stages, their recipes and the costs of six
/// operators.
RegionSnapshot loadItemsSnapshot() =>
    RegionSnapshot.fromJson(_read('kr_snapshot.json'));

/// The KR `events` pack cut down to the five events the fixture's items
/// and stages belong to.
EventsData loadItemsEvents() => EventsData.fromJson(_read('kr_events.json'));

/// The body of `result/matrix?server=KR` cut down to the fixture's stages
/// and items.
PenguinMatrix loadItemsMatrix({PenguinServer server = PenguinServer.kr}) {
  return PenguinMatrix.fromApiBody(
    File('$_fixtures/penguin_matrix_kr.json').readAsStringSync(),
    server: server,
    fetchedAt: itemsFixtureNow.subtract(const Duration(minutes: 30)),
  );
}
