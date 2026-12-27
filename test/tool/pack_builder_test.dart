import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_envelope.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/pack_builder.dart';
import '../../tool/src/unreleased_operators.dart';
import '../support/fake_http_client.dart';
import '../support/pack_fixtures.dart';

const _kr = RegionCode.kr;
final _previousBase = Uri.parse('https://pages.test/data/');

void main() {
  late Directory tempRoot;
  late FakeHttpClient http;
  late List<String> log;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('pack-builder-test-');
    http = FakeHttpClient();
    log = [];
    registerTestPackTable(
      http,
      _kr,
      {'b': 2, 'a': 1},
      versionControl: '68.2.0',
    );
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Future<DataVersion> versionOf(RegionCode region) async =>
      DataVersion.parse(await http.getText(region.descriptor.dataVersionUri));

  /// Builds [specs] for [region] into the folder [name]; [previous] is the
  /// manifest of the site served as the previous one.
  Future<List<PackBuildReport>> build(
    String name,
    List<PackSpec<Object?>> specs, {
    RegionCode region = _kr,
    PublishedManifest? previous,
    Map<String, String> tableBodies = const {},
    LevelDirectory? levels,
    ScriptDirectory? scripts,
  }) {
    return PackBuilder(
      httpClient: http,
      outDir: Directory('${tempRoot.path}/$name'),
      specs: specs,
      log: log.add,
      levels: (_) => levels,
      scripts: (_) => scripts,
    ).buildRegion(
      region,
      versionOf: versionOf,
      previous: previous?.packs[region] ?? const {},
      previousBaseUri: previous == null ? null : _previousBase,
      tableBodies: tableBodies,
    );
  }

  /// Writes the manifest of [reports] into the folder [name] and serves the
  /// folder as the previously published site.
  Future<PublishedManifest> publish(
    String name,
    List<PackBuildReport> reports,
  ) async {
    final out = Directory('${tempRoot.path}/$name');
    final packs = <RegionCode, Map<String, PublishedPack>>{};
    for (final report in reports) {
      if (report.entry case final entry?) {
        (packs[report.region] ??= {})[report.packId] = entry;
      }
    }
    await writePackManifest(out, packs);
    return servePublishedData(http, out, _previousBase);
  }

  File outFile(String name, String path) =>
      File('${tempRoot.path}/$name/$path');

  Future<List<String>> outFiles(String name) async {
    final out = Directory('${tempRoot.path}/$name');
    if (!await out.exists()) {
      return [];
    }
    return [
      await for (final entity in out.list(recursive: true))
        if (entity is File) entity.uri.path.substring(out.uri.path.length),
    ]..sort();
  }

  Uri tableUri([RegionCode region = _kr]) =>
      region.descriptor.tableUri(testPackTable);

  int tableRequests([RegionCode region = _kr]) =>
      http.requestedUris.where((uri) => uri == tableUri(region)).length;

  test('generates a pack file and its manifest entry', () async {
    final spec = TestPackSpec(buildRevision: 3);

    final report = (await build('first', [spec])).single;

    expect(report.region, _kr);
    expect(report.packId, 'test_pack');
    expect(report.outcome, PackBuildOutcome.generated);
    final entry = report.entry!;
    expect(entry.formatVersion, 1);
    expect(entry.buildRevision, 3);
    expect(entry.versionControl, '68.2.0');
    expect(entry.sourceVersions, isEmpty);
    expect(entry.files.keys, ['']);
    final file = entry.files['']!;
    expect(file.path, 'packs/kr/test_pack.json');
    final bytes = await outFile('first', file.path).readAsBytes();
    expect(file.bytes, bytes.length);
    expect(file.sha256, crypto.sha256.convert(bytes).toString());
    expect(await outFiles('first'), ['packs/kr/test_pack.json']);

    // Compact JSON with the envelope's keys in their fixed order.
    expect(
      utf8.decode(bytes),
      '{"pack":"test_pack","shard":"","formatVersion":1,"buildRevision":3,'
      '"region":"kr","versionControl":"68.2.0","sourceVersions":{},'
      '"data":{"values":{"a":1,"b":2}}}',
    );
    final envelope = PackEnvelope.fromJson(
      jsonDecode(utf8.decode(bytes)) as Map<String, Object?>,
    );
    expect(spec.decode(envelope.data), {'a': 1, 'b': 2});
  });

  test('identical inputs give identical bytes', () async {
    final first = (await build('first', [TestPackSpec()])).single.entry!;
    final second = (await build('second', [TestPackSpec()])).single.entry!;

    expect(second.toJson(), first.toJson());
    expect(
      await outFile('second', 'packs/kr/test_pack.json').readAsBytes(),
      await outFile('first', 'packs/kr/test_pack.json').readAsBytes(),
    );
  });

  test('a disabled spec produces nothing', () async {
    final reports = await build('first', [
      TestPackSpec(enabled: false),
      const StubPackSpec('events'),
    ]);

    expect(reports, isEmpty);
    expect(await outFiles('first'), isEmpty);
    expect(http.requestedUris, isEmpty);
  });

  test('writes one file per shard', () async {
    final report = (await build('first', [TestPackSpec(sharded: true)])).single;

    expect(report.outcome, PackBuildOutcome.generated);
    final files = report.entry!.files;
    expect(files.keys, ['a', 'b']);
    expect(files['a']!.path, 'packs/kr/test_pack/a.json');
    expect(files['b']!.path, 'packs/kr/test_pack/b.json');
    expect(await outFiles('first'), [
      'packs/kr/test_pack/a.json',
      'packs/kr/test_pack/b.json',
    ]);
    final shard = PackEnvelope.fromJson(
      jsonDecode(await outFile('first', files['b']!.path).readAsString())
          as Map<String, Object?>,
    );
    expect(shard.shard, 'b');
    expect(shard.data, {
      'values': {'b': 2},
    });
  });

  test('a shard name that is no file stem fails the pack', () async {
    registerTestPackTable(http, _kr, {'a': 1, 'Obt/Main': 2});

    final report = (await build('first', [TestPackSpec(sharded: true)])).single;

    expect(report.outcome, PackBuildOutcome.failed);
    expect(report.entry, isNull);
    expect(report.message, contains('Obt/Main'));
    expect(await outFiles('first'), isEmpty);
  });

  test('a pack id that is no file stem fails the pack', () async {
    final report = (await build('first', [TestPackSpec(id: '../x')])).single;

    expect(report.outcome, PackBuildOutcome.failed);
    expect(await outFiles('first'), isEmpty);
  });

  test('a pack without data is generated but not published', () async {
    registerTestPackTable(http, _kr, {});

    final report = (await build('first', [TestPackSpec(sharded: true)])).single;

    expect(report.outcome, PackBuildOutcome.generated);
    expect(report.entry, isNull);
    expect(await outFiles('first'), isEmpty);
  });

  test('uses the tables the caller already downloaded', () async {
    final report = (await build(
      'first',
      [TestPackSpec()],
      tableBodies: {
        testPackTable: jsonEncode({
          'values': {'z': 26},
        }),
      },
    ))
        .single;

    expect(tableRequests(), 0);
    final envelope = jsonDecode(
      await outFile('first', report.entry!.files['']!.path).readAsString(),
    ) as Map<String, Object?>;
    expect(envelope['data'], {
      'values': {'z': 26},
    });
  });

  test('downloads a table once for all packs of the region', () async {
    registerTestPackTable(http, RegionCode.en, {'c': 3});
    final specs = [
      TestPackSpec(id: 'pack_a', sources: [RegionCode.en]),
      TestPackSpec(id: 'pack_b', sources: [RegionCode.en]),
    ];

    final reports = await build('first', specs);

    expect(
      reports.map((report) => report.outcome),
      everyElement(PackBuildOutcome.generated),
    );
    expect(tableRequests(), 1);
    expect(tableRequests(RegionCode.en), 1);
  });

  group('with source regions', () {
    late TestPackSpec spec;

    setUp(() {
      registerTestPackTable(
        http,
        RegionCode.en,
        {'b': 20, 'c': 30},
        versionControl: '68.1.0',
      );
      registerTestPackTable(
        http,
        RegionCode.cn,
        {'c': 300, 'd': 400},
        versionControl: '69.0.0',
      );
      spec = TestPackSpec(sources: [RegionCode.en, RegionCode.cn]);
    });

    test('gives the spec their tables and records their versions', () async {
      final report = (await build('first', [spec])).single;

      final entry = report.entry!;
      expect(entry.versionControl, '68.2.0');
      expect(entry.sourceVersions, {'en': '68.1.0', 'cn': '69.0.0'});
      expect(entry.sourceVersions.keys, ['en', 'cn']);
      final envelope = PackEnvelope.fromJson(
        jsonDecode(await outFile('first', entry.files['']!.path).readAsString())
            as Map<String, Object?>,
      );
      expect(envelope.sourceVersions, {'en': '68.1.0', 'cn': '69.0.0'});
      // The region's own value first, then EN's, then CN's.
      expect(spec.decode(envelope.data), {'a': 1, 'b': 2, 'c': 30, 'd': 400});
    });

    test('a region that is a source itself has none', () async {
      final report =
          (await build('first', [spec], region: RegionCode.cn)).single;

      expect(report.entry!.sourceVersions, isEmpty);
      expect(report.entry!.files['']!.path, 'packs/cn/test_pack.json');
    });

    test("regenerates when a source region's version changed", () async {
      final previous = await publish('first', await build('first', [spec]));
      expect(
        (await build('same', [spec], previous: previous)).single.outcome,
        PackBuildOutcome.reused,
      );
      registerTestPackTable(
        http,
        RegionCode.cn,
        {'d': 401},
        versionControl: '69.1.0',
      );

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.sourceVersions, {'en': '68.1.0', 'cn': '69.1.0'});
      expect(report.entry!.versionControl, '68.2.0');
    });
  });

  group('with a previous site', () {
    late TestPackSpec spec;
    late PublishedManifest previous;

    setUp(() async {
      spec = TestPackSpec();
      previous = await publish('first', await build('first', [spec]));
      http.requestedUris.clear();
    });

    test('copies an unchanged pack without reading a table', () async {
      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.reused);
      expect(tableRequests(), 0);
      expect(spec.normalizeCalls, 1);
      expect(
        report.entry!.toJson(),
        previous.packs[_kr]!['test_pack']!.toJson(),
      );
      expect(
        await outFile('second', 'packs/kr/test_pack.json').readAsBytes(),
        await outFile('first', 'packs/kr/test_pack.json').readAsBytes(),
      );
    });

    test('copies every shard of an unchanged pack', () async {
      final sharded = TestPackSpec(id: 'sharded_pack', sharded: true);
      previous = await publish('shards', await build('shards', [sharded]));
      http.requestedUris.clear();

      final report =
          (await build('second', [sharded], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.reused);
      expect(tableRequests(), 0);
      expect(await outFiles('second'), [
        'packs/kr/sharded_pack/a.json',
        'packs/kr/sharded_pack/b.json',
      ]);
    });

    test('regenerates when the upstream version changed', () async {
      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.versionControl, '68.3.0');
      expect(spec.normalizeCalls, 2);
    });

    for (final (name, bump) in <(String, void Function(TestPackSpec))>[
      ('formatVersion', (spec) => spec.formatVersion++),
      ('buildRevision', (spec) => spec.buildRevision++),
    ]) {
      test('a $name bump regenerates only that pack', () async {
        final other = TestPackSpec(id: 'other_pack');
        previous = await publish(
          'both',
          await build('both', [spec, other]),
        );
        http.requestedUris.clear();
        bump(spec);

        final reports =
            await build('second', [spec, other], previous: previous);

        expect(reports.map((report) => report.outcome), [
          PackBuildOutcome.generated,
          PackBuildOutcome.reused,
        ]);
        expect(other.normalizeCalls, 1);
        final entry = reports.first.entry!;
        expect(entry.formatVersion, spec.formatVersion);
        expect(entry.buildRevision, spec.buildRevision);
        final envelope = jsonDecode(
          await outFile('second', 'packs/kr/test_pack.json').readAsString(),
        ) as Map<String, Object?>;
        expect(envelope[name], 2);
      });
    }

    test('regenerates when the previous copy fails its check', () async {
      final file = previous.packs[_kr]!['test_pack']!.files['']!;
      http.registerBytes(
        PublishedData.fileUri(_previousBase, file.path),
        utf8.encode('x' * file.bytes),
      );

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.files['']!.sha256, file.sha256);
      expect(log.single, contains('previous copy unusable'));
    });

    test('keeps the previous copy when generation fails', () async {
      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');
      spec.throwOnNormalize = true;

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.keptPrevious);
      expect(report.message, contains('told to fail'));
      expect(report.entry!.versionControl, '68.2.0');
      expect(
        await outFile('second', 'packs/kr/test_pack.json').readAsBytes(),
        await outFile('first', 'packs/kr/test_pack.json').readAsBytes(),
      );
    });

    test('keeps the previous copy when a table cannot be read', () async {
      http
        ..registerText(_kr.descriptor.dataVersionUri, 'VersionControl:68.3.0')
        ..registerText(tableUri(), 'not json');

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.keptPrevious);
      expect(report.entry!.versionControl, '68.2.0');
    });

    test('keeps the previous copy when the version cannot be read', () async {
      http.registerText(_kr.descriptor.dataVersionUri, 'nonsense');

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.keptPrevious);
      expect(report.entry!.versionControl, '68.2.0');
      expect(await outFiles('second'), ['packs/kr/test_pack.json']);
    });

    test('drops a previous copy in another format when generation fails',
        () async {
      spec
        ..formatVersion = 2
        ..throwOnNormalize = true;

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
      expect(report.message, contains('told to fail'));
      expect(await outFiles('second'), isEmpty);
    });

    test('fails when the previous copy cannot be kept either', () async {
      final file = previous.packs[_kr]!['test_pack']!.files['']!;
      http.registerBytes(
        PublishedData.fileUri(_previousBase, file.path),
        utf8.encode('x'),
      );
      spec
        ..buildRevision = 2
        ..throwOnNormalize = true;

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
      expect(report.message, contains('previous copy unusable'));
      expect(await outFiles('second'), isEmpty);
    });

    test('never copies a file from outside the pack', () async {
      // A manifest naming the region snapshot as a pack file.
      final entry = previous.packs[_kr]!['test_pack']!;
      final file = entry.files['']!;
      final foreign = PublishedManifest(
        formatVersion: previous.formatVersion,
        generatedAt: previous.generatedAt,
        regions: const {},
        packs: {
          _kr: {
            'test_pack': PublishedPack(
              formatVersion: entry.formatVersion,
              buildRevision: entry.buildRevision,
              versionControl: entry.versionControl,
              files: {
                '': PublishedFile(
                  path: 'v9/kr/snapshot.json',
                  sha256: file.sha256,
                  bytes: file.bytes,
                ),
              },
            ),
          },
        },
      );
      http.registerBytes(
        PublishedData.fileUri(_previousBase, 'v9/kr/snapshot.json'),
        await outFile('first', file.path).readAsBytes(),
      );

      final report = (await build('second', [spec], previous: foreign)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(await outFiles('second'), ['packs/kr/test_pack.json']);
    });

    test('one failing pack does not touch the others', () async {
      final failing = TestPackSpec(id: 'failing_pack', throwOnNormalize: true);
      final later = TestPackSpec(id: 'later_pack');

      final reports = await build(
        'second',
        [failing, spec, later],
        previous: previous,
      );

      expect(
          reports.map((report) => '${report.packId}: ${report.outcome.name}'), [
        'failing_pack: failed',
        'test_pack: reused',
        'later_pack: generated',
      ]);
    });
  });

  group('a pack that needs level files', () {
    late TestPackSpec spec;
    const levels = FakeLevelDirectory({
      'obt/main/level_main_00-01': {},
      'obt/main/level_main_00-02': {},
    });

    setUp(() => spec = TestPackSpec(needsLevels: true));

    test('is built from the level directory', () async {
      final report = (await build('first', [spec], levels: levels)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      final envelope = PackEnvelope.fromJson(
        jsonDecode(
          await outFile('first', report.entry!.files['']!.path).readAsString(),
        ) as Map<String, Object?>,
      );
      expect(spec.decode(envelope.data), {'a': 1, 'b': 2, 'levels': 2});
    });

    test('is skipped without one', () async {
      final report = (await build('first', [spec])).single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.entry, isNull);
      expect(spec.normalizeCalls, 0);
      expect(tableRequests(), 0);
      expect(await outFiles('first'), isEmpty);
    });

    test('is reused without one while nothing changed', () async {
      final previous = await publish(
        'first',
        await build('first', [spec], levels: levels),
      );

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.reused);
      expect(report.entry, isNotNull);
    });

    test('keeps the previous copy when skipped', () async {
      final previous = await publish(
        'first',
        await build('first', [spec], levels: levels),
      );
      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.entry!.versionControl, '68.2.0');
      expect(await outFiles('second'), ['packs/kr/test_pack.json']);

      // Not a copy in a format the app of this build cannot read.
      spec.formatVersion = 2;
      final dropped = (await build('third', [spec], previous: previous)).single;
      expect(dropped.outcome, PackBuildOutcome.skipped);
      expect(dropped.entry, isNull);
      expect(await outFiles('third'), isEmpty);
    });

    test('fails when skipped with a previous copy that cannot be copied',
        () async {
      // The copy is current, so no level files were fetched for the region;
      // then one of its files turns out broken.
      final previous = await publish(
        'first',
        await build('first', [spec], levels: levels),
      );
      final file = previous.packs[_kr]!['test_pack']!.files['']!;
      http.registerBytes(
        PublishedData.fileUri(_previousBase, file.path),
        utf8.encode('x'),
      );

      final report = (await build('second', [spec], previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
      expect(report.message, contains('no level files for kr'));
      expect(report.message, contains('previous copy unusable'));
      expect(spec.normalizeCalls, 1);
      expect(await outFiles('second'), isEmpty);
      // Said aloud: the site loses a pack it had.
      expect(
        packWarnings([report]).single,
        startsWith(
          '::warning::Pack test_pack is not published for kr: '
          'no level files for kr; previous copy unusable',
        ),
      );
    });

    test(
        'fails when its level files are behind and the previous copy cannot '
        'be copied', () async {
      final previous = await publish(
        'first',
        await build('first', [spec], levels: levels),
      );
      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');
      final file = previous.packs[_kr]!['test_pack']!.files['']!;
      http.registerBytes(
        PublishedData.fileUri(_previousBase, file.path),
        utf8.encode('x'),
      );

      final report = (await build(
        'second',
        [spec],
        previous: previous,
        levels: const _VersionedLevels('68.2.0'),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
      expect(report.message, contains('previous copy unusable'));
      expect(await outFiles('second'), isEmpty);
    });

    test('is built from level files of the version of the tables', () async {
      final report = (await build(
        'first',
        [spec],
        levels: const _VersionedLevels('68.2.0'),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.versionControl, '68.2.0');
    });

    test('is built from level files of an unknown version', () async {
      final report = (await build(
        'first',
        [spec],
        levels: const _VersionedLevels(null),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.generated);
    });

    test('is skipped when its level files are another version', () async {
      final report = (await build(
        'first',
        [spec],
        levels: const _VersionedLevels('68.1.0'),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.entry, isNull);
      expect(report.message, contains('68.1.0'));
      expect(report.message, contains('68.2.0'));
      expect(spec.normalizeCalls, 0);
      expect(tableRequests(), 0);
      expect(await outFiles('first'), isEmpty);
    });

    test('keeps the previous copy when its level files are behind', () async {
      final previous = await publish(
        'first',
        await build('first', [spec], levels: levels),
      );
      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');

      final report = (await build(
        'second',
        [spec],
        previous: previous,
        levels: const _VersionedLevels('68.2.0'),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.skipped);
      // Still listed under the version it was built from: behind its region,
      // which is what makes the next run build it.
      expect(report.entry!.versionControl, '68.2.0');
      expect(spec.normalizeCalls, 1);
      expect(await outFiles('second'), ['packs/kr/test_pack.json']);
    });
  });

  group('a pack that needs story scripts', () {
    late TestPackSpec spec;

    setUp(() => spec = TestPackSpec(needsScripts: true));

    test('is built from the script directory', () async {
      final report = (await build(
        'first',
        [spec],
        scripts: const _Scripts('12345', '68.2.0'),
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.generated);
      final envelope = PackEnvelope.fromJson(
        jsonDecode(
          await outFile('first', report.entry!.files['']!.path).readAsString(),
        ) as Map<String, Object?>,
      );
      expect(spec.decode(envelope.data), {'a': 1, 'b': 2, 'script': 5});
    });

    test('is skipped without one, before any table is read', () async {
      final report = (await build('first', [spec])).single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.message, 'no story scripts for kr');
      expect(report.entry, isNull);
      expect(spec.normalizeCalls, 0);
      expect(tableRequests(), 0);
      expect(packWarnings([report]), isEmpty);
    });

    test('keeps the previous copy without scripts of the new version',
        () async {
      const scripts = _Scripts('12345', '68.2.0');
      final previous = await publish(
        'first',
        await build('first', [spec], scripts: scripts),
      );
      // Nothing changed: no scripts are asked for.
      expect(
        (await build('same', [spec], previous: previous)).single.outcome,
        PackBuildOutcome.reused,
      );

      registerTestPackTable(http, _kr, {'a': 5}, versionControl: '68.3.0');
      for (final (name, at) in [('none', null), ('behind', scripts)]) {
        final report = (await build(
          name,
          [spec],
          previous: previous,
          scripts: at,
        ))
            .single;
        expect(report.outcome, PackBuildOutcome.skipped, reason: name);
        // Behind its region, which makes the hourly check build again.
        expect(report.entry!.versionControl, '68.2.0', reason: name);
        expect(await outFiles(name), ['packs/kr/test_pack.json']);
      }
      expect(spec.normalizeCalls, 1);
    });

    test('says everything it lacks', () async {
      spec.needsLevels = true;

      final report = (await build('first', [spec])).single;

      expect(
        report.message,
        'no level files for kr; no story scripts for kr',
      );
    });

    test('is not given scripts it did not ask for', () async {
      spec.needsScripts = false;

      final report = (await build(
        'first',
        [spec],
        scripts: const _Scripts('12345', null),
      ))
          .single;

      final body =
          await outFile('first', report.entry!.files['']!.path).readAsString();
      expect(body, isNot(contains('script')));
    });
  });

  group('a previous copy', () {
    late TestPackSpec spec;
    late PublishedPack previous;

    setUp(() async {
      spec = TestPackSpec(sources: [RegionCode.cn]);
      registerTestPackTable(
        http,
        RegionCode.cn,
        {'c': 3},
        versionControl: '69.0.0',
      );
      previous = (await build('first', [spec])).single.entry!;
    });

    bool isCurrent({
      String versionControl = '68.2.0',
      Map<String, String> sourceVersions = const {'cn': '69.0.0'},
      PublishedPack? pack,
      bool none = false,
    }) =>
        PackBuilder.isCurrent(
          _kr,
          spec,
          none ? null : pack ?? previous,
          versionControl: versionControl,
          sourceVersions: sourceVersions,
        );

    test('is current while the spec and the upstream versions are', () {
      expect(isCurrent(), isTrue);
      expect(PackBuilder.keepable(_kr, spec, previous), same(previous));
    });

    test('is not current after a change upstream', () {
      expect(isCurrent(versionControl: '68.3.0'), isFalse);
      expect(isCurrent(sourceVersions: const {'cn': '69.1.0'}), isFalse);
      expect(isCurrent(sourceVersions: const {}), isFalse);
      // It can still stand in for a build that fails.
      expect(PackBuilder.keepable(_kr, spec, previous), same(previous));
    });

    test('is not current after a new build revision', () {
      spec.buildRevision = 2;

      expect(isCurrent(), isFalse);
      expect(PackBuilder.keepable(_kr, spec, previous), same(previous));
    });

    test('is neither current nor kept in another format', () {
      spec.formatVersion = 2;

      expect(isCurrent(), isFalse);
      expect(PackBuilder.keepable(_kr, spec, previous), isNull);
    });

    test('is neither current nor kept at a path that is not its own', () {
      final foreign = PublishedPack(
        formatVersion: previous.formatVersion,
        buildRevision: previous.buildRevision,
        versionControl: previous.versionControl,
        sourceVersions: previous.sourceVersions,
        files: {
          '': PublishedFile(
            path: 'packs/kr/other_pack.json',
            sha256: previous.files['']!.sha256,
            bytes: previous.files['']!.bytes,
          ),
        },
      );

      expect(isCurrent(pack: foreign), isFalse);
      expect(PackBuilder.keepable(_kr, spec, foreign), isNull);
      expect(PackBuilder.keepable(RegionCode.en, spec, previous), isNull);
    });

    test('that does not exist is neither', () {
      expect(isCurrent(none: true), isFalse);
      expect(PackBuilder.keepable(_kr, spec, null), isNull);
    });
  });

  test('packs look ahead to the regions the operators come from', () {
    for (final region in RegionCode.values) {
      expect(aheadRegionsOf(region), unreleasedSourcesFor(region));
    }
  });

  test('describes a report in one line', () async {
    final generated = (await build('first', [TestPackSpec()])).single;
    final failed = (await build(
      'second',
      [TestPackSpec(id: 'failing_pack', throwOnNormalize: true)],
    ))
        .single;

    expect(
      describePackReport(generated),
      'kr/test_pack: generated, 68.2.0, 1 file(s), '
      '${generated.entry!.files['']!.bytes} bytes',
    );
    expect(
      describePackReport(failed),
      startsWith('kr/failing_pack: failed, not published (Bad state: '),
    );
  });

  test('keeps a failure of several lines on one line', () async {
    // What a cut-off download or an error page gives: the exception quotes
    // the upstream text on lines of its own.
    http.registerText(tableUri(), '::error::not json\n');

    final failed = (await build('first', [TestPackSpec()])).single;

    expect(failed.outcome, PackBuildOutcome.failed);
    expect(failed.message, contains('\n::error::not json\n'));
    final line = describePackReport(failed);
    expect(line, startsWith('kr/test_pack: failed, not published (Format'));
    expect(line, contains(' ::error::not json '));
    expect(line, isNot(contains('\n')));
    final warning = packWarnings([failed]).single;
    expect(
      warning,
      startsWith(
        '::warning::Pack test_pack is not published for kr: FormatException',
      ),
    );
    expect(warning, contains('%0A::error::not json%0A'));
    expect(warning, isNot(contains('\n')));
  });

  test('warns about the packs that are not published, escaped', () async {
    final generated = (await build('first', [TestPackSpec()])).single;
    final kept = PackBuildReport(
      region: _kr,
      packId: 'kept_pack',
      outcome: PackBuildOutcome.keptPrevious,
      entry: generated.entry,
      message: 'broken',
    );
    final failed = (await build(
      'second',
      [TestPackSpec(id: 'failing_pack', throwOnNormalize: true)],
    ))
        .single;
    const odd = PackBuildReport(
      region: RegionCode.en,
      packId: 'odd_pack',
      outcome: PackBuildOutcome.failed,
      message: '100%\r\nbroken',
    );

    expect(packWarnings([generated, kept, failed, odd]), [
      '::warning::Pack failing_pack is not published for kr: '
          'Bad state: TestPackSpec was told to fail',
      '::warning::Pack odd_pack is not published for en: 100%25%0D%0Abroken',
    ]);
    expect(packWarnings([generated, kept]), isEmpty);
  });
}

/// The one script [TestPackSpec] reads, with the data version of its checkout.
class _Scripts implements VersionedScriptDirectory {
  const _Scripts(this.text, this.versionControl);

  final String text;

  @override
  final String? versionControl;

  @override
  String? read(String path) => path == testPackScript ? text : null;
}

/// Two level files that say which data version they are.
class _VersionedLevels extends FakeLevelDirectory
    implements VersionedLevelDirectory {
  const _VersionedLevels(this.versionControl)
      : super(const {
          'obt/main/level_main_00-01': {},
          'obt/main/level_main_00-02': {},
        });

  @override
  final String? versionControl;
}
