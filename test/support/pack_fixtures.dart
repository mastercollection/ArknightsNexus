import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_envelope.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:crypto/crypto.dart' as crypto;

import 'fake_http_client.dart';

/// The one upstream table [TestPackSpec] reads: `{"values": {"a": 1}}`.
const testPackTable = 'test_pack_table.json';

/// The one story script [TestPackSpec] reads.
const testPackScript = 'obt/test/level_test_01';

/// A pack for tests: the `values` of [testPackTable] as a name to number
/// map, plus the values only a source region has. Every knob a test turns
/// is a field, so one instance can be changed between two builds.
///
/// With [sharded] each value is its own shard, named after its key. With
/// [needsLevels] the number of level files is added as `levels`, with
/// [needsScripts] the length of [testPackScript] as `script` when it is there.
class TestPackSpec extends PackSpec<Map<String, int>> {
  TestPackSpec({
    this.id = 'test_pack',
    this.formatVersion = 1,
    this.buildRevision = 1,
    this.enabled = true,
    this.sources = const [],
    this.sharded = false,
    this.needsLevels = false,
    this.needsScripts = false,
    this.throwOnNormalize = false,
  });

  @override
  String id;
  @override
  int formatVersion;
  @override
  int buildRevision;
  @override
  bool enabled;
  @override
  bool needsLevels;
  @override
  bool needsScripts;

  /// [sourceRegions] of every region that is not itself one of them.
  List<RegionCode> sources;
  bool sharded;
  bool throwOnNormalize;

  /// How often [normalize] ran.
  int normalizeCalls = 0;

  @override
  List<String> get tables => const [testPackTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) =>
      sources.contains(region) ? const [] : sources;

  @override
  Map<String, Map<String, int>> normalize(PackInput input) {
    normalizeCalls++;
    if (throwOnNormalize) {
      throw StateError('TestPackSpec was told to fail');
    }
    final values = <String, int>{
      // The region's own value wins, then the first source's.
      for (final source in input.sources.values.toList().reversed)
        ..._values(source.tables[testPackTable]),
      ..._values(input.tables[testPackTable]),
    };
    final levels = input.levels;
    if (levels != null) {
      values['levels'] = levels.levelIds().length;
    }
    if (input.scripts?.read(testPackScript) case final script?) {
      values['script'] = script.length;
    }
    final keys = values.keys.toList()..sort();
    if (sharded) {
      return {
        for (final key in keys) key: {key: values[key]!},
      };
    }
    return {
      '': {for (final key in keys) key: values[key]!},
    };
  }

  @override
  Map<String, Object?> encode(Map<String, int> data) => {'values': data};

  @override
  Map<String, int> decode(Map<String, Object?> json) => _values(json);

  static Map<String, int> _values(Map<String, Object?>? json) => {
        for (final MapEntry(:key, :value) in (json!['values']! as Map).entries)
          key as String: (value as num).toInt(),
      };
}

/// Serves [region]'s `data_version.txt` and the table [TestPackSpec] reads.
void registerTestPackTable(
  FakeHttpClient http,
  RegionCode region,
  Map<String, int> values, {
  String versionControl = '1.0.0',
}) {
  http
    ..registerText(
      region.descriptor.dataVersionUri,
      'VersionControl:$versionControl\n',
    )
    ..registerText(
      region.descriptor.tableUri(testPackTable),
      jsonEncode({'values': values}),
    );
}

/// A [LevelDirectory] over level files held in memory, by level id.
class FakeLevelDirectory implements LevelDirectory {
  const FakeLevelDirectory(this.files);

  final Map<String, Map<String, Object?>> files;

  @override
  Iterable<String> levelIds([String folder = '']) => [
        for (final id in files.keys)
          if (folder.isEmpty || id.startsWith('$folder/')) id,
      ]..sort();

  @override
  Map<String, Object?>? read(String levelId) => files[levelId];
}

/// Answers like GitHub Pages in front of a [FakeHttpClient]: a file that
/// was never registered is a 404, which the fake only reports for text, and
/// a query the fake does not know is ignored (`manifest.json?t=...` is
/// `manifest.json`). [missing] URIs are 404 too, and [offline] fails every
/// request the way a dead connection does.
class PagesHttpClient implements NexusHttpClient {
  PagesHttpClient(this.inner);

  final FakeHttpClient inner;
  final missing = <Uri>{};
  bool offline = false;

  List<Uri> get requestedUris => inner.requestedUris;

  @override
  Future<String> getText(Uri uri) => _answer(uri, inner.getText);

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) =>
      _answer(uri, inner.getTextWithRevision);

  @override
  Future<Uint8List> getBytes(Uri uri) => _answer(uri, inner.getBytes);

  Future<T> _answer<T>(Uri uri, Future<T> Function(Uri uri) get) async {
    if (offline) {
      inner.requestedUris.add(uri);
      throw NetworkFailure('GET $uri failed: offline');
    }
    if (missing.contains(uri)) {
      inner.requestedUris.add(uri);
      throw NetworkFailure('GET $uri failed with HTTP 404', statusCode: 404);
    }
    try {
      return await get(uri);
    } on NetworkFailure catch (error) {
      if (error.statusCode != null && error.statusCode != 404) {
        rethrow;
      }
      if (uri.hasQuery) {
        final served = get(Uri.parse('$uri'.split('?').first));
        // The fake lists a request the moment it is called. One request was
        // made, and it is already in the list with its query.
        inner.requestedUris.removeLast();
        try {
          return await served;
        } on NetworkFailure {
          // No such file either way.
        }
      }
      throw NetworkFailure(error.message, statusCode: 404);
    }
  }
}

/// Serves a built `data/` folder ([dataDir]: the manifest, snapshots, pack
/// files) from [http] under [base]. Returns its manifest.
///
/// [FakeHttpClient] matches whole URIs, so a pack file is registered twice:
/// under the `?h=` URL the app requests ([PublishedData.packFileUri]) and
/// under its plain URL, which the generator copies a previous site from.
Future<PublishedManifest> servePublishedData(
  FakeHttpClient http,
  Directory dataDir,
  Uri base,
) async {
  final manifestFile = File('${dataDir.path}/${PublishedData.manifestFile}');
  final manifest = PublishedManifest.fromJson(
    jsonDecode(await manifestFile.readAsString()) as Map<String, Object?>,
  );
  final packFiles = {
    for (final packs in manifest.packs.values)
      for (final pack in packs.values)
        for (final file in pack.files.values) file.path: file,
  };
  await for (final entity in dataDir.list(recursive: true)) {
    if (entity is! File) {
      continue;
    }
    final relative = entity.uri.path.substring(dataDir.uri.path.length);
    final bytes = await entity.readAsBytes();
    http.registerBytes(PublishedData.fileUri(base, relative), bytes);
    if (relative == PublishedData.manifestFile) {
      http.registerText(PublishedData.manifestUri(base), utf8.decode(bytes));
    }
    final packFile = packFiles[relative];
    if (packFile != null) {
      http.registerBytes(PublishedData.packFileUri(base, packFile), bytes);
    }
  }
  return manifest;
}

/// Writes a `manifest.json` that lists [packs] and no region, as the
/// generator would after building only packs.
Future<PublishedManifest> writePackManifest(
  Directory dataDir,
  Map<RegionCode, Map<String, PublishedPack>> packs,
) async {
  final manifest = PublishedManifest(
    formatVersion: PublishedData.manifestFormatVersion,
    generatedAt: DateTime.utc(2026),
    regions: const {},
    packs: packs,
  );
  await dataDir.create(recursive: true);
  await File('${dataDir.path}/${PublishedData.manifestFile}').writeAsString(
    const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
  );
  return manifest;
}

/// A published site that holds only packs, kept in memory: what a pack
/// consumer's test needs to run the real `CachedPackService`.
///
/// Give the service [client] (and a `PublishedManifestSource` over [client]
/// and [base]). Every [publish] and [unpublish] also replaces the manifest,
/// like a deploy.
class FakePackSite {
  FakePackSite({Uri? base})
      : base = base ?? Uri.parse('https://pages.test/data/') {
    _deployManifest();
  }

  final Uri base;
  final http = FakeHttpClient();
  late final client = PagesHttpClient(http);
  final _packs = <RegionCode, Map<String, PublishedPack>>{};

  Uri get manifestUri => PublishedData.manifestUri(base);

  PublishedManifest get manifest => PublishedManifest(
        formatVersion: PublishedData.manifestFormatVersion,
        generatedAt: DateTime.utc(2026),
        regions: const {},
        packs: _packs,
      );

  /// The manifest entry of a published pack.
  PublishedPack pack(RegionCode region, PackSpec<Object?> spec) =>
      _packs[region]![spec.id]!;

  /// The URL the app downloads a published pack file from.
  Uri fileUri(
    RegionCode region,
    PackSpec<Object?> spec, [
    String shard = '',
  ]) =>
      PublishedData.packFileUri(base, pack(region, spec).files[shard]!);

  /// Publishes [shards] (shard name to data; '' for an unsharded pack) as
  /// [region]'s files of [spec], replacing what was there. [envelope] may
  /// change what a file says about itself before it is written.
  PublishedPack publish<T>(
    RegionCode region,
    PackSpec<T> spec,
    Map<String, T> shards, {
    String versionControl = '1.0.0',
    Map<String, String> sourceVersions = const {},
    PackEnvelope Function(PackEnvelope envelope)? envelope,
  }) {
    return publishBytes(
      region,
      spec,
      {
        for (final MapEntry(key: shard, value: data) in shards.entries)
          shard: utf8.encode(
            jsonEncode(
              (envelope ?? (e) => e)(
                PackEnvelope(
                  pack: spec.id,
                  shard: shard,
                  formatVersion: spec.formatVersion,
                  buildRevision: spec.buildRevision,
                  region: region,
                  versionControl: versionControl,
                  sourceVersions: sourceVersions,
                  data: spec.encode(data),
                ),
              ).toJson(),
            ),
          ),
      },
      versionControl: versionControl,
      sourceVersions: sourceVersions,
    );
  }

  /// Publishes [files] (shard name to file content) as they are, listed
  /// with their real size and SHA-256: for files that are not what a
  /// generator would write.
  PublishedPack publishBytes(
    RegionCode region,
    PackSpec<Object?> spec,
    Map<String, List<int>> files, {
    String versionControl = '1.0.0',
    Map<String, String> sourceVersions = const {},
  }) {
    final published = <String, PublishedFile>{};
    for (final MapEntry(key: shard, value: bytes) in files.entries) {
      final file = PublishedFile(
        path: PublishedData.packPath(region, spec.id, shard),
        sha256: crypto.sha256.convert(bytes).toString(),
        bytes: bytes.length,
      );
      published[shard] = file;
      http.registerBytes(PublishedData.packFileUri(base, file), bytes);
    }
    final pack = PublishedPack(
      formatVersion: spec.formatVersion,
      buildRevision: spec.buildRevision,
      versionControl: versionControl,
      sourceVersions: sourceVersions,
      files: published,
    );
    (_packs[region] ??= {})[spec.id] = pack;
    _deployManifest();
    return pack;
  }

  /// Takes the pack out of the manifest. Its files stay where they were.
  void unpublish(RegionCode region, PackSpec<Object?> spec) {
    _packs[region]?.remove(spec.id);
    _deployManifest();
  }

  void _deployManifest() {
    http.registerText(manifestUri, jsonEncode(manifest.toJson()));
  }
}
