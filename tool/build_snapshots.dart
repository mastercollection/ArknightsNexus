/// Builds the pre-normalized region snapshots published on GitHub Pages.
///
/// ```sh
/// dart run tool/build_snapshots.dart --out build/site/data \
///   [--regions kr,en] [--previous-manifest URL] [--fingerprint HASH] \
///   [--levels-dir DIR] [--scripts-dir DIR]
/// dart run tool/build_snapshots.dart --list-level-regions \
///   [--regions kr,en] [--previous-manifest URL]
/// dart run tool/build_snapshots.dart --list-script-regions \
///   [--regions kr,en] [--previous-manifest URL]
/// ```
///
/// Every snapshot also lists the operators its region has not released yet,
/// taken from EN, then CN (see `src/unreleased_operators.dart`), so EN and
/// CN are read even when `--regions` leaves them out.
///
/// `--previous-manifest` points at the currently published `manifest.json`.
/// A region whose upstream `VersionControl`, schema and unreleased operator
/// sources' `VersionControl`s are unchanged is then copied from the
/// published site (after checking its SHA-256) instead of being
/// regenerated, but only when `--fingerprint` equals the previous
/// manifest's fingerprint, i.e. the generator inputs did not change. When a
/// region fails to generate, its previous copy is kept; without one the tool
/// exits with code 1 so the workflow does not deploy a site missing it.
///
/// The enabled data packs (`lib/services/normalizers/packs/`) are built for
/// every region after its snapshot, into `packs/{region}/`. A pack is copied
/// from the published site while its own versions and its upstream versions
/// are unchanged, whatever the fingerprint is. A pack that fails keeps its
/// previous copy or is left out, with a warning: it never changes the exit
/// code.
///
/// A pack that reads level files (the level index) is built only for the
/// regions whose `gamedata/levels` folder is under `--levels-dir`, a
/// checkout of the upstream repository (`DIR/{region}/gamedata/levels`; a
/// `data_version.txt` checked out beside it, in `excel/`, must then name the
/// version the region's tables have). For the other regions, and without
/// the option, such a pack keeps its previous copy. `--list-level-regions`
/// builds nothing: it prints, on one line, the regions whose level files a
/// build with the same `--regions` and `--previous-manifest` would read,
/// which is what the workflow checks out before the real run.
///
/// The same holds for a pack that reads story scripts (who speaks in which
/// story): `--scripts-dir` is a checkout with `DIR/{region}/gamedata/story`,
/// which may be the one of the level files, and `--list-script-regions`
/// prints the regions whose scripts a build would read.
///
/// Pure Dart: it must not import Flutter (see `lib/services/region_source.dart`).
library;

import 'dart:io';

import 'package:arknight_nexus/core/http/package_http_client.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/services/normalizers/packs/pack_registry.dart';

import 'src/level_index_builder.dart';
import 'src/pack_builder.dart';
import 'src/retrying_http_client.dart';
import 'src/snapshot_builder.dart';
import 'src/story_scripts.dart';

Future<void> main(List<String> arguments) async {
  final Map<String, String> options;
  try {
    options = _parse(arguments);
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln(_usage);
    exitCode = 64;
    return;
  }

  final listRegions = _lists.keys.where(options.containsKey).toList();
  if (listRegions.length > 1) {
    stderr
      ..writeln('Give only one of ${_lists.keys.map((n) => '--$n').join(', ')}')
      ..writeln(_usage);
    exitCode = 64;
    return;
  }
  final out = options['out'];
  if (out == null && listRegions.isEmpty) {
    stderr.writeln(_usage);
    exitCode = 64;
    return;
  }
  final List<RegionCode> regions;
  try {
    regions = options['regions'] == null
        ? RegionCode.values
        : [
            for (final value in options['regions']!.split(','))
              if (value.trim().isNotEmpty) RegionCode.parse(value),
          ];
  } on FormatException catch (error) {
    stderr
      ..writeln(error.message)
      ..writeln(_usage);
    exitCode = 64;
    return;
  }
  final previous = options['previous-manifest'];
  final levelsDir = options['levels-dir'];
  final scriptsDir = options['scripts-dir'];

  final packageClient = PackageHttpClient();
  final httpClient = RetryingHttpClient(packageClient);
  final stopwatch = Stopwatch()..start();
  try {
    if (listRegions.isNotEmpty) {
      final needed = await _lists[listRegions.single]!(
        httpClient: httpClient,
        regions: regions,
        specs: nexusPackSpecs,
        previousManifestUri: previous == null ? null : Uri.parse(previous),
      );
      // The answer alone on stdout, for a script to read; the reasons went
      // to stderr.
      stdout.writeln(needed.map((region) => region.value).join(' '));
      return;
    }
    final result = await SnapshotBuilder(
      httpClient: httpClient,
      outDir: Directory(out!),
      fingerprint: options['fingerprint'],
      levels:
          levelsDir == null ? null : levelDirectoriesIn(Directory(levelsDir)),
      scripts: scriptsDir == null
          ? null
          : scriptDirectoriesIn(Directory(scriptsDir)),
    ).build(
      regions: regions,
      previousManifestUri: previous == null ? null : Uri.parse(previous),
    );
    stdout.writeln(
      'Wrote ${result.manifest.regions.length} region(s) to $out in '
      '${(stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1)}s',
    );
    // Workflow commands: GitHub shows them on the run's summary page.
    packWarnings(result.packs).forEach(stdout.writeln);
    if (result.hasFailures) {
      stderr.writeln('Some regions failed without a previous copy.');
      exitCode = 1;
    }
  } finally {
    packageClient.close();
  }
}

const _usage = 'Usage: dart run tool/build_snapshots.dart --out DIR '
    '[--regions kr,en,...] [--previous-manifest URL] [--fingerprint HASH] '
    '[--levels-dir DIR] [--scripts-dir DIR]\n'
    '       dart run tool/build_snapshots.dart '
    '--list-level-regions | --list-script-regions '
    '[--regions kr,en,...] [--previous-manifest URL]';

/// The switches that only print which regions a build needs files of. They
/// take no value.
const _lists = {
  'list-level-regions': levelRegionsToCheckOut,
  'list-script-regions': scriptRegionsToCheckOut,
};

const _known = {
  'out',
  'regions',
  'previous-manifest',
  'fingerprint',
  'levels-dir',
  'scripts-dir',
};

Map<String, String> _parse(List<String> arguments) {
  final options = <String, String>{};
  for (var i = 0; i < arguments.length; i++) {
    final argument = arguments[i];
    if (!argument.startsWith('--')) {
      throw FormatException('Unexpected argument: $argument');
    }
    final body = argument.substring(2);
    final equals = body.indexOf('=');
    final String name;
    final String value;
    if (equals >= 0) {
      name = body.substring(0, equals);
      value = body.substring(equals + 1);
    } else if (_lists.containsKey(body)) {
      name = body;
      value = '';
    } else {
      if (i + 1 >= arguments.length) {
        throw FormatException('Missing value for --$body');
      }
      name = body;
      value = arguments[++i];
    }
    if (!_known.contains(name) && !_lists.containsKey(name)) {
      throw FormatException('Unknown option: --$name');
    }
    options[name] = value;
  }
  return options;
}
