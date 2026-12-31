import 'dart:io';

import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/story_cast_pack.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/src/level_index_builder.dart';
import '../../tool/src/pack_builder.dart';
import '../../tool/src/story_scripts.dart';
import '../support/fake_http_client.dart';
import '../support/fixtures/packs/story_cast/story_cast_fixture.dart';
import '../support/pack_fixtures.dart';

const _kr = RegionCode.kr;
const _en = RegionCode.en;
const _cn = RegionCode.cn;
final _previousBase = Uri.parse('https://pages.test/data/');
final _previousManifest = PublishedData.manifestUri(_previousBase);

void main() {
  late Directory tempRoot;
  late FakeHttpClient http;
  late List<String> log;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('story-scripts-test-');
    http = FakeHttpClient();
    log = [];
  });

  tearDown(() => tempRoot.delete(recursive: true));

  void serveVersion(RegionCode region, String versionControl) =>
      http.registerText(
        region.descriptor.dataVersionUri,
        'VersionControl:$versionControl\n',
      );

  /// A checkout of the upstream repository with the scripts of KR's fixture
  /// at the data version [version] (no version file for null).
  Directory checkOut(String name, String? version) {
    final checkout = Directory('${tempRoot.path}/$name');
    final scripts = storyCastScripts(_kr);
    for (final file in scripts.listSync(recursive: true).whereType<File>()) {
      final relative = file.uri.path.substring(scripts.uri.path.length);
      File('${checkout.path}/kr/gamedata/story/$relative')
        ..createSync(recursive: true)
        ..writeAsBytesSync(file.readAsBytesSync());
    }
    if (version != null) {
      File('${checkout.path}/kr/gamedata/excel/data_version.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('VersionControl:$version\n');
    }
    return checkout;
  }

  group('a story folder on disk', () {
    test('gives a script by its path, in whatever case', () {
      final scripts = scriptDirectoriesIn(checkOut('gamedata', '68.2.0'))(_kr)!;

      expect(
        scripts.read('obt/memory/story_weedy_1_1'),
        contains('[name="클로저",delay=0.1]'),
      );
      expect(scripts.read('obt/Memory/story_Weedy_1_1'), isNotNull);
      expect(scripts.read('obt/memory/story_weedy_1_2'), isNull);
      expect(
        (scripts as VersionedScriptDirectory).versionControl,
        '68.2.0',
      );
    });

    test('is none for a region the checkout lacks', () {
      final directories = scriptDirectoriesIn(checkOut('gamedata', null));

      expect(directories(_cn), isNull);
      expect(
        (directories(_kr)! as VersionedScriptDirectory).versionControl,
        isNull,
      );
      expect(
        scriptDirectoriesIn(Directory('${tempRoot.path}/none'))(_kr),
        isNull,
      );
    });

    test('fails for a file that is no text', () {
      final checkout = checkOut('gamedata', null);
      File('${checkout.path}/kr/gamedata/story/obt/memory/story_weedy_1_1.txt')
          .writeAsBytesSync([0xff, 0xfe, 0x00]);

      expect(
        () => scriptDirectoriesIn(checkout)(_kr)!
            .read('obt/memory/story_weedy_1_1'),
        throwsA(isA<FileSystemException>()),
      );
    });
  });

  group('the cast of the stories', () {
    setUp(() {
      serveVersion(_kr, '68.2.0');
      final input = storyCastInput(_kr);
      for (final table in input.tables.keys) {
        http.registerText(
          _kr.descriptor.tableUri(table),
          File('test/support/fixtures/packs/story_cast/kr/$table')
              .readAsStringSync(),
        );
      }
    });

    Future<PackBuildReport> build(Directory checkout) async =>
        (await PackBuilder(
          httpClient: http,
          outDir: Directory('${tempRoot.path}/out'),
          specs: const [storyCastPack],
          log: log.add,
          scripts: scriptDirectoriesIn(checkout),
        ).buildRegion(
          _kr,
          versionOf: (region) async => DataVersion.parse(
            await http.getText(region.descriptor.dataVersionUri),
          ),
        ))
            .single;

    test('is built from a checkout', () async {
      final report = await build(checkOut('gamedata', '68.2.0'));

      expect(report.outcome, PackBuildOutcome.generated);
      expect(report.entry!.files['']!.path, 'packs/kr/story_cast.json');
    });

    test('is skipped without one, or with one of another version', () async {
      final without = await build(Directory('${tempRoot.path}/none'));
      expect(without.outcome, PackBuildOutcome.skipped);
      expect(without.message, 'no story scripts for kr');
      expect(packWarnings([without]), isEmpty);

      final behind = await build(checkOut('gamedata', '68.1.0'));
      expect(behind.outcome, PackBuildOutcome.skipped);
      expect(
        behind.message,
        'the story scripts of kr are 68.1.0, its tables 68.2.0',
      );
    });

    test('fails when the story folder is empty', () async {
      final checkout = Directory('${tempRoot.path}/empty');
      Directory('${checkout.path}/kr/gamedata/story')
          .createSync(recursive: true);

      final report = await build(checkout);

      expect(report.outcome, PackBuildOutcome.failed);
      expect(report.entry, isNull);
    });
  });

  group('the regions whose scripts a build reads', () {
    const regions = [_cn, _kr, _en];
    final spec = TestPackSpec(id: 'cast', needsScripts: true);

    setUp(() {
      serveVersion(_cn, '80.4.0');
      serveVersion(_kr, '68.2.0');
      serveVersion(_en, '68.2.0');
    });

    Future<List<RegionCode>> needed(
      List<PackSpec<Object?>> specs, {
      bool withPrevious = true,
    }) =>
        scriptRegionsToCheckOut(
          httpClient: http,
          regions: regions,
          specs: specs,
          previousManifestUri: withPrevious ? _previousManifest : null,
          log: log.add,
        );

    /// Publishes the pack `cast` of KR and EN as built from these versions.
    Future<void> publish() async {
      PublishedPack pack(RegionCode region, String version) => PublishedPack(
            formatVersion: 1,
            buildRevision: 1,
            versionControl: version,
            files: {
              '': PublishedFile(
                path: PublishedData.packPath(region, 'cast', ''),
                sha256: '',
                bytes: 0,
              ),
            },
          );
      final site = Directory('${tempRoot.path}/previous');
      await writePackManifest(site, {
        _kr: {'cast': pack(_kr, '68.2.0')},
        _en: {'cast': pack(_en, '68.1.0')},
      });
      await servePublishedData(http, site, _previousBase);
    }

    test('are those whose published copy is not current', () async {
      await publish();

      expect(await needed([spec]), [_cn, _en]);
      expect(
        log,
        contains('en: cast is not current; story scripts needed'),
      );
      expect(await needed([spec], withPrevious: false), regions);
    });

    test('go by the packs that need scripts only', () async {
      await publish();
      http.requestedUris.clear();
      final others = [
        TestPackSpec(),
        TestPackSpec(id: 'levels', needsLevels: true),
        TestPackSpec(id: 'off', needsScripts: true, enabled: false),
      ];

      expect(await needed(others), isEmpty);
      expect(http.requestedUris, isEmpty);
      // And the level files do not go by these.
      expect(
        await levelRegionsToCheckOut(
          httpClient: http,
          regions: regions,
          specs: [spec],
          log: log.add,
        ),
        isEmpty,
      );
    });
  });

  test('the workflow asks and builds with the options of the tool', () {
    final workflow = File('.github/workflows/pages.yml').readAsStringSync();
    final tool = File('tool/build_snapshots.dart').readAsStringSync();
    for (final option in [
      'list-level-regions',
      'levels-dir',
      'list-script-regions',
      'scripts-dir',
    ]) {
      expect(workflow, contains('--$option '), reason: option);
      expect(tool, contains("'$option'"), reason: option);
    }
  });
}
