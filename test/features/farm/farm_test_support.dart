import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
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
  EventsData? events,
}) {
  final data = snapshot ?? loadFarmSnapshot();
  return FarmingTable(
    region: region,
    items: data.items,
    stages: data.stages,
    formulas: data.buildingFormulas,
    operators: data.operators,
    reference: data.reference,
    events: events,
    matrix: withMatrix ? matrix ?? loadFarmMatrix() : null,
    now: now ?? farmFixtureNow,
  );
}

const _day = 24 * 60 * 60;
final _nowSeconds = farmFixtureNow.millisecondsSinceEpoch ~/ 1000;

/// Events around [farmFixtureNow] on the stages of the fixture. Dates are
/// made up; the stages, what they drop and `act44sre` are the game's.
///
/// - `act12d0` runs: RI-6 (15 sanity) with Orirock Cluster; with [ended] it
///   was over a day ago.
/// - `act4mainss` is announced: 17-11 (21 sanity) with an Integrated
///   Circuit.
/// - `act55side` (estimated later) and `act44sre`, a rerun, are upcoming in
///   the CN data.
EventsData farmEvents({
  Map<String, int> recordCosts = const {},
  bool upcoming = true,
  bool own = true,
  bool ended = false,
}) {
  return EventsData(
    recordCosts: recordCosts,
    events: [
      if (own) ...[
        EventEntry(
          id: 'act12d0',
          name: '위대한 족장 가비알 리턴즈',
          kind: EventKind.sideStory,
          type: 'TYPE_ACT12D0',
          startTime: _nowSeconds - 2 * _day,
          endTime: ended ? _nowSeconds - _day : _nowSeconds + 5 * _day,
          zones: const [
            EventZone(
              zoneId: 'act6sre_zone1',
              stages: [EventStage(stageId: 'act12d0_06', code: 'RI-6')],
            ),
          ],
          drops: const [
            EventDrop(itemId: '30013', stageIds: ['act12d0_06']),
          ],
        ),
        EventEntry(
          id: 'act4mainss',
          name: '임계 상전이',
          kind: EventKind.mainStory,
          type: 'MAINLINE_BP',
          startTime: _nowSeconds + 3 * _day,
          endTime: _nowSeconds + 20 * _day,
          zones: const [
            EventZone(
              zoneId: 'act4mainss_zone1',
              stages: [EventStage(stageId: 'main_17-10', code: '17-11')],
            ),
          ],
          drops: const [
            EventDrop(itemId: '31113', stageIds: ['main_17-10']),
          ],
        ),
      ],
      EventEntry(
        id: 'act44side',
        name: '폐허',
        kind: EventKind.sideStory,
        type: 'TYPE_ACT44SIDE',
        startTime: _nowSeconds - 200 * _day,
        endTime: _nowSeconds - 180 * _day,
      ),
    ],
    upcoming: [
      if (upcoming) ...[
        const UpcomingEvent(
          id: 'act44sre',
          name: '墟·复刻',
          kind: EventKind.sideStory,
          type: 'TYPE_ACT44SIDE',
          sourceStartTime: 1787342400,
          sourceEndTime: 1788206399,
          estimatedStartTime: 1801272600,
          isRerun: true,
          hasStages: true,
          farmStages: [
            UpcomingFarmStage(
              stageId: 'act44side_06',
              code: 'AT-6',
              sanity: 21,
              drops: [UpcomingFarmDrop(itemId: '30013', occPercent: 'ALWAYS')],
            ),
          ],
          unreleasedSource: 'cn',
        ),
        const UpcomingEvent(
          id: 'act55side',
          name: '时间啊，向前！',
          kind: EventKind.sideStory,
          type: 'TYPE_ACT55SIDE',
          sourceStartTime: 1793487600,
          sourceEndTime: 1795291199,
          estimatedStartTime: 1807417800,
          hasStages: true,
          farmStages: [
            UpcomingFarmStage(
              stageId: 'act55side_09',
              code: 'TL-9',
              sanity: 21,
              drops: [UpcomingFarmDrop(itemId: '31113', occPercent: 'USUAL')],
            ),
          ],
          unreleasedSource: 'cn',
        ),
      ],
    ],
  );
}

/// Rows of `result/matrix?server=CN&show_closed_zones=true` for the stages
/// of [farmEvents], as answered on 2026-12-27.
PenguinMatrix farmAheadMatrix({Set<String> without = const {}}) {
  PenguinMatrixEntry row(
    String stageId,
    String itemId,
    int times,
    int quantity,
    int start,
  ) =>
      PenguinMatrixEntry(
        stageId: stageId,
        itemId: itemId,
        times: times,
        quantity: quantity,
        dropRate: quantity / times,
        start: start,
      );
  return PenguinMatrix(
    server: PenguinServer.cn,
    fetchedAt: farmFixtureFetchedAt,
    rows: [
      for (final entry in [
        row('main_17-10', '31113', 3756066, 1280871, 1777608000000),
        row('act55side_09', '31113', 13917796, 9772154, 1793505600000),
        row('act44side_06_rep', '30013', 2068602, 2263275, 1787342400000),
        row('act44side_06', '30013', 2953209, 3230642, 1754121600000),
        row('act12d0_06_perm', '30013', 50956, 26304, 1627934400000),
        row('act12d0_06', '30013', 6586, 5103, 1598342400000),
        row('act12d0_06_rep', '30013', 9482, 7450, 1626768000000),
      ])
        if (!without.contains(entry.stageId)) entry,
    ],
  );
}

/// The fixture matrix with a count of the running RI-6 added: without an
/// end, as Penguin Statistics has the rows of a period that still runs.
/// `act12d0_06_rep` as [stageId] makes it the count of a rerun.
PenguinMatrix farmMatrixWithEvent({
  required int times,
  required int quantity,
  String stageId = 'act12d0_06',
}) {
  final matrix = loadFarmMatrix();
  return PenguinMatrix(
    server: matrix.server,
    fetchedAt: matrix.fetchedAt,
    rows: [
      ...matrix.rows,
      PenguinMatrixEntry(
        stageId: stageId,
        itemId: '30013',
        times: times,
        quantity: quantity,
        dropRate: quantity / times,
        start: farmFixtureNow
            .subtract(const Duration(days: 2))
            .millisecondsSinceEpoch,
      ),
    ],
  );
}
