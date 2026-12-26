import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/services/farming_service.dart';

const _fixtures = 'test/features/farm/fixtures';

/// A moment on Friday's game day in Korea (21:00 KST), outside every
/// all-days-open period of the fixture.
final farmFixtureNow = DateTime.utc(2026, 12, 25, 12);

/// When the fixture matrix counts as downloaded.
final farmFixtureFetchedAt = DateTime.utc(2026, 12, 25, 11, 30);

/// KR `snapshot.json` (schema 10, game version 53.2.0) cut down by hand to
/// 23 items, 23 stages, the recipes of those items and the costs of two
/// operators; texts no test reads are emptied.
RegionSnapshot loadFarmSnapshot() {
  final text = File('$_fixtures/kr_snapshot.json').readAsStringSync();
  return RegionSnapshot.fromJson(
    Map<String, Object?>.from(jsonDecode(text) as Map),
  );
}

/// The body of `result/matrix?server=KR` cut down to the fixture's stages
/// and items, plus three rows the join has to drop and one ended period.
String loadFarmMatrixBody() =>
    File('$_fixtures/penguin_matrix_kr.json').readAsStringSync();

PenguinMatrix loadFarmMatrix({DateTime? fetchedAt}) {
  return PenguinMatrix.fromApiBody(
    loadFarmMatrixBody(),
    server: PenguinServer.kr,
    fetchedAt: fetchedAt ?? farmFixtureFetchedAt,
  );
}

FarmingTable buildFarmTable({
  RegionSnapshot? snapshot,
  PenguinMatrix? matrix,
  bool withMatrix = true,
  DateTime? now,
  RegionCode region = RegionCode.kr,
}) {
  final data = snapshot ?? loadFarmSnapshot();
  return FarmingTable(
    region: region,
    items: data.items,
    stages: data.stages,
    formulas: data.buildingFormulas,
    operators: data.operators,
    reference: data.reference,
    matrix: withMatrix ? matrix ?? loadFarmMatrix() : null,
    now: now ?? farmFixtureNow,
  );
}
