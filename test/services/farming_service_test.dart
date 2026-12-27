import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/farm/farm_test_support.dart';
import '../support/fake_http_client.dart';
import '../support/noop_app_logger.dart';

void main() {
  group('PenguinMatrix', () {
    test('reads the API body and leaves out rows without a drop', () {
      final matrix = PenguinMatrix.fromApiBody(
        jsonEncode({
          'matrix': [
            {
              'stageId': 'main_01-07',
              'itemId': '30012',
              'times': 200,
              'quantity': 250,
              'stdDev': 0.5,
              'start': 1556676000000,
              'end': null,
            },
            {'stageId': 'main_01-07', 'itemId': '30011', 'times': 200},
            {'stageId': 'main_01-07', 'itemId': '30013', 'quantity': 3},
            {'itemId': '30012', 'times': 3, 'quantity': 3},
            'noise',
          ],
        }),
        server: PenguinServer.kr,
        fetchedAt: farmFixtureFetchedAt,
      );

      expect(matrix.rows, hasLength(1));
      final row = matrix.rows.single;
      expect(row.stageId, 'main_01-07');
      expect(row.dropRate, 1.25);
      expect(row.start, 1556676000000);
      expect(row.end, isNull);
    });

    test('reads a bare row list and refuses anything else', () {
      final matrix = PenguinMatrix.fromApiBody(
        '[{"stageId":"wk_kc_6","itemId":"2004","times":2,"quantity":8}]',
        server: PenguinServer.cn,
        fetchedAt: farmFixtureFetchedAt,
      );
      expect(matrix.rows.single.dropRate, 4);

      expect(
        () => PenguinMatrix.fromApiBody(
          '{"error":"busy"}',
          server: PenguinServer.cn,
          fetchedAt: farmFixtureFetchedAt,
        ),
        throwsFormatException,
      );
    });

    test('the stored form reads back, for its own server only', () {
      final matrix = loadFarmMatrix();
      expect(matrix.rows, hasLength(49));

      final json = jsonDecode(jsonEncode(matrix.toJson()));
      final back = PenguinMatrix.tryFromJson(json, PenguinServer.kr)!;
      expect(back.fetchedAt, farmFixtureFetchedAt);
      expect(back.rows, hasLength(49));
      expect(back.rows.first.stageId, matrix.rows.first.stageId);
      expect(back.rows.first.dropRate, matrix.rows.first.dropRate);
      expect(
        back.rows.where((row) => row.end != null).single.stageId,
        'main_14-02',
      );

      expect(PenguinMatrix.tryFromJson(json, PenguinServer.cn), isNull);
      expect(
        PenguinMatrix.tryFromJson({...json as Map, 'v': 2}, PenguinServer.kr),
        isNull,
      );
      expect(PenguinMatrix.tryFromJson('text', PenguinServer.kr), isNull);
    });
  });

  group('CachedFarmingService', () {
    late FakeHttpClient httpClient;
    late MemoryBlobStore store;
    late DateTime now;

    CachedFarmingService service() => CachedFarmingService(
          httpClient: httpClient,
          store: store,
          logger: NoopAppLogger(),
          now: () => now,
        );

    final krUri = CachedFarmingService.matrixUri(PenguinServer.kr);

    setUp(() {
      httpClient = FakeHttpClient();
      store = MemoryBlobStore();
      now = farmFixtureNow;
    });

    test('asks for the whole matrix of the server', () {
      expect(
        krUri.toString(),
        'https://penguin-stats.io/PenguinStats/api/v2/result/matrix?server=KR',
      );
      expect(CachedFarmingService.blobKey(PenguinServer.cn), 'penguin/cn.json');
    });

    test('downloads once for concurrent and later callers', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      final farming = service();

      final results = await Future.wait([
        farming.matrix(PenguinServer.kr),
        farming.matrix(PenguinServer.kr),
      ]);
      final later = await farming.matrix(PenguinServer.kr);

      expect(httpClient.requestedUris, [krUri]);
      expect(results.first.rows, hasLength(49));
      expect(identical(results.first, results.last), isTrue);
      expect(identical(results.first, later), isTrue);
      expect(later.server, PenguinServer.kr);
      expect(later.fetchedAt, farmFixtureNow);
    });

    test('a new session reads the stored copy while it is young', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      await service().matrix(PenguinServer.kr);
      expect(await store.read('penguin/kr.json'), isNotNull);

      now = farmFixtureNow.add(const Duration(hours: 3, minutes: 59));
      final matrix = await service().matrix(PenguinServer.kr);

      expect(httpClient.requestedUris, [krUri]);
      expect(matrix.rows, hasLength(49));
      expect(matrix.fetchedAt, farmFixtureNow);
    });

    test('an old copy is downloaded again', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      final farming = service();
      await farming.matrix(PenguinServer.kr);

      now = farmFixtureNow.add(const Duration(hours: 4));
      final matrix = await farming.matrix(PenguinServer.kr);

      expect(httpClient.requestedUris, [krUri, krUri]);
      expect(matrix.fetchedAt, now);
    });

    test('an old copy still serves when the download fails', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      await service().matrix(PenguinServer.kr);

      now = farmFixtureNow.add(const Duration(days: 2));
      httpClient = FakeHttpClient();
      final farming = service();
      final matrix = await farming.matrix(PenguinServer.kr);

      expect(httpClient.requestedUris, [krUri]);
      expect(matrix.fetchedAt, farmFixtureNow);

      // An asked-for download reports its failure instead.
      await expectLater(
        farming.matrix(PenguinServer.kr, refresh: true),
        throwsA(isA<NetworkFailure>()),
      );
    });

    test('refresh downloads a young copy again', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      final farming = service();
      await farming.matrix(PenguinServer.kr);

      now = farmFixtureNow.add(const Duration(minutes: 5));
      final matrix = await farming.matrix(PenguinServer.kr, refresh: true);

      expect(httpClient.requestedUris, [krUri, krUri]);
      expect(matrix.fetchedAt, now);
      expect(
        identical(await farming.matrix(PenguinServer.kr), matrix),
        isTrue,
      );
    });

    test('fails without a copy and without a network', () async {
      await expectLater(
        service().matrix(PenguinServer.kr),
        throwsA(isA<NetworkFailure>()),
      );
    });

    test('an answer that is no matrix is a parse failure', () async {
      httpClient.registerText(krUri, '<html>maintenance</html>');
      await expectLater(
        service().matrix(PenguinServer.kr),
        throwsA(isA<ParseFailure>()),
      );
      expect(await store.read('penguin/kr.json'), isNull);
    });

    test('a damaged stored copy is replaced', () async {
      await store.write('penguin/kr.json', utf8.encode('{"v":1,"rows":'));
      httpClient.registerText(krUri, loadFarmMatrixBody());

      final matrix = await service().matrix(PenguinServer.kr);

      expect(httpClient.requestedUris, [krUri]);
      expect(matrix.rows, hasLength(49));
      final stored = jsonDecode(
        utf8.decode((await store.read('penguin/kr.json'))!),
      );
      expect(PenguinMatrix.tryFromJson(stored, PenguinServer.kr), isNotNull);
    });

    test('servers are kept apart', () async {
      httpClient.registerText(krUri, loadFarmMatrixBody());
      final farming = service();
      await farming.matrix(PenguinServer.kr);

      await expectLater(
        farming.matrix(PenguinServer.cn),
        throwsA(isA<NetworkFailure>()),
      );
      expect(
        httpClient.requestedUris.last,
        CachedFarmingService.matrixUri(PenguinServer.cn),
      );
    });

    test('the matrix with closed zones is a copy of its own', () async {
      final closed = CachedFarmingService.matrixUri(
        PenguinServer.kr,
        closedZones: true,
      );
      expect(
        closed.toString(),
        'https://penguin-stats.io/PenguinStats/api/v2/result/matrix'
        '?server=KR&show_closed_zones=true',
      );
      expect(
        CachedFarmingService.blobKey(PenguinServer.cn, closedZones: true),
        'penguin/cn_closed.json',
      );
      httpClient
        ..registerText(krUri, loadFarmMatrixBody())
        ..registerText(
          closed,
          '{"matrix":[{"stageId":"act12d0_06","itemId":"30013",'
          '"times":6586,"quantity":5103,"start":1598342400000,'
          '"end":1599508800000}]}',
        );
      final farming = service();

      final usual = await farming.matrix(PenguinServer.kr);
      final withClosed =
          await farming.matrix(PenguinServer.kr, closedZones: true);

      expect(httpClient.requestedUris, [krUri, closed]);
      expect(usual.rows, hasLength(49));
      expect(withClosed.rows.single.stageId, 'act12d0_06');
      expect(
        await store.read(
          CachedFarmingService.blobKey(PenguinServer.kr, closedZones: true),
        ),
        isNotNull,
      );
      // Neither answers for the other.
      expect((await farming.matrix(PenguinServer.kr)).rows, hasLength(49));
      expect(httpClient.requestedUris, hasLength(2));
    });

    test('closed zones are kept for a day', () async {
      final closed = CachedFarmingService.matrixUri(
        PenguinServer.kr,
        closedZones: true,
      );
      httpClient.registerText(closed, loadFarmMatrixBody());
      await service().matrix(PenguinServer.kr, closedZones: true);

      now = now.add(farmMatrixMaxAge * 2);
      await service().matrix(PenguinServer.kr, closedZones: true);
      expect(httpClient.requestedUris, hasLength(1));

      now = now.add(farmClosedMatrixMaxAge);
      await service().matrix(PenguinServer.kr, closedZones: true);
      expect(httpClient.requestedUris, hasLength(2));
    });
  });

  group('gameWeekday', () {
    test('the game day starts at 04:00 server time', () {
      // Saturday 03:59 and 04:00 in Korea (UTC+9).
      expect(gameWeekday(DateTime.utc(2026, 12, 25, 18, 59), RegionCode.kr), 5);
      expect(gameWeekday(DateTime.utc(2026, 12, 25, 19), RegionCode.kr), 6);
      expect(gameWeekday(DateTime.utc(2026, 12, 25, 19), RegionCode.jp), 6);
      // China and Taiwan are an hour behind them.
      expect(gameWeekday(DateTime.utc(2026, 12, 25, 19), RegionCode.cn), 5);
      expect(gameWeekday(DateTime.utc(2026, 12, 25, 20), RegionCode.tw), 6);
      // The global server runs on UTC-7: its Saturday starts at 11:00 UTC.
      expect(gameWeekday(DateTime.utc(2026, 12, 26, 10, 59), RegionCode.en), 5);
      expect(gameWeekday(DateTime.utc(2026, 12, 26, 11), RegionCode.en), 6);
      // Sunday is 7, Monday 1.
      expect(gameWeekday(DateTime.utc(2026, 12, 27, 12), RegionCode.kr), 7);
      expect(gameWeekday(DateTime.utc(2026, 12, 28, 12), RegionCode.kr), 1);
    });

    test('a local time is read as the moment it is', () {
      final utc = DateTime.utc(2026, 12, 25, 19);
      expect(gameWeekday(utc.toLocal(), RegionCode.kr), 6);
    });
  });

  group('nextGameDayStart', () {
    test('is the next 04:00 on the server', () {
      // Friday 21:00 in Korea: Saturday 04:00 there.
      expect(
        nextGameDayStart(farmFixtureNow, RegionCode.kr),
        DateTime.utc(2026, 12, 25, 19),
      );
      expect(
        nextGameDayStart(farmFixtureNow, RegionCode.cn),
        DateTime.utc(2026, 12, 25, 20),
      );
      // Friday 05:00 on the global server, an hour into its game day.
      expect(
        nextGameDayStart(farmFixtureNow, RegionCode.en),
        DateTime.utc(2026, 12, 26, 11),
      );
    });

    test('at the start of a day it is the next one', () {
      expect(
        nextGameDayStart(DateTime.utc(2026, 12, 25, 18, 59), RegionCode.kr),
        DateTime.utc(2026, 12, 25, 19),
      );
      // Across the end of the year too.
      expect(
        nextGameDayStart(DateTime.utc(2026, 12, 31, 19), RegionCode.kr),
        DateTime.utc(2027, 1, 1, 19),
      );
    });
  });

  group('FarmingTable', () {
    late FarmingTable table;

    setUp(() => table = buildFarmTable());

    List<String> codes(Iterable<FarmStageRow> rows) =>
        [for (final row in rows) row.stage.code];

    test('lists what operators are raised with, in the depot order', () {
      expect(
        [for (final material in table.materials) material.item.itemId],
        [
          '4001',
          '2004',
          '2001',
          '3303',
          '3302',
          '3301',
          'mod_unlock_token',
          'mod_update_token_1',
          '30115',
          '30013',
          '30012',
          '30011',
          '3253',
          '3252',
          '3251',
        ],
      );
      // Pure gold, the chip catalyst and what only a recipe takes raise
      // nobody.
      for (final id in ['3003', '32001', '30014', '30044', '3241']) {
        expect(table.materials.any((m) => m.item.itemId == id), isFalse);
      }
    });

    test('kinds and tiers come from the item data', () {
      FarmMaterial of(String id) => table.material(id)!;
      expect(of('4001').kind, FarmMaterialKind.currency);
      expect(of('2004').kind, FarmMaterialKind.exp);
      expect(of('3303').kind, FarmMaterialKind.skill);
      expect(of('mod_unlock_token').kind, FarmMaterialKind.module);
      expect(of('3253').kind, FarmMaterialKind.chip);
      expect(of('32001').kind, FarmMaterialKind.chip);
      expect(of('30013').kind, FarmMaterialKind.material);
      expect(of('30013').tier, 3);
      expect(of('30115').tier, 5);
    });

    test('ranks the stages of a material by sanity per item', () {
      final cluster = table.material('30013')!;

      expect(codes(cluster.stages), ['RI-6', '10-6', '10-6', '6-5']);
      final best = cluster.stages.first;
      expect(best.penguinStageId, 'act12d0_06_perm');
      expect(best.stage.stageId, 'act12d0_06');
      expect(best.stage.zoneName, '대족장의 길');
      expect(best.samples, 105);
      expect(best.sanityPerItem, closeTo(27.63, 0.005));
      expect(best.dropRate, closeTo(0.543, 0.0005));
      expect(best.permanent, isTrue);
      expect(best.tough, isFalse);
      expect(best.schedule, isNull);

      // The Adverse Environment variant shares the code of its stage.
      final tough = cluster.stages[1];
      expect(tough.stage.stageId, 'tough_10-05');
      expect(tough.tough, isTrue);
      expect(tough.sanityPerItem, closeTo(27.73, 0.005));
      expect(cluster.stages[2].tough, isFalse);
      expect(cluster.stages[2].sanityPerItem, closeTo(28.12, 0.005));
    });

    test('battle records: LS-6 costs 9 sanity per advanced record', () {
      final record = table.material('2004')!;

      expect(codes(record.stages), ['LS-6', 'LS-5', 'LS-4']);
      final best = record.stages.first;
      expect(best.sanityPerItem, closeTo(9.0, 0.005));
      expect(best.dropRate, closeTo(4, 0.001));
      // Tactical Drill opens every day: no schedule to show.
      expect(best.schedule, isNull);
    });

    test('drops rows of ended periods, pseudo stages and unknown ids', () {
      final orirock = table.material('30011')!;
      // 14-3 only has a period that ended in 2024; 4-6 is not in the
      // trimmed region.
      expect(codes(orirock.stages), isNot(contains('14-3')));
      expect(
        orirock.stages.map((row) => row.penguinStageId),
        isNot(contains('main_04-06')),
      );
      expect(
        table.material('30013')!.stages.map((row) => row.penguinStageId),
        isNot(contains('randomMaterial_4')),
      );
      expect(table.material('furni'), isNull);

      // The same row counts while its period runs.
      final then = buildFarmTable(now: DateTime.utc(2024, 11, 5));
      final row = then
          .material('30011')!
          .stages
          .singleWhere((row) => row.stage.code == '14-3');
      expect(row.permanent, isFalse);
      expect(row.closesAt, DateTime.utc(2024, 11, 13, 19));
      expect(
        codes(then.material('30011')!.ranked(permanentOnly: true)),
        isNot(contains('14-3')),
      );
    });

    test('a permanent copy of a ticket stage has an unknown cost', () {
      final cube = table.material('30012')!;

      // The event's OF-F3 took tickets; the copy that stayed costs sanity
      // (15 in the game's retro_table, which the snapshot does not carry).
      final copy = cube.stages.last;
      expect(copy.penguinStageId, 'a003_f03_perm');
      expect(copy.stage.code, 'OF-F3');
      expect(copy.stage.apCost, lessThanOrEqualTo(0));
      expect(copy.permanentCopy, isTrue);
      expect(copy.costUnknown, isTrue);
      expect(copy.sanityPerItem, isNull);
      expect(copy.dropRate, closeTo(0.211, 0.0005));
    });

    test('a permanent copy is counted with the cost of its event stage', () {
      final rows = table.material('30013')!.stages;

      expect(rows.first.penguinStageId, 'act12d0_06_perm');
      expect(rows.first.permanentCopy, isTrue);
      expect(rows.first.costUnknown, isFalse);
      expect(rows.skip(1).any((row) => row.permanentCopy), isFalse);
    });

    test('record costs replace the cost of the event', () {
      final known = buildFarmTable(
        events: EventsData(recordCosts: const {'a003_f03': 15}),
      );

      final cube = known.material('30012')!;
      final copy = cube.stages.firstWhere(
        (row) => row.penguinStageId == 'a003_f03_perm',
      );
      expect(copy.sanityCost, 15);
      expect(copy.costUnknown, isFalse);
      expect(copy.eventCost, isFalse);
      expect(copy.sanityPerItem, closeTo(15 * 57 / 12, 0.001));

      // The table names the copies with another cost; the rest is as it was
      // in the event, and no longer a guess.
      final other = known.material('30013')!.stages.first;
      expect(other.penguinStageId, 'act12d0_06_perm');
      expect(other.sanityCost, 15);
      expect(other.eventCost, isFalse);
      expect(
        table.material('30013')!.stages.first.eventCost,
        isTrue,
        reason: 'without the table the cost is the event\'s',
      );

      // Only copies: the stage of the event keeps its own cost.
      final mainline = cube.stages.firstWhere(
        (row) => row.penguinStageId == 'main_01-07',
      );
      expect(mainline.recordCost, isNull);
      expect(mainline.sanityCost, 6);
    });

    group('the stages of an event, whose rows have no end', () {
      FarmMaterial cluster(String stageId, EventsData? events) =>
          buildFarmTable(
            events: events,
            matrix: farmMatrixWithEvent(
              times: 9482,
              quantity: 7450,
              stageId: stageId,
            ),
          ).material('30013')!;
      FarmStageRow? rowOf(FarmMaterial material, String stageId) =>
          material.stages
              .where((row) => row.penguinStageId == stageId)
              .firstOrNull;

      for (final stageId in ['act12d0_06', 'act12d0_06_rep']) {
        test('$stageId closes with the event that runs in the region', () {
          final material = cluster(stageId, farmEvents());
          final row = rowOf(material, stageId)!;

          expect(row.stage.code, 'RI-6');
          expect(row.permanentCopy, isFalse);
          expect(row.sanityPerItem, closeTo(15 * 9482 / 7450, 0.001));
          expect(row.closesAt, DateTime.utc(2026, 12, 30, 12));
          expect(row.permanent, isFalse);
          expect(material.stages.first, same(row));
          expect(
            material.ranked(permanentOnly: true).first.penguinStageId,
            'act12d0_06_perm',
          );
        });

        test('$stageId is no stage here once the event is over', () {
          final material = cluster(stageId, farmEvents(ended: true));
          expect(rowOf(material, stageId), isNull);
          expect(material.stages.first.penguinStageId, 'act12d0_06_perm');
        });
      }

      test('without the pack a rerun is left out, a first run is limited', () {
        expect(
          rowOf(cluster('act12d0_06_rep', null), 'act12d0_06_rep'),
          isNull,
        );
        final row = rowOf(cluster('act12d0_06', null), 'act12d0_06')!;
        expect(row.permanent, isFalse);
        expect(row.closesAt, isNull);
      });

      test('a mode that stays is permanent', () {
        final mode = EventsData(
          events: [
            EventEntry(
              id: 'act12d0',
              name: 'mode',
              kind: EventKind.special,
              type: 'T',
              startTime: DateTime.utc(2026).millisecondsSinceEpoch ~/ 1000,
              endTime: DateTime.utc(2099).millisecondsSinceEpoch ~/ 1000,
              zones: const [EventZone(zoneId: 'act6sre_zone1')],
            ),
          ],
        );
        final row = rowOf(cluster('act12d0_06', mode), 'act12d0_06')!;
        expect(row.permanent, isTrue);
        expect(row.closesAt, isNull);
      });

      test('the table is out of date when an event ends', () {
        final end = DateTime.utc(2026, 12, 30, 12);
        final last = buildFarmTable(
          events: farmEvents(),
          now: end.subtract(const Duration(hours: 1)),
        );
        // Its last second still counts.
        expect(last.nextChange, end.add(const Duration(seconds: 1)));
      });
    });

    test('a running ticket stage costs no sanity: last, and not unknown', () {
      final running = buildFarmTable(
        matrix: PenguinMatrix(
          server: PenguinServer.kr,
          fetchedAt: farmFixtureFetchedAt,
          rows: const [
            PenguinMatrixEntry(
              stageId: 'a003_f03',
              itemId: '30012',
              quantity: 90,
              times: 100,
              dropRate: 0.9,
            ),
            PenguinMatrixEntry(
              stageId: 'main_01-07',
              itemId: '30012',
              quantity: 5,
              times: 4,
              dropRate: 1.25,
            ),
          ],
        ),
      );

      final cube = running.material('30012')!;
      expect(codes(cube.stages), ['1-7', 'OF-F3']);
      expect(cube.stages.last.sanityPerItem, isNull);
      expect(cube.stages.last.permanentCopy, isFalse);
      expect(cube.stages.last.costUnknown, isFalse);
    });

    test('changes with the game day, a drop period or an all-open period', () {
      expect(table.nextChange, DateTime.utc(2026, 12, 25, 19));

      // The drop period of 14-3 ends, at the start of that game day too.
      final event = buildFarmTable(now: DateTime.utc(2024, 11, 13, 18));
      expect(event.nextChange, DateTime.utc(2024, 11, 13, 19));
      // One that ends in the middle of a game day comes first.
      final periodEnd = DateTime.utc(2026, 12, 25, 15);
      final closing = buildFarmTable(
        matrix: PenguinMatrix(
          server: PenguinServer.kr,
          fetchedAt: farmFixtureFetchedAt,
          rows: [
            PenguinMatrixEntry(
              stageId: 'main_01-07',
              itemId: '30012',
              quantity: 5,
              times: 4,
              dropRate: 1.25,
              end: periodEnd.millisecondsSinceEpoch,
            ),
          ],
        ),
      );
      expect(closing.nextChange, periodEnd);

      // Period 29 opens every zone from 2026-12-10 16:00 in Korea.
      final before = buildFarmTable(now: DateTime.utc(2026, 12, 10));
      expect(before.nextChange, DateTime.utc(2026, 12, 10, 7));
    });

    test('the minimum sample count hides thin rows', () {
      final cube = table.material('30012')!;

      // One reported clear of GT-1 dropped two.
      expect(cube.stages.first.stage.code, 'GT-1');
      expect(cube.stages.first.samples, 1);
      expect(cube.stages.first.sanityPerItem, 4.5);

      final ranked = cube.ranked(minSamples: 100);
      expect(codes(ranked), ['1-7', 'S2-12', '10-6', '10-6']);
      expect(ranked.first.sanityPerItem, closeTo(4.82, 0.005));
      expect(ranked.first.samples, 3413318);
      expect(cube.ranked(minSamples: 100000000), isEmpty);
    });

    test('orders by drop rate on request', () {
      final cube = table.material('30012')!;

      final ranked = cube.ranked(sort: FarmSort.dropRate, minSamples: 50);
      expect(
        codes(ranked),
        ['S2-12', '1-7', '10-6', '10-6', 'OF-F3', 'S2-5'],
      );
      expect(ranked.first.dropRate, closeTo(2.32, 0.005));
      // The Adverse stage drops a little more than its standard one.
      expect(ranked[2].tough, isTrue);
      // The stored order is untouched.
      expect(cube.stages.first.stage.code, 'GT-1');
    });

    test('weekly stages carry their open days', () {
      final skill = table.material('3303')!;
      final best = skill.stages.first;
      expect(best.stage.code, 'CA-5');
      expect(best.sanityPerItem, closeTo(15, 0.005));
      // Aerial Threat: Tuesday, Wednesday, Friday, Sunday.
      expect(best.schedule!.days, [2, 3, 5, 7]);
      expect(best.schedule!.openToday, isTrue);
      expect(best.schedule!.allDaysUntil, isNull);

      final saturday = buildFarmTable(now: DateTime.utc(2026, 12, 26, 12));
      expect(
        saturday.material('3303')!.stages.first.schedule!.openToday,
        isFalse,
      );
    });

    test('LMD has no drop rows: the zone\'s last stage supplies it', () {
      final lmd = table.material('4001')!;

      expect(lmd.stages, isEmpty);
      expect(lmd.supply!.stage.code, 'CE-6');
      expect(lmd.supply!.stage.apCost, 36);
      // Cargo Escort: Tuesday, Thursday, Saturday, Sunday.
      expect(lmd.supply!.schedule!.days, [2, 4, 6, 7]);
      expect(lmd.supply!.schedule!.openToday, isFalse);
      expect(lmd.recipe, isNull);

      final saturday = buildFarmTable(now: DateTime.utc(2026, 12, 26, 12));
      expect(saturday.material('4001')!.supply!.schedule!.openToday, isTrue);
      // Still Friday's game day at 03:00 on Saturday.
      final early = buildFarmTable(now: DateTime.utc(2026, 12, 25, 18));
      expect(early.material('4001')!.supply!.schedule!.openToday, isFalse);
    });

    test('an all-days-open period opens every weekly zone', () {
      // Period 29 of the table: 2026-12-10 to 2026-12-24 (server time).
      final during = buildFarmTable(now: DateTime.utc(2026, 12, 18, 12));
      final schedule = during.material('4001')!.supply!.schedule!;

      expect(gameWeekday(during.now, RegionCode.kr), 5);
      expect(schedule.openToday, isTrue);
      expect(
        schedule.allDaysUntil,
        DateTime.fromMillisecondsSinceEpoch(1798052399000, isUtc: true),
      );
    });

    test('workshop recipes carry LMD and the by-product chance', () {
      final recipe = table.material('30013')!.recipe!;

      expect(recipe.roomId, 'WORKSHOP');
      expect(recipe.roomLevel, 2);
      expect(recipe.count, 1);
      expect(recipe.lmdCost, 200);
      expect(recipe.byproductRate, 0.1);
      expect(recipe.byproductChoices, 6);
      expect(recipe.costs, hasLength(1));
      expect(recipe.costs.single.itemId, '30012');
      expect(recipe.costs.single.count, 5);
      expect(recipe.costs.single.item!.name, '원암 큐브');
    });

    test('a tier 5 material has a recipe and no stage', () {
      final polymer = table.material('30115')!;

      expect(polymer.stages, isEmpty);
      expect(polymer.supply, isNull);
      expect(polymer.recipe!.lmdCost, 400);
      expect(
        [for (final cost in polymer.recipe!.costs) cost.itemId],
        ['30014', '30044', '30054'],
      );
    });

    test('dualchips are made in the factory, without a by-product', () {
      final recipe = table.material('3253')!.recipe!;

      expect(recipe.roomId, 'MANUFACTURE');
      expect(recipe.roomLevel, 3);
      expect(recipe.lmdCost, 0);
      expect(recipe.byproductRate, 0);
      expect(
        [for (final cost in recipe.costs) (cost.itemId, cost.count)],
        [('3252', 2), ('32001', 1)],
      );
    });

    test('battle records from the factory are no recipe', () {
      expect(table.material('2004')!.recipe, isNull);
    });

    test('module data blocks have no source but the obtain text', () {
      final block = table.material('mod_unlock_token')!;

      expect(block.stages, isEmpty);
      expect(block.supply, isNull);
      expect(block.recipe, isNull);
      expect(block.item.obtainApproach, '구매센터, 주간 보상, 이벤트 획득');
    });

    test('a material without statistics keeps the stages the game lists', () {
      // Electrode Unit: episode 17 has no row at Penguin Statistics yet.
      final unit = table.material('31113')!;

      expect(unit.stages, isEmpty);
      expect(unit.supply, isNull);
      // The six-star copy of 17-11 is the same stage.
      expect(unit.listed.single.stage.stageId, 'main_17-10');
      expect(unit.listed.single.stage.code, '17-11');
      expect(unit.listed.single.frequency, 'OFTEN');
      expect(unit.towerStageCount, 0);
    });

    test('listed stages leave out events and the Adverse copy', () {
      final bundle = table.material('30013')!;

      // RI-6 is an event stage; 10-6 is listed twice, standard and Adverse.
      expect(
        [for (final entry in bundle.listed) entry.stage.stageId],
        ['main_10-05', 'main_06-05'],
      );
      // The most frequent drop comes first, the table's order after that.
      final rock = table.material('30011')!;
      expect(
        [for (final entry in rock.listed) entry.stage.code],
        ['S2-5', '0-9'],
      );
    });

    test('module upgrade items count their security service stages', () {
      final memory = table.material('mod_update_token_1')!;

      expect(memory.stages, isEmpty);
      expect(memory.listed, isEmpty);
      expect(memory.towerStageCount, 1);
      expect(table.material('mod_unlock_token')!.towerStageCount, 0);
    });

    test('answers for items nobody is raised with', () {
      final gold = table.material('3003')!;
      expect(gold.stages, isNotEmpty);
      expect(table.material('30014')!.stages, isEmpty);
      expect(table.material('30014')!.recipe!.costs.single.itemId, '30013');
      expect(table.material('no_such_item'), isNull);
    });

    test('without a matrix only supply stages and recipes remain', () {
      final offline = buildFarmTable(withMatrix: false);

      expect(offline.matrix, isNull);
      expect(offline.materials, hasLength(table.materials.length));
      expect(offline.material('30013')!.stages, isEmpty);
      expect(offline.material('30013')!.recipe, isNotNull);
      // What the matrix ranks otherwise falls back to the game's own list.
      expect(offline.material('2004')!.supply!.stage.code, 'LS-6');
      expect(offline.material('3303')!.supply!.stage.code, 'CA-5');
      expect(offline.material('3251')!.supply!.stage.code, 'PR-B-1');
      expect(offline.material('30013')!.listed, hasLength(2));
    });

    test('a matrix of another server keeps only stages the region has', () {
      final rows = [
        const PenguinMatrixEntry(
          stageId: 'main_99-01',
          itemId: '30013',
          quantity: 9,
          times: 10,
          dropRate: 0.9,
        ),
        const PenguinMatrixEntry(
          stageId: 'main_01-07',
          itemId: '30012',
          quantity: 5,
          times: 4,
          dropRate: 1.25,
          start: 1556676000000,
        ),
      ];
      final other = buildFarmTable(
        matrix: PenguinMatrix(
          server: PenguinServer.cn,
          fetchedAt: farmFixtureFetchedAt,
          rows: rows,
        ),
      );

      expect(other.material('30013')!.stages, isEmpty);
      expect(codes(other.material('30012')!.stages), ['1-7']);
    });
  });
}
