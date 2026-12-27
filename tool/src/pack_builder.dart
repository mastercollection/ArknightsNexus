import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/published_data.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_envelope.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

/// What happened to one pack of one region during a build.
enum PackBuildOutcome {
  /// Built from the upstream tables.
  generated,

  /// Copied from the previous site: same spec versions and same upstream
  /// versions of the region and of the pack's source regions.
  reused,

  /// Generation failed; the previous site's copy was kept instead.
  keptPrevious,

  /// Not built because the builder has no level files or story scripts for
  /// the region, or has them at another data version than the region's
  /// tables; the previous site's copy was kept when there is one in the
  /// spec's format.
  skipped,

  /// Not built, and no previous copy was kept in its place: generation
  /// failed and there was none in the spec's format, or there was one and it
  /// could not be copied (whether generation failed or was skipped).
  failed,
}

class PackBuildReport {
  const PackBuildReport({
    required this.region,
    required this.packId,
    required this.outcome,
    this.entry,
    this.message,
  });

  final RegionCode region;
  final String packId;
  final PackBuildOutcome outcome;

  /// The manifest entry; null when the pack is not published for the region.
  final PublishedPack? entry;
  final String? message;
}

/// A [LevelDirectory] that knows which data version its files are.
///
/// Level files come from a checkout made before the build, the tables and
/// the version a pack is published under from requests made during it. When
/// upstream moved in between, a pack built from both would carry a version
/// its level files are not; the builder skips it instead and the next run
/// builds it from a fresh checkout.
abstract interface class VersionedLevelDirectory implements LevelDirectory {
  /// The `VersionControl` the level files belong to; null when unknown,
  /// which is not checked.
  String? get versionControl;
}

/// The same for a region's story scripts, which come from a checkout too.
abstract interface class VersionedScriptDirectory implements ScriptDirectory {
  /// The `VersionControl` the scripts belong to; null when unknown, which is
  /// not checked.
  String? get versionControl;
}

/// Builds the data packs of the published `data/` directory, one region at
/// a time: every enabled [PackSpec] becomes `packs/{region}/{id}.json` (or
/// one file per shard) plus an entry for the manifest's `packs` map.
///
/// Each pack stands alone. Whether it is rebuilt depends only on its own
/// spec versions and the upstream versions it was built from, not on the
/// generator fingerprint: a fix to a normalizer must bump
/// [PackSpec.buildRevision], a change of shape [PackSpec.formatVersion]. And
/// a pack that fails keeps its previous copy or is left out; it never fails
/// the region or the other packs.
class PackBuilder {
  PackBuilder({
    required NexusHttpClient httpClient,
    required Directory outDir,
    required List<PackSpec<Object?>> specs,
    void Function(String line)? log,
    LevelDirectory? Function(RegionCode region)? levels,
    ScriptDirectory? Function(RegionCode region)? scripts,
  })  : _httpClient = httpClient,
        _outDir = outDir,
        _specs = specs,
        _log = log ?? print,
        _levels = levels,
        _scripts = scripts;

  final NexusHttpClient _httpClient;
  final Directory _outDir;
  final List<PackSpec<Object?>> _specs;
  final void Function(String line) _log;
  final LevelDirectory? Function(RegionCode region)? _levels;
  final ScriptDirectory? Function(RegionCode region)? _scripts;

  /// Builds or reuses every enabled spec for [region]. Never throws.
  /// [tableBodies] are tables the caller already downloaded for the region
  /// (file name to JSON text).
  ///
  /// [previous] are the region's packs in the previous manifest and
  /// [previousBaseUri] the `data/` directory their paths are relative to.
  Future<List<PackBuildReport>> buildRegion(
    RegionCode region, {
    required Future<DataVersion> Function(RegionCode region) versionOf,
    Map<String, PublishedPack> previous = const {},
    Uri? previousBaseUri,
    Map<String, String> tableBodies = const {},
  }) async {
    final reports = <PackBuildReport>[];
    // Shared by the region's packs and dropped with them: a table is tens of
    // megabytes once decoded.
    final tables = _Tables(_httpClient, region, tableBodies);
    for (final spec in _specs) {
      try {
        if (!spec.enabled) {
          continue;
        }
        reports.add(
          await _build(
            region,
            spec,
            tables: tables,
            versionOf: versionOf,
            previous: previousBaseUri == null ? null : previous[spec.id],
            previousBaseUri: previousBaseUri,
          ),
        );
      } catch (error) {
        reports.add(
          PackBuildReport(
            region: region,
            packId: spec.id,
            outcome: PackBuildOutcome.failed,
            message: '$error',
          ),
        );
      }
    }
    return reports;
  }

  Future<PackBuildReport> _build(
    RegionCode region,
    PackSpec<Object?> spec, {
    required _Tables tables,
    required Future<DataVersion> Function(RegionCode region) versionOf,
    required PublishedPack? previous,
    required Uri? previousBaseUri,
  }) async {
    final kept =
        previousBaseUri == null ? null : keepable(region, spec, previous);

    /// Step back to [kept] after generation did not happen.
    Future<PackBuildReport> keepPrevious(
      PackBuildOutcome outcome,
      String message,
    ) async {
      var lost = false;
      if (kept != null) {
        try {
          await _copyPrevious(kept, previousBaseUri!);
          return PackBuildReport(
            region: region,
            packId: spec.id,
            outcome: outcome,
            entry: kept,
            message: message,
          );
        } catch (error) {
          message = '$message; previous copy unusable ($error)';
          lost = true;
        }
      }
      // A pack the site had and this build takes away is a failure whatever
      // kept it from being built: a skip is only quiet while it costs
      // nothing. (The lists of regions that need level files or scripts go
      // by the manifest alone, so a copy that turns out broken is first seen
      // here, with none of them at hand.)
      return PackBuildReport(
        region: region,
        packId: spec.id,
        outcome: lost || outcome == PackBuildOutcome.keptPrevious
            ? PackBuildOutcome.failed
            : outcome,
        message: message,
      );
    }

    try {
      if (!isValidPackId(spec.id)) {
        throw FormatException('Invalid pack id: ${spec.id}');
      }
      final version = await versionOf(region);
      final sourceVersions = {
        for (final source in spec.sourceRegions(region))
          source: await versionOf(source),
      };
      final sourceVersionControls = {
        for (final MapEntry(:key, :value) in sourceVersions.entries)
          key.value: value.versionControl,
      };

      if (kept != null &&
          isCurrent(
            region,
            spec,
            kept,
            versionControl: version.versionControl,
            sourceVersions: sourceVersionControls,
          )) {
        try {
          await _copyPrevious(kept, previousBaseUri!);
          return PackBuildReport(
            region: region,
            packId: spec.id,
            outcome: PackBuildOutcome.reused,
            entry: kept,
          );
        } catch (error) {
          _log('${region.value}/${spec.id}: previous copy unusable '
              '(${_oneLine('$error')}); regenerating');
        }
      }

      final levels = spec.needsLevels ? _levels?.call(region) : null;
      final scripts = spec.needsScripts ? _scripts?.call(region) : null;
      final lacking = [
        if (spec.needsLevels)
          _lacking(
            'level files',
            region,
            version,
            there: levels != null,
            versionControl: levels is VersionedLevelDirectory
                ? levels.versionControl
                : null,
          ),
        if (spec.needsScripts)
          _lacking(
            'story scripts',
            region,
            version,
            there: scripts != null,
            versionControl: scripts is VersionedScriptDirectory
                ? scripts.versionControl
                : null,
          ),
      ].nonNulls;
      if (lacking.isNotEmpty) {
        return await keepPrevious(
          PackBuildOutcome.skipped,
          lacking.join('; '),
        );
      }

      final input = PackInput(
        region: region,
        version: version,
        tables: {
          for (final file in spec.tables)
            file: await tables.table(region, file),
        },
        sources: {
          for (final MapEntry(key: source, value: sourceVersion)
              in sourceVersions.entries)
            source: PackSource(
              version: sourceVersion,
              tables: {
                for (final file in spec.sourceTables)
                  file: await tables.table(source, file),
              },
            ),
        },
        levels: levels,
        scripts: scripts,
      );
      final shards = spec.normalize(input);

      // Everything is encoded before anything is written, so a pack that
      // fails half way leaves no file behind.
      final encoded = <String, Uint8List>{};
      for (final shard in shards.keys.toList()..sort()) {
        if (!isValidPackShard(shard)) {
          throw FormatException('Invalid shard name: $shard');
        }
        final envelope = PackEnvelope(
          pack: spec.id,
          shard: shard,
          formatVersion: spec.formatVersion,
          buildRevision: spec.buildRevision,
          region: region,
          versionControl: version.versionControl,
          sourceVersions: sourceVersionControls,
          data: spec.encode(shards[shard]),
        );
        encoded[shard] = utf8.encode(jsonEncode(envelope.toJson()));
      }
      if (encoded.isEmpty) {
        // Nothing to publish is a result, not a failure: the manifest lists
        // only packs with a file.
        return PackBuildReport(
          region: region,
          packId: spec.id,
          outcome: PackBuildOutcome.generated,
          message: 'no data',
        );
      }

      final files = <String, PublishedFile>{};
      for (final MapEntry(key: shard, value: bytes) in encoded.entries) {
        final path = PublishedData.packPath(region, spec.id, shard);
        await _writeFile(path, bytes);
        files[shard] = PublishedFile(
          path: path,
          sha256: crypto.sha256.convert(bytes).toString(),
          bytes: bytes.length,
        );
      }
      return PackBuildReport(
        region: region,
        packId: spec.id,
        outcome: PackBuildOutcome.generated,
        entry: PublishedPack(
          formatVersion: spec.formatVersion,
          buildRevision: spec.buildRevision,
          versionControl: version.versionControl,
          sourceVersions: sourceVersionControls,
          files: files,
        ),
      );
    } catch (error) {
      // A Pages deploy replaces the whole site: keep the last good copy
      // rather than dropping the pack.
      return keepPrevious(PackBuildOutcome.keptPrevious, '$error');
    }
  }

  /// Why a pack of [region] cannot be built from the [files] of a checkout
  /// (`level files`), which must be [there] and at the [version] of the
  /// region's tables; null when it can.
  static String? _lacking(
    String files,
    RegionCode region,
    DataVersion version, {
    required bool there,
    required String? versionControl,
  }) {
    if (!there) {
      return 'no $files for ${region.value}';
    }
    return versionControl == null || versionControl == version.versionControl
        ? null
        : 'the $files of ${region.value} are $versionControl, '
            'its tables ${version.versionControl}';
  }

  /// [previous] when a build of [spec] for [region] may publish it again
  /// (as it is, or in place of a build that failed), else null: it must be
  /// in the format the app of this build reads, and at the paths this
  /// builder writes (a manifest is input; it must not name a file outside
  /// the pack's own).
  static PublishedPack? keepable(
    RegionCode region,
    PackSpec<Object?> spec,
    PublishedPack? previous,
  ) {
    return previous != null &&
            previous.formatVersion == spec.formatVersion &&
            _hasOwnPaths(region, spec, previous)
        ? previous
        : null;
  }

  /// Whether [previous] is what a build of [spec] for [region] from these
  /// upstream versions would write: the builder then copies it instead of
  /// reading a table, a level file or a script.
  static bool isCurrent(
    RegionCode region,
    PackSpec<Object?> spec,
    PublishedPack? previous, {
    required String versionControl,
    required Map<String, String> sourceVersions,
  }) {
    final kept = keepable(region, spec, previous);
    return kept != null &&
        kept.matchesBuild(
          formatVersion: spec.formatVersion,
          buildRevision: spec.buildRevision,
          versionControl: versionControl,
          sourceVersions: sourceVersions,
        );
  }

  static bool _hasOwnPaths(
    RegionCode region,
    PackSpec<Object?> spec,
    PublishedPack pack,
  ) {
    return pack.files.entries.every(
      (entry) =>
          entry.value.path ==
          PublishedData.packPath(region, spec.id, entry.key),
    );
  }

  /// Downloads the previous site's files of [pack], verifies them against
  /// its manifest entry and writes them to the same paths: all or nothing.
  Future<void> _copyPrevious(PublishedPack pack, Uri previousBaseUri) async {
    final downloaded = <String, Uint8List>{};
    for (final file in pack.files.values) {
      final bytes = await _httpClient.getBytes(
        PublishedData.fileUri(previousBaseUri, file.path),
      );
      if (bytes.length != file.bytes ||
          crypto.sha256.convert(bytes).toString() != file.sha256) {
        throw StateError('${file.path} does not match the previous manifest');
      }
      downloaded[file.path] = bytes;
    }
    for (final MapEntry(key: path, value: bytes) in downloaded.entries) {
      await _writeFile(path, bytes);
    }
  }

  Future<void> _writeFile(String relativePath, List<int> bytes) async {
    final file = File(p.joinAll([_outDir.path, ...relativePath.split('/')]));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }
}

/// The decoded upstream tables one region's packs read, each downloaded and
/// decoded at most once. Specs share the decoded maps and must not change
/// them.
class _Tables {
  _Tables(this._httpClient, this._region, this._bodies);

  final NexusHttpClient _httpClient;

  /// The region whose tables the caller may already have, in [_bodies].
  final RegionCode _region;
  final Map<String, String> _bodies;
  final _tables = <RegionCode, Map<String, Future<Map<String, Object?>>>>{};

  Future<Map<String, Object?>> table(RegionCode region, String file) {
    return (_tables[region] ??= {}).putIfAbsent(file, () async {
      final body = (region == _region ? _bodies[file] : null) ??
          await _httpClient.getText(region.descriptor.tableUri(file));
      final json = jsonDecode(body);
      if (json is! Map<String, Object?>) {
        throw FormatException(
          '$file of ${region.value} is not a JSON object',
        );
      }
      return json;
    });
  }
}

/// One log line for [report].
String describePackReport(PackBuildReport report) {
  final entry = report.entry;
  final published = entry == null
      ? ' not published'
      : ' ${entry.versionControl}, ${entry.files.length} file(s), '
          '${entry.files.values.fold(0, (sum, file) => sum + file.bytes)} '
          'bytes';
  final message = report.message;
  return '${report.region.value}/${report.packId}: '
      '${report.outcome.name},$published'
      '${message == null ? '' : ' (${_oneLine(message)})'}';
}

/// One GitHub workflow command per failed pack of [reports], which puts it
/// on the run's summary page.
///
/// A command ends with its line, and a failure's text is often several
/// lines with a piece of the upstream file in them (a `FormatException`
/// quotes what it could not parse). Printed as they are, the lines after the
/// first would be log lines of their own, read as commands when they start
/// with `::`. So the text is escaped the way GitHub documents for command
/// data.
List<String> packWarnings(Iterable<PackBuildReport> reports) => [
      for (final report in reports)
        if (report.outcome == PackBuildOutcome.failed)
          '::warning::${_commandData(
            'Pack ${report.packId} is not published for '
            '${report.region.value}: ${report.message ?? 'no reason given'}',
          )}',
    ];

String _commandData(String text) =>
    text.replaceAll('%', '%25').replaceAll('\r', '%0D').replaceAll('\n', '%0A');

/// [text] with every line break and the space around it as one space.
String _oneLine(String text) =>
    text.trim().replaceAll(RegExp(r'\s*[\r\n]\s*'), ' ');
