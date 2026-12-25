import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/arknights_data_source.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/services/plan_cost_service.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/pack_builder.dart';
import '../../tool/src/region_labels.dart';
import '../../tool/src/snapshot_builder.dart';
import '../support/fake_http_client.dart';
import '../support/pack_fixtures.dart';
import '../support/raw_fixtures.dart';

final _previousBase = Uri.parse('https://pages.test/data/');
final _previousManifest = _previousBase.resolve('manifest.json');

void main() {
  late Directory tempRoot;
  late FakeHttpClient http;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('snapshot-builder-test-');
    http = FakeHttpClient();
    await registerRawFixtures(http, RegionCode.kr);
    await registerRawFixtures(http, RegionCode.en);
    await registerRawFixtures(http, RegionCode.cn);
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Future<SnapshotBuildResult> build(
    String name, {
    String? fingerprint,
    List<RegionCode> regions = const [RegionCode.kr],
    // Never the app's registry: the first pack a feature enables would
    // change what these tests download and write.
    List<PackSpec<Object?>> packs = const [],
  }) {
    return SnapshotBuilder(
      httpClient: http,
      outDir: Directory('${tempRoot.path}/$name'),
      fingerprint: fingerprint,
      log: (_) {},
      packs: packs,
    ).build(regions: regions, previousManifestUri: _previousManifest);
  }

  Future<RegionSnapshot> readSnapshot(String name, RegionCode region) async {
    final file = File(
      '${tempRoot.path}/$name/'
      '${PublishedData.snapshotPath(RegionSnapshot.schemaVersion, region)}',
    );
    return RegionSnapshot.fromJson(
      jsonDecode(await file.readAsString()) as Map<String, Object?>,
    );
  }

  /// Serves the output of [name] as the previously published site.
  Future<void> serveAsPrevious(String name) async {
    final out = Directory('${tempRoot.path}/$name');
    await for (final entity in out.list(recursive: true)) {
      if (entity is! File) {
        continue;
      }
      final relative = entity.uri.path.substring(out.uri.path.length);
      if (relative == PublishedData.manifestFile) {
        http.registerText(
          _previousBase.resolve(relative),
          await entity.readAsString(),
        );
      } else {
        http.registerBytes(
          _previousBase.resolve(relative),
          await entity.readAsBytes(),
        );
      }
    }
  }

  bool requestedTables([RegionCode region = RegionCode.kr]) =>
      http.requestedUris.contains(
        region.descriptor.tableUri(ArknightsDataSource.characterTableFile),
      );

  test('generates every region without a previous manifest', () async {
    final result = await build('first', fingerprint: 'f1');

    expect(result.regions.single.outcome, RegionBuildOutcome.generated);
    expect(result.manifest.fingerprint, 'f1');
    final manifest = File('${tempRoot.path}/first/manifest.json');
    expect(await manifest.exists(), isTrue);
    final snapshot = File(
      '${tempRoot.path}/first/'
      '${PublishedData.snapshotPath(RegionSnapshot.schemaVersion, RegionCode.kr)}',
    );
    expect(
      await snapshot.length(),
      result.manifest.regions[RegionCode.kr]!.snapshot.bytes,
    );
  });

  test('copies an unchanged region from the previous site', () async {
    final snapshotPath =
        PublishedData.snapshotPath(RegionSnapshot.schemaVersion, RegionCode.kr);
    final first = await build('first', fingerprint: 'f1');
    await serveAsPrevious('first');
    http.requestedUris.clear();

    final second = await build('second', fingerprint: 'f1');

    expect(second.regions.single.outcome, RegionBuildOutcome.reused);
    expect(requestedTables(), isFalse);
    expect(
      second.manifest.regions[RegionCode.kr]!.toJson(),
      first.manifest.regions[RegionCode.kr]!.toJson(),
    );
    expect(
      await File('${tempRoot.path}/second/$snapshotPath').readAsBytes(),
      await File('${tempRoot.path}/first/$snapshotPath').readAsBytes(),
    );
  });

  test('regenerates when the generator fingerprint changed', () async {
    await build('first', fingerprint: 'f1');
    await serveAsPrevious('first');
    http.requestedUris.clear();

    final second = await build('second', fingerprint: 'f2');

    expect(second.regions.single.outcome, RegionBuildOutcome.generated);
    expect(requestedTables(), isTrue);
  });

  test('regenerates when the upstream version changed', () async {
    await build('first', fingerprint: 'f1');
    await serveAsPrevious('first');
    http.registerText(
      RegionCode.kr.descriptor.dataVersionUri,
      'VersionControl:68.3.0\n',
    );

    final second = await build('second', fingerprint: 'f1');

    expect(second.regions.single.outcome, RegionBuildOutcome.generated);
    expect(second.manifest.regions[RegionCode.kr]!.versionControl, '68.3.0');
  });

  test('keeps the previous copy when generation fails', () async {
    await build('first', fingerprint: 'f1');
    await serveAsPrevious('first');
    http
      ..registerText(
        RegionCode.kr.descriptor.dataVersionUri,
        'VersionControl:68.3.0\n',
      )
      ..registerText(
        RegionCode.kr.descriptor.tableUri(ArknightsDataSource.itemTableFile),
        'not json',
      );

    final second = await build('second', fingerprint: 'f1');

    expect(second.regions.single.outcome, RegionBuildOutcome.keptPrevious);
    expect(second.hasFailures, isFalse);
    expect(second.manifest.regions[RegionCode.kr]!.versionControl, '68.2.0');
  });

  test('reports a failure without a previous copy', () async {
    http.registerText(
      RegionCode.kr.descriptor.tableUri(ArknightsDataSource.itemTableFile),
      'not json',
    );

    final result = await build('first', fingerprint: 'f1');

    expect(result.regions.single.outcome, RegionBuildOutcome.failed);
    expect(result.hasFailures, isTrue);
    expect(result.manifest.regions, isEmpty);
  });

  group('an unchanged snapshot from a changed generator', () {
    final snapshotPath =
        PublishedData.snapshotPath(RegionSnapshot.schemaVersion, RegionCode.kr);

    test('keeps the previous entry and bytes', () async {
      final first = await build('first', fingerprint: 'f1');
      await serveAsPrevious('first');
      http.requestedUris.clear();

      final second = await build('second', fingerprint: 'f2');

      final report = second.regions.single;
      expect(report.outcome, RegionBuildOutcome.generated);
      expect(report.contentUnchanged, isTrue);
      expect(requestedTables(), isTrue);
      expect(second.manifest.fingerprint, 'f2');
      expect(
        second.manifest.regions[RegionCode.kr]!.toJson(),
        first.manifest.regions[RegionCode.kr]!.toJson(),
      );
      expect(
        await File('${tempRoot.path}/second/$snapshotPath').readAsBytes(),
        await File('${tempRoot.path}/first/$snapshotPath').readAsBytes(),
      );
      // The previous file itself was not needed for that.
      expect(
        http.requestedUris,
        isNot(contains(_previousBase.resolve(snapshotPath))),
      );

      // With the new fingerprint published, the next run copies as usual.
      await serveAsPrevious('second');
      final third = await build('third', fingerprint: 'f2');
      expect(third.regions.single.outcome, RegionBuildOutcome.reused);
      expect(third.regions.single.contentUnchanged, isFalse);
    });

    test('is written anew when the content differs', () async {
      final first = await build('first', fingerprint: 'f1');
      await serveAsPrevious('first');
      // The same versions, another operator: what a normalizer fix does.
      await registerRawFixtures(
        http,
        RegionCode.kr,
        extraOperators: const [ExtraOperator(id: 'char_900_a', name: 'A')],
      );

      final second = await build('second', fingerprint: 'f2');

      final report = second.regions.single;
      expect(report.outcome, RegionBuildOutcome.generated);
      expect(report.contentUnchanged, isFalse);
      final entry = second.manifest.regions[RegionCode.kr]!;
      final previous = first.manifest.regions[RegionCode.kr]!;
      expect(entry.snapshot.sha256, isNot(previous.snapshot.sha256));
      expect(entry.operatorCount, previous.operatorCount + 1);
      final bytes =
          await File('${tempRoot.path}/second/$snapshotPath').readAsBytes();
      expect(crypto.sha256.convert(bytes).toString(), entry.snapshot.sha256);
    });

    test('is not assumed without a previous site', () async {
      final result = await build('first', fingerprint: 'f1');

      expect(result.regions.single.contentUnchanged, isFalse);
    });
  });

  group('packs', () {
    late TestPackSpec spec;

    setUp(() {
      spec = TestPackSpec();
      http.registerText(
        RegionCode.kr.descriptor.tableUri(testPackTable),
        jsonEncode({
          'values': {'a': 1},
        }),
      );
    });

    Future<Map<String, Object?>> manifestJson(String name) async => jsonDecode(
          await File('${tempRoot.path}/$name/manifest.json').readAsString(),
        ) as Map<String, Object?>;

    test('without an enabled spec the site is what it was', () async {
      final result = await build(
        'first',
        fingerprint: 'f1',
        packs: [TestPackSpec(enabled: false), const StubPackSpec('events')],
      );

      expect(result.packs, isEmpty);
      expect(result.hasPackFailures, isFalse);
      expect(result.manifest.packs, isEmpty);
      expect((await manifestJson('first')).keys, [
        'formatVersion',
        'generatedAt',
        'fingerprint',
        'regions',
      ]);
      expect(Directory('${tempRoot.path}/first/packs').existsSync(), isFalse);
      expect(
        http.requestedUris,
        isNot(contains(RegionCode.kr.descriptor.tableUri(testPackTable))),
      );
    });

    test('are built after the region and listed in the manifest', () async {
      final result = await build('first', packs: [spec]);

      expect(result.regions.single.outcome, RegionBuildOutcome.generated);
      final report = result.packs.single;
      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.region, RegionCode.kr);
      final entry = result.manifest.packs[RegionCode.kr]!['test_pack']!;
      expect(entry.versionControl, '68.2.0');
      expect(entry.files['']!.path, 'packs/kr/test_pack.json');
      expect(
        await File('${tempRoot.path}/first/packs/kr/test_pack.json').length(),
        entry.files['']!.bytes,
      );
      final written = PublishedManifest.fromJson(await manifestJson('first'));
      expect(
        written.packs[RegionCode.kr]!['test_pack']!.toJson(),
        entry.toJson(),
      );
    });

    test('get the tables the snapshot already downloaded', () async {
      const itemIds = _ItemIdsSpec();

      final result = await build('first', packs: [itemIds]);

      expect(result.packs.single.outcome, PackBuildOutcome.generated);
      final envelope = jsonDecode(
        await File('${tempRoot.path}/first/packs/kr/item_ids.json')
            .readAsString(),
      ) as Map<String, Object?>;
      expect(envelope['data'], {
        'ids': ['30012', 'mod_unlock_token'],
      });
      expect(
        http.requestedUris.where(
          (uri) =>
              uri ==
              RegionCode.kr.descriptor
                  .tableUri(ArknightsDataSource.itemTableFile),
        ),
        hasLength(1),
      );
    });

    test('a throwing spec leaves the region as it is', () async {
      spec.throwOnNormalize = true;
      final plain = await build('plain', fingerprint: 'f1');

      final result = await build('first', fingerprint: 'f1', packs: [spec]);

      final report = result.regions.single;
      expect(report.outcome, RegionBuildOutcome.generated);
      expect(report.error, isNull);
      expect(result.hasFailures, isFalse);
      expect(result.hasPackFailures, isTrue);
      expect(result.packs.single.outcome, PackBuildOutcome.failed);
      expect(result.packs.single.message, contains('told to fail'));
      expect(result.manifest.packs, isEmpty);
      expect((await manifestJson('first')).containsKey('packs'), isFalse);

      // The same entry as without the pack (but for the time it was built),
      // and it still describes the file.
      final entry = result.manifest.regions[RegionCode.kr]!;
      Map<String, Object?> stable(PublishedRegion entry) => entry.toJson()
        ..remove('fetchedAt')
        ..remove('files');
      expect(stable(entry), stable(plain.manifest.regions[RegionCode.kr]!));
      final bytes = await File(
        '${tempRoot.path}/first/${entry.snapshot.path}',
      ).readAsBytes();
      expect(entry.snapshot.bytes, bytes.length);
      expect(entry.snapshot.sha256, crypto.sha256.convert(bytes).toString());
    });

    test('are reused on their own terms, whatever the fingerprint', () async {
      await build('first', fingerprint: 'f1', packs: [spec]);
      await serveAsPrevious('first');
      http.requestedUris.clear();

      final same = await build('second', fingerprint: 'f1', packs: [spec]);
      expect(same.regions.single.outcome, RegionBuildOutcome.reused);
      expect(same.packs.single.outcome, PackBuildOutcome.reused);

      final changed = await build('third', fingerprint: 'f2', packs: [spec]);
      expect(changed.regions.single.outcome, RegionBuildOutcome.generated);
      expect(changed.packs.single.outcome, PackBuildOutcome.reused);
      expect(spec.normalizeCalls, 1);
      expect(
        changed.manifest.packs[RegionCode.kr]!['test_pack']!.toJson(),
        same.manifest.packs[RegionCode.kr]!['test_pack']!.toJson(),
      );
      expect(
        await File('${tempRoot.path}/third/packs/kr/test_pack.json')
            .readAsBytes(),
        await File('${tempRoot.path}/first/packs/kr/test_pack.json')
            .readAsBytes(),
      );
    });

    test('are built even when the snapshot fails', () async {
      http.registerText(
        RegionCode.kr.descriptor.tableUri(ArknightsDataSource.itemTableFile),
        'not json',
      );

      final result = await build('first', packs: [spec]);

      expect(result.regions.single.outcome, RegionBuildOutcome.failed);
      expect(result.hasFailures, isTrue);
      expect(result.manifest.regions, isEmpty);
      expect(result.packs.single.outcome, PackBuildOutcome.generated);
      expect(result.manifest.packs[RegionCode.kr]!.keys, ['test_pack']);
    });

    test('are built for every requested region', () async {
      for (final region in [RegionCode.en, RegionCode.cn]) {
        http.registerText(
          region.descriptor.tableUri(testPackTable),
          jsonEncode({
            'values': {region.value: 1},
          }),
        );
      }

      final result = await build(
        'first',
        regions: [RegionCode.cn, RegionCode.kr],
        packs: [spec],
      );

      expect(
        result.packs.map((report) => '${report.region.value}/${report.packId}'),
        ['cn/test_pack', 'kr/test_pack'],
      );
      expect(result.manifest.packs.keys, [RegionCode.cn, RegionCode.kr]);
      // EN is only read as a source of operators: no pack for it.
      expect(
        Directory('${tempRoot.path}/first/packs/en').existsSync(),
        isFalse,
      );
    });
  });

  group('unreleased operators', () {
    setUp(() async {
      // A (older) is out on EN and CN, B (newer) only on CN; KR has neither.
      await registerRawFixtures(
        http,
        RegionCode.cn,
        extraOperators: const [
          ExtraOperator(
            id: 'char_900_a',
            name: 'A-CN',
            itemId: '39001',
            itemName: 'Stone-CN',
          ),
          ExtraOperator(
            id: 'char_901_b',
            name: 'B-CN',
            itemId: '39002',
            itemName: 'Gem-CN',
            withToken: true,
          ),
        ],
      );
      await registerRawFixtures(
        http,
        RegionCode.en,
        extraOperators: const [
          ExtraOperator(
            id: 'char_900_a',
            name: 'A-EN',
            itemId: '39001',
            itemName: 'Stone-EN',
          ),
        ],
      );
    });

    test('are added from EN before CN, newest first', () async {
      final result = await build(
        'first',
        regions: [RegionCode.cn, RegionCode.kr, RegionCode.en],
      );
      expect(result.hasFailures, isFalse);

      final kr = await readSnapshot('first', RegionCode.kr);
      expect(
        kr.operators.map((o) => '${o.name}:${o.unreleasedSource}'),
        [
          'B-CN:cn',
          'A-EN:en',
          'Bravo:null',
          'Amiya:null',
          'Alpha:null',
        ],
      );
      expect(kr.unreleasedSourceVersions, {'en': '68.2.0', 'cn': '68.2.0'});
      expect(
        result.manifest.regions[RegionCode.kr]!.unreleasedSourceVersions,
        {'en': '68.2.0', 'cn': '68.2.0'},
      );

      // EN borrows only from CN; CN has nothing to borrow.
      final en = await readSnapshot('first', RegionCode.en);
      expect(
        en.operators.map((o) => '${o.name}:${o.unreleasedSource}').take(2),
        ['B-CN:cn', 'A-EN:null'],
      );
      expect(en.unreleasedSourceVersions, {'cn': '68.2.0'});
      final cn = await readSnapshot('first', RegionCode.cn);
      expect(cn.operators.where((o) => o.isUnreleased), isEmpty);
      expect(cn.unreleasedSourceVersions, isEmpty);
      expect(
        [for (final report in result.regions) report.unreleasedCounts],
        [
          <String, int>{},
          {'cn': 1, 'en': 1},
          {'cn': 1},
        ],
      );
    });

    test('bring the items and terms they need', () async {
      await build('first', regions: [RegionCode.kr]);
      final kr = await readSnapshot('first', RegionCode.kr);

      final items = {for (final item in kr.items) item.itemId: item};
      expect(items['39001']!.name, 'Stone-EN');
      expect(items['39001']!.unreleasedSource, 'en');
      expect(items['39002']!.name, 'Gem-CN');
      expect(items['39002']!.unreleasedSource, 'cn');
      for (final id in ['39001', '39002']) {
        expect(items[id]!.stageDropList, isEmpty);
        expect(items[id]!.buildingProductList, isEmpty);
      }
      expect(items['30012']!.unreleasedSource, isNull);
      expect(items['30012']!.stageDropList, isNotEmpty);

      // The trait's term and the term that one links, from the source.
      expect(kr.terms['ba.char_900_a'], 'Like <\$ba.char_900_a.more>more</>');
      expect(kr.terms['ba.char_900_a.more'], 'Even more');
      expect(kr.terms['ba.char_901_b.more'], 'Even more');

      // A borrowed operator keeps its summon and the term the summon links.
      final b = kr.operators.firstWhere((o) => o.id == 'char_901_b');
      expect(b.tokens.single.detail.name, 'B-CN Summon');
      expect(b.tokens.single.forAllSkills, isTrue);
      expect(kr.terms['ba.char_901_b.token'], 'Summon term');
      expect(kr.operators.where((o) => o.id.startsWith('token_')), isEmpty);

      // Plan costs of a borrowed operator resolve the borrowed item.
      const costs = DartPlanCostService();
      final operator = kr.operators.firstWhere((o) => o.id == 'char_900_a');
      final plan = costs.createDefaultPlanOperator(operator);
      final breakdown = costs.calculatePlanCostsWithItems(
        operator,
        plan,
        items,
      );
      expect(breakdown.valid, isTrue);
      final expanded = costs.expandPlanMaterials(
        breakdown.materials,
        const BuildingFormulaBundle(),
        items,
      );
      expect(
        expanded.where((m) => m.id == '39001').map((m) => m.name),
        ['Stone-EN'],
      );
    });

    test("cost their items under the region's names", () async {
      // CN calls the fixture material 30012 differently.
      await registerRawFixtures(
        http,
        RegionCode.cn,
        extraOperators: const [
          ExtraOperator(
            id: 'char_902_c',
            name: 'C-CN',
            itemId: '30012',
            itemName: 'Oriron-CN',
          ),
        ],
      );
      await build('first', regions: [RegionCode.kr]);
      final kr = await readSnapshot('first', RegionCode.kr);

      final operator = kr.operators.first;
      expect(operator.name, 'C-CN');
      final cost = operator.eliteEvolveCosts.expand((costs) => costs).single;
      expect(cost.id, '30012');
      expect(cost.itemName, 'Oriron');
      expect(
        kr.items.where((item) => item.itemId == '30012').single.name,
        'Oriron',
      );
    });

    test("carry the region's names for factions, branches and tags", () async {
      // The same fixtures in three "languages"; B's nation is new on CN.
      await registerRawFixtures(
        http,
        RegionCode.cn,
        labelSuffix: ' (CN)',
        extraOperators: const [
          ExtraOperator(id: 'char_900_a', name: 'A-CN'),
          ExtraOperator(id: 'char_901_b', name: 'B-CN', newFaction: true),
        ],
      );
      await registerRawFixtures(
        http,
        RegionCode.en,
        labelSuffix: ' (EN)',
        extraOperators: const [ExtraOperator(id: 'char_900_a', name: 'A-EN')],
      );
      final result = await build(
        'first',
        regions: [RegionCode.cn, RegionCode.kr, RegionCode.en],
      );
      expect(result.hasFailures, isFalse);

      final kr = await readSnapshot('first', RegionCode.kr);
      final operators = {for (final o in kr.operators) o.id: o};
      final amiya = operators['char_002_amiya']!;
      for (final id in ['char_900_a', 'char_901_b']) {
        final borrowed = operators[id]!;
        expect(borrowed.branch, amiya.branch);
        expect(borrowed.teams, amiya.teams);
        expect(borrowed.tags, amiya.tags);
        expect(borrowed.tags, ['DPS', 'Support']);
      }
      expect(operators['char_900_a']!.nations, amiya.nations);
      expect(operators['char_901_b']!.nations, ['B-CN Nation (CN)']);
      // The borrowed operators' own term is unknown to KR; the rest is not.
      expect(operators['char_900_a']!.baTags, ['A-EN (EN)', 'Slow', 'Stun']);
      expect(operators['char_901_b']!.baTags, ['B-CN (CN)', 'Slow', 'Stun']);
      expect(operators['char_900_a']!.name, 'A-EN');

      // EN borrows B from CN, in English.
      final en = await readSnapshot('first', RegionCode.en);
      final b = en.operators.firstWhere((o) => o.id == 'char_901_b');
      expect(b.branch, 'Core Caster (EN)');
      expect(b.teams, ['Rhodes Island (EN)']);
      expect(b.tags, ['DPS (EN)', 'Support (EN)']);

      final stats = result.regions[1].labelStats!;
      // Unknown Nation is a humanized id no table names.
      expect(stats.kept, {
        'baTags: A-EN (EN)': 1,
        'nations: Unknown Nation': 1,
        'baTags: B-CN (CN)': 1,
        'nations: B-CN Nation (CN)': 1,
      });
      expect(result.regions[0].labelStats, isNull);
    });

    test('regenerate a region when a source changed', () async {
      await build('first', fingerprint: 'f1');
      await serveAsPrevious('first');
      await registerRawFixtures(
        http,
        RegionCode.en,
        versionControl: '68.9.0',
      );
      http.requestedUris.clear();

      final second = await build('second', fingerprint: 'f1');

      expect(second.regions.single.outcome, RegionBuildOutcome.generated);
      final entry = second.manifest.regions[RegionCode.kr]!;
      expect(entry.versionControl, '68.2.0');
      expect(entry.unreleasedSourceVersions, {'en': '68.9.0', 'cn': '68.2.0'});
      // A from CN now: the new EN data does not have it.
      final kr = await readSnapshot('second', RegionCode.kr);
      expect(
        kr.operators.where((o) => o.isUnreleased).map((o) => o.name),
        ['B-CN', 'A-CN'],
      );
    });

    test('do not keep an unchanged snapshot from being recognized', () async {
      const regions = [RegionCode.cn, RegionCode.kr, RegionCode.en];
      await build('first', fingerprint: 'f1', regions: regions);
      await serveAsPrevious('first');
      // An hourly run in between: only KR is regenerated, with its
      // unreleased operators read from the published EN and CN snapshots.
      http.registerText(
        RegionCode.kr.descriptor.dataVersionUri,
        'VersionControl:68.3.0\n',
      );
      final second = await build('second', fingerprint: 'f1', regions: regions);
      expect(second.regions.map((report) => report.outcome), [
        RegionBuildOutcome.reused,
        RegionBuildOutcome.generated,
        RegionBuildOutcome.reused,
      ]);
      expect(second.regions[1].contentUnchanged, isFalse);
      await serveAsPrevious('second');

      // The generator changes: everything is regenerated from upstream, into
      // what is already published.
      final third = await build('third', fingerprint: 'f2', regions: regions);

      for (final report in third.regions) {
        final region = report.region;
        expect(report.outcome, RegionBuildOutcome.generated);
        expect(report.contentUnchanged, isTrue, reason: region.value);
        expect(
          report.entry!.toJson(),
          second.manifest.regions[region]!.toJson(),
        );
        final path = report.entry!.snapshot.path;
        expect(
          await File('${tempRoot.path}/third/$path').readAsBytes(),
          await File('${tempRoot.path}/second/$path').readAsBytes(),
          reason: region.value,
        );
      }
      final kr = await readSnapshot('third', RegionCode.kr);
      expect(
        kr.operators
            .where((o) => o.isUnreleased)
            .map((o) => '${o.name}:${o.unreleasedSource}'),
        ['B-CN:cn', 'A-EN:en'],
      );
      expect(kr.unreleasedSourceVersions, {'en': '68.2.0', 'cn': '68.2.0'});
    });

    test('read unchanged sources from the previous site', () async {
      await build(
        'first',
        fingerprint: 'f1',
        regions: [RegionCode.cn, RegionCode.kr, RegionCode.en],
      );
      await serveAsPrevious('first');
      http
        ..registerText(
          RegionCode.kr.descriptor.dataVersionUri,
          'VersionControl:68.3.0\n',
        )
        ..requestedUris.clear();

      final second = await build('second', fingerprint: 'f1');

      expect(second.regions.single.outcome, RegionBuildOutcome.generated);
      expect(requestedTables(RegionCode.kr), isTrue);
      expect(requestedTables(RegionCode.en), isFalse);
      expect(requestedTables(RegionCode.cn), isFalse);
      // Of the sources, only the tables naming the labels.
      for (final source in [RegionCode.en, RegionCode.cn]) {
        expect(
          http.requestedUris.where(
            (uri) =>
                uri.path.contains('/${source.value}/gamedata/excel/') &&
                uri.path.endsWith('.json'),
          ),
          unorderedEquals([
            for (final file in RegionLabels.tableFiles)
              source.descriptor.tableUri(file),
          ]),
        );
      }
      final kr = await readSnapshot('second', RegionCode.kr);
      expect(
        kr.operators
            .where((o) => o.isUnreleased)
            .map((o) => '${o.name}:${o.unreleasedSource}'),
        ['B-CN:cn', 'A-EN:en'],
      );
    });
  });
}

/// A pack over a table the snapshot reads too: the ids of the item table.
class _ItemIdsSpec extends PackSpec<List<String>> {
  const _ItemIdsSpec();

  @override
  String get id => 'item_ids';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [ArknightsDataSource.itemTableFile];

  @override
  Map<String, List<String>> normalize(PackInput input) {
    final items =
        input.tables[ArknightsDataSource.itemTableFile]!['items']! as Map;
    return {
      '': [for (final id in items.keys) id as String]..sort(),
    };
  }

  @override
  Map<String, Object?> encode(List<String> data) => {'ids': data};

  @override
  List<String> decode(Map<String, Object?> json) =>
      [for (final id in json['ids']! as List) id as String];
}
