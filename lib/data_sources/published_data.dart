import '../core/errors/app_failure.dart';
import '../domain/packs/pack_spec.dart';
import 'region_code.dart';

/// Pre-normalized region snapshots published on GitHub Pages by
/// `.github/workflows/pages.yml` (`tool/build_snapshots.dart`).
///
/// Layout under [baseUri]: `manifest.json` lists every published region;
/// each region's snapshot lives at the manifest's relative `path`,
/// `v{schemaVersion}/{region}/snapshot.json`.
///
/// Data packs (`PackSpec`) sit next to the snapshots, outside the schema
/// folder because their format is versioned per pack:
/// `packs/{region}/{pack}.json`, or `packs/{region}/{pack}/{shard}.json` for
/// a sharded pack. The manifest lists them under `packs`.
class PublishedData {
  const PublishedData._();

  /// The published `data/` directory. Override for a local or forked site
  /// with `--dart-define=NEXUS_DATA_BASE_URL=http://127.0.0.1:8080/data/`.
  static const baseUrl = String.fromEnvironment(
    'NEXUS_DATA_BASE_URL',
    defaultValue: 'https://mastercollection.github.io/ArknightsNexus/data/',
  );

  static Uri get baseUri => Uri.parse(baseUrl);

  static const manifestFile = 'manifest.json';

  /// [PublishedManifest.formatVersion] this app reads.
  static const manifestFormatVersion = 1;

  static Uri manifestUri(Uri base) => _directory(base).resolve(manifestFile);

  /// Resolves a manifest-relative [path] against [base].
  static Uri fileUri(Uri base, String path) => _directory(base).resolve(path);

  /// Where the generator writes a region's snapshot, relative to `data/`.
  static String snapshotPath(int schemaVersion, RegionCode region) =>
      'v$schemaVersion/${region.value}/snapshot.json';

  /// Where the generator writes a pack file, relative to `data/`.
  static String packPath(
    RegionCode region,
    String packId, [
    String shard = '',
  ]) =>
      shard.isEmpty
          ? 'packs/${region.value}/$packId.json'
          : 'packs/${region.value}/$packId/$shard.json';

  /// Where the app downloads a pack [file] from. The query carries the
  /// start of the file's SHA-256, so an HTTP cache never answers a new
  /// manifest with the previous deploy's file of the same path.
  static Uri packFileUri(Uri base, PublishedFile file) {
    final sha256 = file.sha256;
    return fileUri(base, file.path).replace(
      query: 'h=${sha256.length > 16 ? sha256.substring(0, 16) : sha256}',
    );
  }

  static Uri _directory(Uri base) =>
      base.path.endsWith('/') ? base : base.replace(path: '${base.path}/');
}

/// `manifest.json`.
class PublishedManifest {
  const PublishedManifest({
    required this.formatVersion,
    required this.generatedAt,
    this.fingerprint,
    required this.regions,
    this.packs = const {},
  });

  final int formatVersion;
  final DateTime generatedAt;

  /// Hash of the generator inputs (generator, normalizers, models, site) of
  /// the build that wrote this manifest. Unchanged regions are copied from
  /// the previous site only while it matches.
  final String? fingerprint;

  final Map<RegionCode, PublishedRegion> regions;

  /// The data packs published per region, by pack id. Independent of
  /// [regions]: a pack is listed whenever its files are on the site, whatever
  /// happened to the region's snapshot.
  final Map<RegionCode, Map<String, PublishedPack>> packs;

  factory PublishedManifest.fromJson(Map<String, Object?> json) {
    final formatVersion = json['formatVersion'];
    if (formatVersion is! int) {
      throw const ParseFailure(
        'Manifest requires an integer formatVersion',
        source: 'formatVersion',
      );
    }
    if (formatVersion != PublishedData.manifestFormatVersion) {
      throw ParseFailure(
        'Unsupported manifest format: $formatVersion',
        source: 'formatVersion',
      );
    }
    final regions = <RegionCode, PublishedRegion>{};
    final rawRegions = json['regions'];
    if (rawRegions is! Map) {
      throw const ParseFailure(
        'Manifest requires a regions object',
        source: 'regions',
      );
    }
    for (final MapEntry(:key, :value) in rawRegions.entries) {
      final RegionCode region;
      try {
        region = RegionCode.parse(key as String);
      } on FormatException {
        // A region a newer generator publishes; this app cannot use it.
        continue;
      }
      regions[region] = PublishedRegion.fromJson(
        Map<String, Object?>.from(value as Map),
      );
    }
    return PublishedManifest(
      formatVersion: formatVersion,
      generatedAt: DateTime.parse(json['generatedAt'] as String),
      fingerprint: json['fingerprint'] as String?,
      regions: regions,
      packs: _parsePacks(json['packs']),
    );
  }

  /// Reads `packs` entry by entry: a newer generator may publish regions,
  /// packs or fields this app does not know, and one bad entry must not cost
  /// the others (or the snapshots).
  static Map<RegionCode, Map<String, PublishedPack>> _parsePacks(Object? json) {
    final packs = <RegionCode, Map<String, PublishedPack>>{};
    if (json is! Map) {
      return packs;
    }
    for (final MapEntry(key: regionKey, value: rawRegion) in json.entries) {
      if (regionKey is! String || rawRegion is! Map) {
        continue;
      }
      final RegionCode region;
      try {
        region = RegionCode.parse(regionKey);
      } on FormatException {
        continue;
      }
      final entries = <String, PublishedPack>{};
      for (final MapEntry(key: packId, :value) in rawRegion.entries) {
        final pack = PublishedPack.tryParse(value);
        if (packId is String && isValidPackId(packId) && pack != null) {
          entries[packId] = pack;
        }
      }
      if (entries.isNotEmpty) {
        packs[region] = entries;
      }
    }
    return packs;
  }

  Map<String, Object?> toJson() {
    return {
      'formatVersion': formatVersion,
      'generatedAt': generatedAt.toIso8601String(),
      'fingerprint': fingerprint,
      'regions': {
        for (final region in RegionCode.values)
          if (regions[region] != null) region.value: regions[region]!.toJson(),
      },
      // Left out while no pack is published, so the file stays what it was
      // before packs existed.
      if (packs.values.any((entries) => entries.isNotEmpty))
        'packs': {
          for (final region in RegionCode.values)
            if (packs[region]?.isNotEmpty ?? false)
              region.value: {
                for (final MapEntry(:key, :value) in packs[region]!.entries)
                  key: value.toJson(),
              },
        },
    };
  }
}

/// One region of the manifest.
class PublishedRegion {
  const PublishedRegion({
    required this.schemaVersion,
    required this.versionControl,
    required this.sourceRevision,
    required this.fetchedAt,
    required this.operatorCount,
    required this.snapshot,
    this.unreleasedSourceVersions = const {},
  });

  /// `RegionSnapshot.schemaVersion` of the published snapshot.
  final int schemaVersion;

  /// Upstream `VersionControl` the snapshot was built from.
  final String versionControl;
  final String sourceRevision;

  /// The snapshot's own `fetchedAt`: when the generator normalized it.
  final DateTime fetchedAt;
  final int operatorCount;
  final PublishedFile snapshot;

  /// `VersionControl` per region code whose unreleased operators the
  /// snapshot includes (`RegionSnapshot.unreleasedSourceVersions`). The
  /// snapshot changes when any of them does, even if [versionControl]
  /// does not.
  final Map<String, String> unreleasedSourceVersions;

  /// Whether a snapshot built from [versionControl] plus [sourceVersions]
  /// is this entry's content.
  bool matchesVersions(
    String versionControl,
    Map<String, String> sourceVersions,
  ) {
    if (versionControl != this.versionControl ||
        sourceVersions.length != unreleasedSourceVersions.length) {
      return false;
    }
    return sourceVersions.entries.every(
      (entry) => unreleasedSourceVersions[entry.key] == entry.value,
    );
  }

  factory PublishedRegion.fromJson(Map<String, Object?> json) {
    final files = Map<String, Object?>.from(json['files'] as Map);
    final sources = json['unreleasedSourceVersions'];
    return PublishedRegion(
      schemaVersion: (json['schemaVersion'] as num).toInt(),
      versionControl: json['versionControl'] as String,
      sourceRevision: json['sourceRevision'] as String,
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      operatorCount: (json['operatorCount'] as num).toInt(),
      snapshot: PublishedFile.fromJson(
        Map<String, Object?>.from(files['snapshot'] as Map),
      ),
      unreleasedSourceVersions: sources is Map
          ? {
              for (final MapEntry(:key, :value) in sources.entries)
                key as String: value as String,
            }
          : const {},
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'versionControl': versionControl,
      'sourceRevision': sourceRevision,
      'fetchedAt': fetchedAt.toIso8601String(),
      'operatorCount': operatorCount,
      'unreleasedSourceVersions': unreleasedSourceVersions,
      'files': {'snapshot': snapshot.toJson()},
    };
  }
}

/// One data pack of one region in the manifest.
class PublishedPack {
  const PublishedPack({
    required this.formatVersion,
    required this.buildRevision,
    required this.versionControl,
    this.sourceVersions = const {},
    required this.files,
  });

  /// `PackSpec.formatVersion` of the published files; the app loads them
  /// only when it equals its own spec's.
  final int formatVersion;

  /// `PackSpec.buildRevision` of the generator that wrote the files.
  final int buildRevision;

  /// Upstream `VersionControl` of the region the pack was built from. It may
  /// differ from the region snapshot's: the two are built separately.
  final String versionControl;

  /// `VersionControl` per source region code the pack was built from.
  final Map<String, String> sourceVersions;

  /// Shard name to file.
  final Map<String, PublishedFile> files;

  /// Whether a pack built by a spec with these version numbers from
  /// [versionControl] plus [sourceVersions] is this entry's content.
  bool matchesBuild({
    required int formatVersion,
    required int buildRevision,
    required String versionControl,
    required Map<String, String> sourceVersions,
  }) {
    if (formatVersion != this.formatVersion ||
        buildRevision != this.buildRevision ||
        versionControl != this.versionControl ||
        sourceVersions.length != this.sourceVersions.length) {
      return false;
    }
    return sourceVersions.entries.every(
      (entry) => this.sourceVersions[entry.key] == entry.value,
    );
  }

  /// Null for anything malformed (wrong type, bad path, empty `files`).
  static PublishedPack? tryParse(Object? json) {
    if (json is! Map) {
      return null;
    }
    final formatVersion = json['formatVersion'];
    final buildRevision = json['buildRevision'];
    final versionControl = json['versionControl'];
    final rawSources = json['sourceVersions'];
    final rawFiles = json['files'];
    if (formatVersion is! int ||
        buildRevision is! int ||
        versionControl is! String ||
        rawFiles is! Map ||
        rawFiles.isEmpty ||
        (rawSources != null && rawSources is! Map)) {
      return null;
    }
    final sourceVersions = <String, String>{};
    if (rawSources is Map) {
      for (final MapEntry(:key, :value) in rawSources.entries) {
        if (key is! String || value is! String) {
          return null;
        }
        sourceVersions[key] = value;
      }
    }
    final files = <String, PublishedFile>{};
    for (final MapEntry(key: shard, :value) in rawFiles.entries) {
      if (shard is! String || !isValidPackShard(shard) || value is! Map) {
        return null;
      }
      final path = value['path'];
      final sha256 = value['sha256'];
      final bytes = value['bytes'];
      if (path is! String || sha256 is! String || bytes is! int || bytes < 0) {
        return null;
      }
      try {
        files[shard] = PublishedFile.fromJson({
          'path': path,
          'sha256': sha256,
          'bytes': bytes,
        });
      } on ParseFailure {
        return null;
      }
    }
    return PublishedPack(
      formatVersion: formatVersion,
      buildRevision: buildRevision,
      versionControl: versionControl,
      sourceVersions: sourceVersions,
      files: files,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'formatVersion': formatVersion,
      'buildRevision': buildRevision,
      'versionControl': versionControl,
      'sourceVersions': sourceVersions,
      'files': {
        for (final MapEntry(:key, :value) in files.entries) key: value.toJson(),
      },
    };
  }
}

/// A published file: path relative to the manifest, SHA-256 and size of
/// the bytes as written (before any transport compression).
class PublishedFile {
  const PublishedFile({
    required this.path,
    required this.sha256,
    required this.bytes,
  });

  final String path;
  final String sha256;
  final int bytes;

  factory PublishedFile.fromJson(Map<String, Object?> json) {
    final path = json['path'] as String;
    // Paths are generator-written and relative; refuse anything that could
    // point outside the published data directory.
    if (path.isEmpty ||
        path.startsWith('/') ||
        path.contains('..') ||
        path.contains('://')) {
      throw ParseFailure('Invalid published file path: $path', source: 'path');
    }
    return PublishedFile(
      path: path,
      sha256: (json['sha256'] as String).toLowerCase(),
      bytes: (json['bytes'] as num).toInt(),
    );
  }

  Map<String, Object?> toJson() {
    return {'path': path, 'sha256': sha256, 'bytes': bytes};
  }
}
