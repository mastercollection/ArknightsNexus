import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, Object?> manifestJson({Object? formatVersion = 1}) => {
        'formatVersion': formatVersion,
        'generatedAt': '2026-10-15T00:00:00.000Z',
        'fingerprint': 'abc',
        'regions': {
          'kr': {
            'schemaVersion': 2,
            'versionControl': '52.0.0',
            'sourceRevision': '"etag"',
            'fetchedAt': '2026-10-14T23:59:00.000Z',
            'operatorCount': 3,
            'files': {
              'snapshot': {
                'path': 'v2/kr/snapshot.json',
                'sha256': 'ABCDEF',
                'bytes': 10,
              },
            },
          },
          'xx': {'ignored': true},
        },
      };

  test('parses a manifest and skips regions this app does not know', () {
    final manifest = PublishedManifest.fromJson(manifestJson());

    expect(manifest.fingerprint, 'abc');
    expect(manifest.regions.keys, [RegionCode.kr]);
    final kr = manifest.regions[RegionCode.kr]!;
    expect(kr.schemaVersion, 2);
    expect(kr.versionControl, '52.0.0');
    expect(kr.operatorCount, 3);
    expect(kr.fetchedAt, DateTime.utc(2026, 10, 14, 23, 59));
    expect(kr.snapshot.path, 'v2/kr/snapshot.json');
    expect(kr.snapshot.sha256, 'abcdef');
    expect(kr.snapshot.bytes, 10);
  });

  test('reads unreleased source versions, empty when missing', () {
    final kr =
        PublishedManifest.fromJson(manifestJson()).regions[RegionCode.kr]!;
    expect(kr.unreleasedSourceVersions, isEmpty);
    expect(kr.matchesVersions('52.0.0', const {}), isTrue);

    final json = manifestJson();
    ((json['regions']! as Map)['kr'] as Map)['unreleasedSourceVersions'] = {
      'en': '51.0.0',
      'cn': '53.0.0',
    };
    final withSources =
        PublishedManifest.fromJson(json).regions[RegionCode.kr]!;
    expect(withSources.unreleasedSourceVersions, {
      'en': '51.0.0',
      'cn': '53.0.0',
    });
    expect(
      withSources.matchesVersions('52.0.0', {'cn': '53.0.0', 'en': '51.0.0'}),
      isTrue,
    );
    expect(withSources.matchesVersions('52.0.0', const {}), isFalse);
    expect(
      withSources.matchesVersions('52.0.0', {'en': '51.0.0', 'cn': '54.0.0'}),
      isFalse,
    );
    expect(
      withSources.matchesVersions('52.1.0', {'en': '51.0.0', 'cn': '53.0.0'}),
      isFalse,
    );
  });

  test('round-trips through JSON', () {
    final manifest = PublishedManifest.fromJson(manifestJson());
    final again = PublishedManifest.fromJson(manifest.toJson());

    expect(again.toJson(), manifest.toJson());
  });

  test('rejects an unsupported format version', () {
    expect(
      () => PublishedManifest.fromJson(manifestJson(formatVersion: 2)),
      throwsA(isA<ParseFailure>()),
    );
  });

  test('rejects file paths that leave the data directory', () {
    for (final path in ['../x.json', '/v2/kr/snapshot.json', 'https://x/y']) {
      expect(
        () => PublishedFile.fromJson({'path': path, 'sha256': '', 'bytes': 0}),
        throwsA(isA<ParseFailure>()),
        reason: path,
      );
    }
  });

  test('resolves files relative to the base URL', () {
    final withSlash = Uri.parse('https://example.test/site/data/');
    final withoutSlash = Uri.parse('https://example.test/site/data');

    for (final base in [withSlash, withoutSlash]) {
      expect(
        PublishedData.manifestUri(base).toString(),
        'https://example.test/site/data/manifest.json',
      );
      expect(
        PublishedData.fileUri(base, 'v2/kr/snapshot.json').toString(),
        'https://example.test/site/data/v2/kr/snapshot.json',
      );
    }
    expect(
      PublishedData.snapshotPath(2, RegionCode.en),
      'v2/en/snapshot.json',
    );
  });

  group('packs', () {
    Map<String, Object?> packJson({
      String path = 'packs/kr/events.json',
      Object? formatVersion = 1,
    }) =>
        {
          'formatVersion': formatVersion,
          'buildRevision': 2,
          'versionControl': '68.2.0',
          'sourceVersions': {'en': '68.1.0', 'cn': '69.0.0'},
          'files': {
            '': {'path': path, 'sha256': 'ABCDEF', 'bytes': 91234},
          },
        };

    Map<String, Object?> withPacks(Object? packs) =>
        manifestJson()..['packs'] = packs;

    test('pack files live outside the schema folder', () {
      expect(
        PublishedData.packPath(RegionCode.kr, 'events'),
        'packs/kr/events.json',
      );
      expect(
        PublishedData.packPath(RegionCode.en, 'level_index', 'obt_main'),
        'packs/en/level_index/obt_main.json',
      );
    });

    test('a pack file is requested with the start of its hash', () {
      const file = PublishedFile(
        path: 'packs/kr/events.json',
        sha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        bytes: 1,
      );
      for (final base in ['https://x.test/data/', 'https://x.test/data']) {
        expect(
          PublishedData.packFileUri(Uri.parse(base), file).toString(),
          'https://x.test/data/packs/kr/events.json?h=0123456789abcdef',
        );
      }
    });

    test('a manifest without packs has none', () {
      final manifest = PublishedManifest.fromJson(manifestJson());

      expect(manifest.packs, isEmpty);
      // The file stays what it was before packs existed.
      expect(manifest.toJson().containsKey('packs'), isFalse);
      for (final packs in [<String, Object?>{}, 'nonsense', null]) {
        expect(PublishedManifest.fromJson(withPacks(packs)).packs, isEmpty);
      }
    });

    test('reads the packs of each region', () {
      final manifest = PublishedManifest.fromJson(
        withPacks({
          'kr': {
            'events': packJson(),
            'level_index': {
              'formatVersion': 3,
              'buildRevision': 1,
              'versionControl': '68.2.0',
              'files': {
                'obt_main': {
                  'path': 'packs/kr/level_index/obt_main.json',
                  'sha256': 'aa',
                  'bytes': 1,
                },
                'activities': {
                  'path': 'packs/kr/level_index/activities.json',
                  'sha256': 'bb',
                  'bytes': 2,
                },
              },
            },
          },
          'en': {'events': packJson(path: 'packs/en/events.json')},
        }),
      );

      expect(manifest.packs.keys, [RegionCode.kr, RegionCode.en]);
      final events = manifest.packs[RegionCode.kr]!['events']!;
      expect(events.formatVersion, 1);
      expect(events.buildRevision, 2);
      expect(events.versionControl, '68.2.0');
      expect(events.sourceVersions, {'en': '68.1.0', 'cn': '69.0.0'});
      expect(events.files.keys, ['']);
      expect(events.files['']!.path, 'packs/kr/events.json');
      expect(events.files['']!.sha256, 'abcdef');
      expect(events.files['']!.bytes, 91234);
      final index = manifest.packs[RegionCode.kr]!['level_index']!;
      expect(index.sourceVersions, isEmpty);
      expect(index.files.keys, ['obt_main', 'activities']);
    });

    test('round-trips through JSON with packs', () {
      final manifest = PublishedManifest.fromJson(
        withPacks({
          'kr': {'events': packJson()},
          'en': {'events': packJson(path: 'packs/en/events.json')},
        }),
      );
      final json = manifest.toJson();
      final again = PublishedManifest.fromJson(json);

      expect(again.toJson(), json);
      expect((json['packs']! as Map).keys, ['kr', 'en']);
      expect(
        ((json['packs']! as Map)['kr'] as Map)['events'],
        packJson()
          ..['files'] = {
            '': {
              'path': 'packs/kr/events.json',
              'sha256': 'abcdef',
              'bytes': 91234,
            },
          },
      );
    });

    test('a region without a pack is not written', () {
      final manifest = PublishedManifest(
        formatVersion: PublishedData.manifestFormatVersion,
        generatedAt: DateTime.utc(2026),
        regions: const {},
        packs: const {RegionCode.kr: {}},
      );

      expect(manifest.toJson().containsKey('packs'), isFalse);
    });

    test('a malformed pack is dropped and the rest is kept', () {
      Map<String, Object?> broken(void Function(Map<String, Object?>) change) {
        final json = packJson();
        change(json);
        return json;
      }

      Map<String, Object?> file(Map<String, Object?> pack) =>
          (pack['files']! as Map)['']! as Map<String, Object?>;

      final malformed = <String, Object?>{
        'not_a_map': 'events',
        'no_format': broken((pack) => pack.remove('formatVersion')),
        'text_format': broken((pack) => pack['formatVersion'] = '1'),
        'no_revision': broken((pack) => pack.remove('buildRevision')),
        'no_version': broken((pack) => pack.remove('versionControl')),
        'bad_sources': broken((pack) => pack['sourceVersions'] = ['en']),
        'bad_source': broken((pack) => pack['sourceVersions'] = {'en': 1}),
        'no_files': broken((pack) => pack.remove('files')),
        'empty_files': broken((pack) => pack['files'] = <String, Object?>{}),
        'bad_file': broken((pack) => pack['files'] = {'': 'events.json'}),
        'bad_shard': broken(
          (pack) => pack['files'] = {'Obt/Main': file(packJson())},
        ),
        'no_path': broken((pack) => file(pack).remove('path')),
        'outside': broken((pack) => file(pack)['path'] = '../events.json'),
        'absolute': broken((pack) => file(pack)['path'] = 'https://x/y.json'),
        'no_hash': broken((pack) => file(pack).remove('sha256')),
        'no_size': broken((pack) => file(pack)['bytes'] = '10'),
        'Bad-Id': packJson(),
      };
      for (final MapEntry(:key, :value) in malformed.entries) {
        if (key != 'Bad-Id') {
          expect(PublishedPack.tryParse(value), isNull, reason: key);
        }
      }

      final manifest = PublishedManifest.fromJson(
        withPacks({
          'kr': {...malformed, 'events': packJson()},
          // A region a newer generator publishes, and one that is no object.
          'xx': {'events': packJson()},
          'jp': 'nonsense',
          // Nothing usable: the region has no packs.
          'tw': {'events': 'nonsense'},
          'en': {'events': packJson(path: 'packs/en/events.json')},
        }),
      );

      expect(manifest.packs.keys, [RegionCode.kr, RegionCode.en]);
      expect(manifest.packs[RegionCode.kr]!.keys, ['events']);
      expect(manifest.packs[RegionCode.en]!.keys, ['events']);
    });

    test('packs do not change how regions are read', () {
      final plain = PublishedManifest.fromJson(manifestJson());
      final withBroken = PublishedManifest.fromJson(
        withPacks({
          'kr': {'events': 'nonsense'},
        }),
      );
      final withGood = PublishedManifest.fromJson(
        withPacks({
          'kr': {'events': packJson()},
        }),
      );

      for (final manifest in [withBroken, withGood]) {
        expect(manifest.regions.keys, [RegionCode.kr]);
        expect(
          manifest.regions[RegionCode.kr]!.toJson(),
          plain.regions[RegionCode.kr]!.toJson(),
        );
        expect(manifest.fingerprint, plain.fingerprint);
      }
      expect(withBroken.toJson(), plain.toJson());
    });

    test('matches the build it came from', () {
      final pack = PublishedPack.tryParse(packJson())!;
      bool matches({
        int formatVersion = 1,
        int buildRevision = 2,
        String versionControl = '68.2.0',
        Map<String, String> sourceVersions = const {
          'cn': '69.0.0',
          'en': '68.1.0',
        },
      }) =>
          pack.matchesBuild(
            formatVersion: formatVersion,
            buildRevision: buildRevision,
            versionControl: versionControl,
            sourceVersions: sourceVersions,
          );

      expect(matches(), isTrue);
      expect(matches(formatVersion: 2), isFalse);
      expect(matches(buildRevision: 3), isFalse);
      expect(matches(versionControl: '68.3.0'), isFalse);
      expect(matches(sourceVersions: const {}), isFalse);
      expect(matches(sourceVersions: const {'en': '68.1.0'}), isFalse);
      expect(
        matches(sourceVersions: const {'en': '68.1.0', 'cn': '70.0.0'}),
        isFalse,
      );
    });
  });
}
