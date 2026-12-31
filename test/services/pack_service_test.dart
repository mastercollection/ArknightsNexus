import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_envelope.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/repositories/file_blob_store.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:arknight_nexus/services/published_manifest_source.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_directories.dart';
import '../support/fake_pack_service.dart';
import '../support/noop_app_logger.dart';
import '../support/pack_fixtures.dart';

const _kr = RegionCode.kr;
const _blobKey = 'packs/kr/test_pack/_.json';

void main() {
  late FakePackSite site;
  late BlobStore store;
  late PublishedManifestSource manifest;
  late CachedPackService service;
  late TestPackSpec spec;

  CachedPackService createService({
    int maxSessionBytes = 16 * 1024 * 1024,
    PublishedManifestSource? manifestSource,
    NexusHttpClient? httpClient,
  }) {
    return CachedPackService(
      httpClient: httpClient ?? site.client,
      manifest: manifestSource ?? manifest,
      store: store,
      logger: NoopAppLogger(),
      maxSessionBytes: maxSessionBytes,
    );
  }

  /// A service as the next app start would have it: the same store, nothing
  /// remembered.
  CachedPackService restart() {
    manifest = PublishedManifestSource(
      httpClient: site.client,
      baseUri: site.base,
    );
    return service = createService();
  }

  setUp(() {
    site = FakePackSite();
    store = MemoryBlobStore();
    spec = TestPackSpec();
    restart();
  });

  Matcher unavailable(PackUnavailableReason reason) => throwsA(
        isA<PackUnavailableFailure>()
            .having((failure) => failure.reason, 'reason', reason)
            .having((failure) => failure.packId, 'packId', spec.id),
      );

  bool isManifest(Uri uri) => uri.path == site.manifestUri.path;

  List<Uri> fileRequests() => [
        for (final uri in site.http.requestedUris)
          if (!isManifest(uri)) uri,
      ];

  int manifestRequests() => site.http.requestedUris.where(isManifest).length;

  /// The manifest request made after a file turned out not to be the listed
  /// one: a URL no HTTP cache can have an answer for.
  Matcher isManifestRefresh() => isA<Uri>()
      .having(isManifest, 'is the manifest', isTrue)
      .having((uri) => uri.queryParameters.keys, 'query', ['t']);

  test('makes no request until a pack is loaded', () {
    site.publish(_kr, spec, {
      '': {'a': 1},
    });

    expect(site.http.requestedUris, isEmpty);
  });

  test('loads a published pack', () async {
    site.publish(_kr, spec, {
      '': {'a': 1, 'b': 2},
    });

    final Map<String, int> data = await service.load(_kr, spec);

    expect(data, {'a': 1, 'b': 2});
    final fileUri = site.fileUri(_kr, spec);
    expect(site.http.requestedUris, [site.manifestUri, fileUri]);
    // The hash in the URL keeps an HTTP cache from answering with the
    // previous deploy's file.
    expect(fileUri.path, '/data/packs/kr/test_pack.json');
    expect(
      fileUri.query,
      'h=${site.pack(_kr, spec).files['']!.sha256.substring(0, 16)}',
    );
  });

  test('loads a spec taken from the untyped registry list', () async {
    site.publish(_kr, spec, {
      '': {'a': 1},
    });
    final List<PackSpec<Object?>> registry = [spec];

    final untyped = await service.load(_kr, registry.single);
    final typed = await service.load<Map<String, int>>(_kr, spec);

    expect(untyped, {'a': 1});
    expect(untyped, isA<Map<String, int>>());
    expect(typed, same(untyped));
  });

  test('concurrent loads share one download', () async {
    site.publish(_kr, spec, {
      '': {'a': 1},
    });
    final List<PackSpec<Object?>> registry = [spec];

    final loaded = await Future.wait<Object?>([
      service.load(_kr, spec),
      service.load(_kr, registry.single),
      service.load(_kr, spec),
    ]);

    expect(loaded[1], same(loaded[0]));
    expect(loaded[2], same(loaded[0]));
    expect(fileRequests(), hasLength(1));
    expect(manifestRequests(), 1);
  });

  test('a second load is served from the session cache', () async {
    site.publish(_kr, spec, {
      '': {'a': 1},
    });
    final first = await service.load(_kr, spec);
    site.http.requestedUris.clear();
    // Not even the stored copy is read again.
    await store.delete(_blobKey);

    final second = await service.load(_kr, spec);

    expect(second, same(first));
    expect(site.http.requestedUris, isEmpty);
  });

  test('loads each shard of a sharded pack', () async {
    spec.sharded = true;
    site.publish(_kr, spec, {
      'a': {'a': 1},
      'b': {'b': 2},
    });

    expect(await service.load(_kr, spec, shard: 'b'), {'b': 2});
    expect(await service.load(_kr, spec, shard: 'a'), {'a': 1});
    expect(fileRequests(), [
      site.fileUri(_kr, spec, 'b'),
      site.fileUri(_kr, spec, 'a'),
    ]);
    await expectLater(
      service.load(_kr, spec),
      unavailable(PackUnavailableReason.notPublished),
    );
    await expectLater(
      service.load(_kr, spec, shard: 'c'),
      unavailable(PackUnavailableReason.notPublished),
    );
    await expectLater(
      service.load(_kr, spec, shard: '../a'),
      unavailable(PackUnavailableReason.notPublished),
    );
  });

  // The same behaviour whether the copy is kept in memory (the web build)
  // or in files (native builds).
  for (final onDisk in [false, true]) {
    group('the stored copy ${onDisk ? 'on disk' : 'in memory'}', () {
      if (onDisk) {
        late Directory tempRoot;

        setUp(() async {
          tempRoot = await Directory.systemTemp.createTemp('pack-service-');
          store = FileBlobStore(FakeAppDirectories(tempRoot));
          restart();
        });

        tearDown(() => tempRoot.delete(recursive: true));
      }

      test('saves the download after a restart', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        site.http.requestedUris.clear();

        final data = await restart().load(_kr, spec);

        expect(data, {'a': 1});
        expect(site.http.requestedUris, [site.manifestUri]);
      });

      test('records which file it is', () async {
        final pack = site.publish(
          _kr,
          spec,
          {
            '': {'a': 1},
          },
          versionControl: '68.2.0',
        );
        await service.load(_kr, spec);

        expect(
          jsonDecode(utf8.decode((await store.read('$_blobKey.meta'))!)),
          {
            'sha256': pack.files['']!.sha256,
            'formatVersion': 1,
            'versionControl': '68.2.0',
          },
        );
        expect(await store.read(_blobKey), hasLength(pack.files['']!.bytes));
      });

      test('is replaced when the site publishes another file', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        site.publish(_kr, spec, {
          '': {'a': 2},
        });
        site.http.requestedUris.clear();

        expect(await restart().load(_kr, spec), {'a': 2});
        expect(fileRequests(), [site.fileUri(_kr, spec)]);

        site.http.requestedUris.clear();
        expect(await restart().load(_kr, spec), {'a': 2});
        expect(fileRequests(), isEmpty);
      });

      test('is served when the site cannot be reached', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        site.client.offline = true;

        expect(await restart().load(_kr, spec), {'a': 1});
      });

      test('is served offline even when it is an older file', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        // The session knows the new manifest, but the file cannot be had.
        restart();
        site.publish(_kr, spec, {
          '': {'a': 2},
        });
        expect(await service.shards(_kr, spec), ['']);
        site.client.offline = true;

        expect(await service.load(_kr, spec), {'a': 1});
      });

      test('in another format is not served offline', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        site.client.offline = true;
        spec.formatVersion = 2;

        await expectLater(
          restart().load(_kr, spec),
          unavailable(PackUnavailableReason.network),
        );
      });

      test('that does not decode is deleted and downloaded again', () async {
        final pack = site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        // Same length, so only the hash can tell.
        final damaged = (await store.read(_blobKey))!.toList();
        damaged[damaged.length - 3] ^= 1;
        await store.write(_blobKey, damaged);
        site.http.requestedUris.clear();

        expect(await restart().load(_kr, spec), {'a': 1});

        expect(fileRequests(), [site.fileUri(_kr, spec)]);
        expect(
          crypto.sha256.convert((await store.read(_blobKey))!).toString(),
          pack.files['']!.sha256,
        );
      });

      test('that does not decode is gone when nothing replaces it', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        await store.write(_blobKey, utf8.encode('{}'));
        site.client.offline = true;

        await expectLater(
          restart().load(_kr, spec),
          unavailable(PackUnavailableReason.network),
        );
        expect(await store.read(_blobKey), isNull);
        expect(await store.read('$_blobKey.meta'), isNull);
      });

      test('with an unreadable meta blob is ignored', () async {
        site.publish(_kr, spec, {
          '': {'a': 1},
        });
        await service.load(_kr, spec);
        site.http.requestedUris.clear();
        for (final meta in ['not json', '{"sha256": 1}', '[]']) {
          await store.write('$_blobKey.meta', utf8.encode(meta));

          expect(await restart().load(_kr, spec), {'a': 1}, reason: meta);
        }
        expect(fileRequests(), hasLength(3));
      });
    });
  }

  group('unavailable', () {
    test('notPublished: the site has no such pack for the region', () async {
      site.publish(RegionCode.en, spec, {
        '': {'a': 1},
      });

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.notPublished),
      );
      expect(site.http.requestedUris, [site.manifestUri]);
    });

    test('notPublished: a disabled spec, without any request', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      await service.load(_kr, spec);
      site.http.requestedUris.clear();
      spec.enabled = false;

      await expectLater(
        restart().load(_kr, spec),
        unavailable(PackUnavailableReason.notPublished),
      );
      expect(await service.shards(_kr, spec), isEmpty);
      expect(site.http.requestedUris, isEmpty);

      const stub = StubPackSpec('events');
      await expectLater(
        service.load(_kr, stub),
        throwsA(isA<PackUnavailableFailure>()),
      );
      expect(site.http.requestedUris, isEmpty);
    });

    test('formatMismatch: the site publishes another format', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      spec.formatVersion = 2;

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.formatMismatch),
      );
      expect(site.http.requestedUris, [site.manifestUri]);
    });

    test('network: no manifest and no stored copy', () async {
      site.client.offline = true;

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.network),
      );

      // Not remembered: the next load tries again.
      site.client.offline = false;
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      expect(await service.load(_kr, spec), {'a': 1});
    });

    test('network: the file cannot be downloaded', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      expect(await service.shards(_kr, spec), ['']);
      site.client.offline = true;

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.network),
      );
    });

    test('network: the site lists a file it does not have', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      site.client.missing.add(site.fileUri(_kr, spec));

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.network),
      );
      // One refresh, and no second try for the same entry.
      expect(manifestRequests(), 2);
      expect(fileRequests(), hasLength(1));
    });

    test('invalid: the file has another size', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      final uri = site.fileUri(_kr, spec);
      final bytes = await site.http.getBytes(uri);
      site.http
        ..registerBytes(uri, bytes.sublist(0, bytes.length - 1))
        ..requestedUris.clear();

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.invalid),
      );
      expect(manifestRequests(), 2);
      expect(fileRequests(), [uri]);
      expect(await store.read(_blobKey), isNull);
    });

    test('invalid: the file has another hash', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      final uri = site.fileUri(_kr, spec);
      final bytes = await site.http.getBytes(uri);
      site.http
        ..registerBytes(
          uri,
          utf8.encode(utf8.decode(bytes).replaceFirst('"a":1', '"a":2')),
        )
        ..requestedUris.clear();

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.invalid),
      );
      expect(manifestRequests(), 2);
      expect(fileRequests(), [uri]);
      expect(await store.read(_blobKey), isNull);
    });

    test('invalid: the envelope names another pack, shard, region or format',
        () async {
      final wrong = <PackEnvelope Function(PackEnvelope)>[
        (e) => _envelope(e, pack: 'other_pack'),
        (e) => _envelope(e, shard: 'other'),
        (e) => _envelope(e, region: RegionCode.en),
        (e) => _envelope(e, formatVersion: 2),
      ];
      for (final envelope in wrong) {
        site.publish(
          _kr,
          spec,
          {
            '': {'a': 1},
          },
          envelope: envelope,
        );
        restart();
        site.http.requestedUris.clear();

        await expectLater(
          service.load(_kr, spec),
          unavailable(PackUnavailableReason.invalid),
        );
        // The file is the one the manifest lists: a refresh cannot help.
        expect(site.http.requestedUris, [
          site.manifestUri,
          site.fileUri(_kr, spec),
        ]);
        expect(await store.read(_blobKey), isNull);
      }
    });

    test('invalid: the file is no envelope', () async {
      for (final content in ['not json', '[]', '{}', '{"pack": "test_pack"}']) {
        site.publishBytes(_kr, spec, {'': utf8.encode(content)});
        restart();

        await expectLater(
          service.load(_kr, spec),
          unavailable(PackUnavailableReason.invalid),
          reason: content,
        );
        expect(await store.read(_blobKey), isNull);
      }
    });

    test('invalid: the data does not decode', () async {
      site.publish(
        _kr,
        spec,
        {
          '': {'a': 1},
        },
        envelope: (e) => _envelope(e, data: {'values': 'text'}),
      );

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.invalid),
      );
      expect(await store.read(_blobKey), isNull);
    });

    test('a failed load is not remembered', () async {
      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.notPublished),
      );
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      await manifest.fetch();

      expect(await service.load(_kr, spec), {'a': 1});
    });
  });

  group('a manifest older than the site', () {
    test('is refreshed when the file is another one, then retried', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      expect(await service.shards(_kr, spec), ['']);
      final oldUri = site.fileUri(_kr, spec);
      // A new deploy: Pages ignores the query and answers with the new file.
      site.publish(_kr, spec, {
        '': {'a': 2},
      });
      final newUri = site.fileUri(_kr, spec);
      site.http
        ..registerBytes(oldUri, await site.http.getBytes(newUri))
        ..requestedUris.clear();

      expect(await service.load(_kr, spec), {'a': 2});

      expect(site.http.requestedUris, [oldUri, isManifestRefresh(), newUri]);
      // The refreshed manifest is what later loads see.
      site.http.requestedUris.clear();
      expect(await service.load(_kr, spec), {'a': 2});
      expect(site.http.requestedUris, isEmpty);
    });

    test('is refreshed when the file is gone, then retried', () async {
      spec.sharded = true;
      site.publish(_kr, spec, {
        'a': {'a': 1},
      });
      expect(await service.shards(_kr, spec), ['a']);
      final oldUri = site.fileUri(_kr, spec, 'a');
      site.publish(_kr, spec, {
        'a': {'a': 2},
      });
      site.client.missing.add(oldUri);
      site.http.requestedUris.clear();

      expect(await service.load(_kr, spec, shard: 'a'), {'a': 2});

      expect(site.http.requestedUris, [
        oldUri,
        isManifestRefresh(),
        site.fileUri(_kr, spec, 'a'),
      ]);
    });

    test('is refreshed past an HTTP cache that still has it', () async {
      // A browser answers a URL it has seen from its own cache for as long
      // as Pages allows, ten minutes.
      final browser = _CachingHttpClient(site.client);
      manifest = PublishedManifestSource(
        httpClient: browser,
        baseUri: site.base,
      );
      service = createService(httpClient: browser);
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      expect(await service.shards(_kr, spec), ['']);
      final oldUri = site.fileUri(_kr, spec);
      site.publish(_kr, spec, {
        '': {'a': 2},
      });
      site.http.registerBytes(
        oldUri,
        await site.http.getBytes(site.fileUri(_kr, spec)),
      );
      // The cache still answers the plain manifest URL with the old deploy.
      final cached = jsonDecode(await browser.getText(site.manifestUri)) as Map;
      expect(
        jsonEncode(cached['packs']),
        isNot(contains(site.pack(_kr, spec).files['']!.sha256)),
      );

      expect(await service.load(_kr, spec), {'a': 2});
    });

    test('reports what the refreshed manifest says about the pack', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      expect(await service.shards(_kr, spec), ['']);
      site.client.missing.add(site.fileUri(_kr, spec));
      site.unpublish(_kr, spec);

      await expectLater(
        service.load(_kr, spec),
        unavailable(PackUnavailableReason.notPublished),
      );
    });

    test('is what packs see until the next refresh', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      await service.load(_kr, spec);
      final other = TestPackSpec(id: 'other_pack');
      site.publish(_kr, other, {
        '': {'z': 26},
      });
      site.http.requestedUris.clear();

      // The session's manifest predates other_pack; a pack that is not
      // listed is no reason to download the manifest again.
      await expectLater(
        service.load(_kr, other),
        throwsA(isA<PackUnavailableFailure>()),
      );
      expect(site.http.requestedUris, isEmpty);

      // The snapshot sync refreshes it on its next check.
      await manifest.fetch();
      expect(await service.load(_kr, other), {'z': 26});
    });
  });

  group('the session cache', () {
    test('drops the least recently used packs over its byte limit', () async {
      final specs = [
        for (final id in ['pack_a', 'pack_b', 'pack_c']) TestPackSpec(id: id),
      ];
      var size = 0;
      for (final spec in specs) {
        size = site
            .publish(_kr, spec, {
              '': {'a': 1},
            })
            .files['']!
            .bytes;
      }
      service = createService(maxSessionBytes: size * 2 + 1);
      final first = await service.load(_kr, specs[0]);
      final second = await service.load(_kr, specs[1]);
      expect(await service.load(_kr, specs[0]), same(first));
      final third = await service.load(_kr, specs[2]);
      site.http.requestedUris.clear();

      // Still cached: the very same objects.
      expect(await service.load(_kr, specs[0]), same(first));
      expect(await service.load(_kr, specs[2]), same(third));
      // Evicted: decoded again, from the stored copy.
      final again = await service.load(_kr, specs[1]);
      expect(again, second);
      expect(again, isNot(same(second)));
      expect(site.http.requestedUris, isEmpty);
    });

    test('keeps nothing larger than its limit', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      service = createService(maxSessionBytes: 1);

      final first = await service.load(_kr, spec);
      final second = await service.load(_kr, spec);

      expect(second, first);
      expect(second, isNot(same(first)));
    });

    test('serves the last data when the manifest cannot be read', () async {
      // A manifest source that never got a manifest, as after a start
      // without a connection that later came and went.
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      final flaky = _ForgetfulManifestSource(site);
      service = createService(manifestSource: flaky);
      final first = await service.load(_kr, spec);
      await store.delete(_blobKey);
      site.client.offline = true;

      expect(await service.load(_kr, spec), same(first));
    });
  });

  group('FakePackService', () {
    late FakePackService fake;

    setUp(() => fake = FakePackService());

    test('serves what was put, typed', () async {
      fake
        ..put(_kr, spec, {'a': 1})
        ..put(_kr, spec, {'b': 2}, shard: 'b');
      final List<PackSpec<Object?>> registry = [spec];

      final Map<String, int> data = await fake.load(_kr, spec);

      expect(data, {'a': 1});
      expect(await fake.load(_kr, registry.single, shard: 'b'), {'b': 2});
      expect(await fake.shards(_kr, spec), ['', 'b']);
      expect(fake.loads, ['kr|test_pack|', 'kr|test_pack|b']);
    });

    test('takes its data keyed by region, pack and shard', () async {
      fake = FakePackService({
        'kr|test_pack|': {'a': 1},
      });

      expect(await fake.load(_kr, spec), {'a': 1});
    });

    test('does not publish anything else', () async {
      fake.put(_kr, spec, {'a': 1});

      await expectLater(
        fake.load(RegionCode.en, spec),
        unavailable(PackUnavailableReason.notPublished),
      );
      await expectLater(
        fake.load(_kr, spec, shard: 'b'),
        unavailable(PackUnavailableReason.notPublished),
      );
      expect(await fake.shards(RegionCode.en, spec), isEmpty);
    });

    test('fails a pack with the given reason', () async {
      fake
        ..put(_kr, spec, {'a': 1})
        ..put(RegionCode.en, spec, {'a': 1})
        ..fail(_kr, spec.id, PackUnavailableReason.network);

      await expectLater(
        fake.load(_kr, spec),
        unavailable(PackUnavailableReason.network),
      );
      expect(await fake.shards(_kr, spec), isEmpty);
      expect(await fake.load(RegionCode.en, spec), {'a': 1});
    });
  });

  group('shards', () {
    test('lists the published shard names, sorted', () async {
      spec.sharded = true;
      site.publish(_kr, spec, {
        'obt_main': {'a': 1},
        'activities': {'b': 2},
        '': {'c': 3},
      });

      expect(await service.shards(_kr, spec), ['', 'activities', 'obt_main']);
      expect(await service.shards(RegionCode.en, spec), isEmpty);
      expect(site.http.requestedUris, [site.manifestUri]);
    });

    test('is empty for another format', () async {
      site.publish(_kr, spec, {
        '': {'a': 1},
      });
      spec.formatVersion = 2;

      expect(await service.shards(_kr, spec), isEmpty);
    });

    test('is empty when the manifest cannot be read', () async {
      site.client.offline = true;
      expect(await service.shards(_kr, spec), isEmpty);

      site.client.offline = false;
      site.http.registerText(site.manifestUri, 'not json');
      expect(await service.shards(_kr, spec), isEmpty);
    });
  });
}

PackEnvelope _envelope(
  PackEnvelope envelope, {
  String? pack,
  String? shard,
  RegionCode? region,
  int? formatVersion,
  Map<String, Object?>? data,
}) {
  return PackEnvelope(
    pack: pack ?? envelope.pack,
    shard: shard ?? envelope.shard,
    formatVersion: formatVersion ?? envelope.formatVersion,
    buildRevision: envelope.buildRevision,
    region: region ?? envelope.region,
    versionControl: envelope.versionControl,
    sourceVersions: envelope.sourceVersions,
    data: data ?? envelope.data,
  );
}

/// Answers a URL it was asked before with what it answered then, as a
/// browser's HTTP cache does within the lifetime the site allows.
class _CachingHttpClient implements NexusHttpClient {
  _CachingHttpClient(this._inner);

  final NexusHttpClient _inner;
  final _texts = <Uri, String>{};
  final _bytes = <Uri, Uint8List>{};

  @override
  Future<String> getText(Uri uri) async =>
      _texts[uri] ??= await _inner.getText(uri);

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) async =>
      HttpTextResponse(await getText(uri));

  @override
  Future<Uint8List> getBytes(Uri uri) async =>
      _bytes[uri] ??= await _inner.getBytes(uri);
}

/// A manifest source that downloads the manifest for every caller, so a
/// connection that goes away takes the manifest with it.
class _ForgetfulManifestSource extends PublishedManifestSource {
  _ForgetfulManifestSource(FakePackSite site)
      : super(httpClient: site.client, baseUri: site.base);

  @override
  Future<PublishedManifest> current() => fetch();
}
