import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/pack_envelope.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/io_level_directory.dart';
import '../../tool/src/level_index_builder.dart';
import '../../tool/src/pack_builder.dart';
import '../support/fake_http_client.dart';
import '../support/pack_fixtures.dart';

const _kr = RegionCode.kr;
const _en = RegionCode.en;
const _cn = RegionCode.cn;
final _previousBase = Uri.parse('https://pages.test/data/');
final _previousManifest = PublishedData.manifestUri(_previousBase);

/// Real KR level files, cut down to what the index reads.
final _fixtures = Directory('test/support/fixtures/packs/level_index/levels');

void main() {
  late Directory tempRoot;
  late FakeHttpClient http;
  late List<String> log;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('level-index-test-');
    http = FakeHttpClient();
    log = [];
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  void serveVersion(RegionCode region, String versionControl) {
    http.registerText(
      region.descriptor.dataVersionUri,
      'VersionControl:$versionControl\n',
    );
  }

  Future<DataVersion> versionOf(RegionCode region) async =>
      DataVersion.parse(await http.getText(region.descriptor.dataVersionUri));

  /// A checkout of the upstream repository under the folder [name] with the
  /// fixture levels as the level files of [regions], each at the data
  /// version given (no version file for null).
  Directory checkOut(String name, Map<RegionCode, String?> regions) {
    final checkout = Directory('${tempRoot.path}/$name');
    for (final MapEntry(key: region, value: version) in regions.entries) {
      final gamedata = '${checkout.path}/${region.value}/gamedata';
      for (final file
          in _fixtures.listSync(recursive: true).whereType<File>()) {
        final relative = file.uri.path.substring(_fixtures.uri.path.length);
        File('$gamedata/levels/$relative')
          ..createSync(recursive: true)
          ..writeAsBytesSync(file.readAsBytesSync());
      }
      if (version != null) {
        File('$gamedata/excel/data_version.txt')
          ..createSync(recursive: true)
          ..writeAsStringSync(
            'Stream://torappu-data/v053/rel53.0\n'
            'Change:100033 on 2025/12/09\n'
            'VersionControl:$version\n',
          );
      }
    }
    return checkout;
  }

  /// Builds [specs] for [region] into the folder [name] with the level
  /// files of [checkout].
  Future<List<PackBuildReport>> build(
    String name,
    Directory? checkout, {
    RegionCode region = _kr,
    List<PackSpec<Object?>> specs = const [levelIndexPack],
    PublishedManifest? previous,
  }) {
    return PackBuilder(
      httpClient: http,
      outDir: Directory('${tempRoot.path}/$name'),
      specs: specs,
      log: log.add,
      levels: checkout == null ? null : levelDirectoriesIn(checkout),
    ).buildRegion(
      region,
      versionOf: versionOf,
      previous: previous?.packs[region] ?? const {},
      previousBaseUri: previous == null ? null : _previousBase,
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

  group('a levels folder on disk', () {
    test('lists its files as lower-case level ids, sorted', () {
      final levels = IoLevelDirectory(_fixtures);

      expect(levels.levelIds().toList(), [
        'activities/act17d0/level_act17d0_tr01',
        'activities/act38side/level_act38side_ex06',
        'enemydata/enemy_database',
        'levels_meta',
        'obt/main/level_main_03-01',
        'obt/main/level_main_15-04',
        'obt/main/level_main_17-16',
        'obt/roguelike/ro1/level_rogue1_1-5',
        'obt/roguelike/ro5/level_rogue5_sv-7',
        'obt/sandbox/sandbox_1/level_sandbox1_24',
        'obt/sandbox/sandbox_2/level_sandbox2_04_04',
        'obt/sandbox/sandbox_2/level_sandbox2_13_02',
      ]);
      expect(levels.levelIds('obt/main').toList(), [
        'obt/main/level_main_03-01',
        'obt/main/level_main_15-04',
        'obt/main/level_main_17-16',
      ]);
      expect(levels.levelIds('/Obt/Sandbox/'), hasLength(3));
      // A folder, not a prefix of a name.
      expect(levels.levelIds('obt/ma'), isEmpty);
      expect(levels.levelIds('obt/none'), isEmpty);
      expect(levels.versionControl, isNull);
    });

    test('reads a level by its id in any casing', () {
      final levels = IoLevelDirectory(_fixtures);

      final level = levels.read('Obt/Main/level_main_03-01')!;
      expect(level['enemyDbRefs'], hasLength(10));
      expect(levels.read('obt/main/level_main_99-99'), isNull);
      expect(levels.read('../raw/character_table'), isNull);
    });

    test('finds files whatever their case is on disk', () {
      final root = Directory('${tempRoot.path}/levels');
      File('${root.path}/Obt/Main/Level_Main_00-01.JSON')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"waves":[],"enemyDbRefs":[]}');
      File('${root.path}/Obt/Main/notes.txt').writeAsStringSync('no level');

      final levels = IoLevelDirectory(root);

      expect(levels.levelIds().toList(), ['obt/main/level_main_00-01']);
      expect(levels.read('obt/main/level_main_00-01'), isNotNull);
    });

    test('answers null for JSON that is no object, throws for none', () {
      final root = Directory('${tempRoot.path}/levels');
      File('${root.path}/obt/main/level_list.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('[1, 2]');
      // A checkout cut short.
      File('${root.path}/obt/main/level_cut.json')
          .writeAsStringSync('{"waves":[{"fragments":');

      final levels = IoLevelDirectory(root);

      expect(levels.read('obt/main/level_list'), isNull);
      expect(
        () => levels.read('obt/main/level_cut'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('obt/main/level_cut'),
          ),
        ),
      );
    });

    test('is empty when the folder is gone', () {
      final levels = IoLevelDirectory(Directory('${tempRoot.path}/none'));

      expect(levels.levelIds(), isEmpty);
      expect(levels.read('obt/main/level_main_03-01'), isNull);
    });

    test('of a checkout knows the data version checked out beside it', () {
      final checkout = checkOut('gamedata', {_kr: '53.2.0', _en: null});

      final kr = IoLevelDirectory.ofCheckout(checkout, _kr)!;
      expect(kr.versionControl, '53.2.0');
      expect(kr.levelIds(), hasLength(12));
      expect(
        IoLevelDirectory.ofCheckout(checkout, _en)!.versionControl,
        isNull,
      );
      expect(IoLevelDirectory.ofCheckout(checkout, _cn), isNull);

      File('${checkout.path}/kr/gamedata/excel/data_version.txt')
          .writeAsStringSync('not a version file');
      expect(
        IoLevelDirectory.ofCheckout(checkout, _kr)!.versionControl,
        isNull,
      );

      final levels = levelDirectoriesIn(checkout);
      expect(levels(_kr), isNotNull);
      expect(levels(_kr), same(levels(_kr)));
      expect(levels(_cn), isNull);
    });
  });

  group('the level index of a checkout', () {
    setUp(() => serveVersion(_kr, '53.2.0'));

    test('is built into one file per folder group', () async {
      final checkout = checkOut('gamedata', {_kr: '53.2.0'});

      final report = (await build('first', checkout)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      final entry = report.entry!;
      expect(entry.versionControl, '53.2.0');
      expect(entry.sourceVersions, isEmpty);
      expect(entry.files.keys, [
        'activities',
        'obt_main',
        'obt_roguelike',
        'obt_sandbox',
      ]);
      expect(await outFiles('first'), [
        'packs/kr/level_index/activities.json',
        'packs/kr/level_index/obt_main.json',
        'packs/kr/level_index/obt_roguelike.json',
        'packs/kr/level_index/obt_sandbox.json',
      ]);
      // No request but the data version: the pack reads no table.
      expect(http.requestedUris.toSet(), {_kr.descriptor.dataVersionUri});

      final envelope = PackEnvelope.fromJson(
        jsonDecode(
          await File(
            '${tempRoot.path}/first/${entry.files['obt_main']!.path}',
          ).readAsString(),
        ) as Map<String, Object?>,
      );
      expect(envelope.pack, 'level_index');
      expect(envelope.shard, 'obt_main');
      expect(envelope.region, _kr);
      final shard = levelIndexPack.decode(envelope.data);
      expect(shard.levels.keys, [
        'obt/main/level_main_03-01',
        'obt/main/level_main_15-04',
        'obt/main/level_main_17-16',
      ]);
      expect(shard.levels['obt/main/level_main_03-01']!.fixedSpawns, 83);
      for (final levelId in shard.levels.keys) {
        expect(levelIndexShardOf(levelId), 'obt_main');
      }
    });

    test('has the same bytes when built again', () async {
      final checkout = checkOut('gamedata', {_kr: '53.2.0'});

      final first = (await build('first', checkout)).single.entry!;
      final second = (await build('second', checkout)).single.entry!;

      expect(
        {for (final file in second.files.values) file.path: file.sha256},
        {for (final file in first.files.values) file.path: file.sha256},
      );
    });

    test('is skipped for a region the checkout lacks', () async {
      final checkout = checkOut('gamedata', {_en: '53.2.0'});

      final report = (await build('first', checkout)).single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.entry, isNull);
      expect(await outFiles('first'), isEmpty);
      // Nothing to warn about: the next run checks the folder out.
      expect(packWarnings([report]), isEmpty);
    });

    test('is skipped when upstream moved after the checkout', () async {
      final previous = await publish(
        'first',
        await build('first', checkOut('gamedata', {_kr: '53.2.0'})),
      );
      // The tables are a version ahead of the level files checked out.
      serveVersion(_kr, '53.3.0');

      final report = (await build(
        'second',
        checkOut('stale', {_kr: '53.2.0'}),
        previous: previous,
      ))
          .single;

      expect(report.outcome, PackBuildOutcome.skipped);
      expect(report.message, contains('53.2.0'));
      expect(report.message, contains('53.3.0'));
      // The previous copy stays, under the version it was built from, so
      // the hourly check sees a pack behind its region and builds again.
      expect(report.entry!.versionControl, '53.2.0');
      expect(await outFiles('second'), hasLength(4));
    });

    test('is built from a checkout that names no version', () async {
      final checkout = checkOut('gamedata', {_kr: null});

      final report = (await build('first', checkout)).single;

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.versionControl, '53.2.0');
    });

    test('keeps the previous copy when a level file is cut short', () async {
      final previous = await publish(
        'first',
        await build('first', checkOut('gamedata', {_kr: '53.2.0'})),
      );
      serveVersion(_kr, '53.3.0');
      final broken = checkOut('broken', {_kr: '53.3.0'});
      File('${broken.path}/kr/gamedata/levels/obt/main/level_main_03-01.json')
          .writeAsStringSync('{"waves":[');

      final report = (await build('second', broken, previous: previous)).single;

      expect(report.outcome, PackBuildOutcome.keptPrevious);
      expect(report.message, contains('obt/main/level_main_03-01'));
      expect(report.entry!.versionControl, '53.2.0');
    });

    test('fails when the levels folder holds no level', () async {
      final checkout = Directory('${tempRoot.path}/empty');
      File('${checkout.path}/kr/gamedata/levels/levels_meta.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"type":"e8919e"}');

      final report = (await build('first', checkout)).single;

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
      expect(await outFiles('first'), isEmpty);
    });
  });

  group('the regions whose level files a build reads', () {
    final regions = [_cn, _kr, _en];

    setUp(() {
      serveVersion(_cn, '80.4.0');
      serveVersion(_kr, '53.2.0');
      serveVersion(_en, '53.2.0');
    });

    Future<List<RegionCode>> needed({
      List<PackSpec<Object?>> specs = const [levelIndexPack],
      bool withPrevious = true,
      List<RegionCode>? of,
    }) {
      return levelRegionsToCheckOut(
        httpClient: http,
        regions: of ?? regions,
        specs: specs,
        previousManifestUri: withPrevious ? _previousManifest : null,
        log: log.add,
      );
    }

    /// Publishes the index of [built] regions, each from a checkout at the
    /// version upstream serves now, as the previous site.
    Future<PublishedManifest> publishIndex(List<RegionCode> built) async {
      final reports = <PackBuildReport>[];
      for (final region in built) {
        final version = (await versionOf(region)).versionControl;
        reports.addAll(
          await build(
            'previous',
            checkOut('previous-checkout', {region: version}),
            region: region,
          ),
        );
      }
      return publish('previous', reports);
    }

    test('are all of them without a previous site', () async {
      expect(await needed(withPrevious: false), regions);
      // No manifest at the address given.
      expect(await needed(), regions);
      expect(log.join('\n'), contains('No usable previous manifest'));
    });

    test('are none while every index is current', () async {
      await publishIndex(regions);
      http.requestedUris.clear();

      expect(await needed(), isEmpty);
      // The manifest and one version file per region: no pack file.
      expect(http.requestedUris.toSet(), {
        _previousManifest,
        for (final region in regions) region.descriptor.dataVersionUri,
      });
    });

    test('are the ones whose upstream version changed', () async {
      await publishIndex(regions);
      serveVersion(_kr, '53.3.0');

      expect(await needed(), [_kr]);
      expect(await needed(of: [_cn, _en]), isEmpty);
      expect(log, contains(contains('kr: level_index is not current')));
    });

    test('are the ones the previous site has no index of', () async {
      await publishIndex([_cn, _en]);

      expect(await needed(), [_kr]);
    });

    test('are all of them after a new build revision or format', () async {
      await publishIndex(regions);

      final revised = TestPackSpec(id: 'level_index', needsLevels: true)
        ..buildRevision = levelIndexPack.buildRevision + 1;
      expect(await needed(specs: [revised]), regions);

      final reshaped = TestPackSpec(id: 'level_index', needsLevels: true)
        ..formatVersion = levelIndexPack.formatVersion + 1;
      expect(await needed(specs: [reshaped]), regions);
    });

    test('follow the versions of a pack\'s source regions too', () async {
      final spec = TestPackSpec(needsLevels: true, sources: [_cn]);
      for (final region in regions) {
        http.registerText(
          region.descriptor.tableUri(testPackTable),
          '{"values":{"a":1}}',
        );
      }
      final reports = <PackBuildReport>[];
      for (final region in regions) {
        reports.addAll(
          await build(
            'previous',
            checkOut('previous-checkout', {region: null}),
            region: region,
            specs: [spec],
          ),
        );
      }
      await publish('previous', reports);
      expect(await needed(specs: [spec]), isEmpty);

      serveVersion(_cn, '80.5.0');

      // CN itself, and the regions that read CN's tables.
      expect(await needed(specs: [spec]), regions);
    });

    test('leave out a region whose data version cannot be read', () async {
      http.registerText(_kr.descriptor.dataVersionUri, 'no version here');

      expect(await needed(withPrevious: false), [_cn, _en]);
      expect(log, contains(contains('kr: data version unavailable')));
    });

    test('are none when no enabled pack reads level files', () async {
      expect(
        await needed(
          specs: [
            TestPackSpec(),
            TestPackSpec(id: 'off', needsLevels: true, enabled: false),
          ],
          withPrevious: false,
        ),
        isEmpty,
      );
      expect(http.requestedUris, isEmpty);
    });
  });
}
