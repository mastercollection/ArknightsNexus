import 'dart:io';

import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/normalizers/packs/pack_registry.dart';
import 'package:flutter_test/flutter_test.dart';

/// The registry of every pack spec: what the site generator imports.
const _registry = 'lib/services/normalizers/packs/pack_registry.dart';

/// The `lib` paths in `FINGERPRINT_PATHS` of `.github/workflows/pages.yml`.
/// The published site is rebuilt when a file under them changes, so a spec
/// that reads code from elsewhere would publish stale packs.
const _fingerprintPaths = [
  'lib/core/concurrency/',
  'lib/core/errors/',
  'lib/core/http/',
  'lib/data_sources/',
  'lib/domain/',
  'lib/raw_models/',
  'lib/services/normalizers/',
  'lib/services/region_source.dart',
];

/// Libraries the generator (plain Dart VM) or the web build cannot load.
const _forbidden = ['package:flutter', 'dart:io', 'dart:ui', 'dart:html'];

const _package = 'package:arknight_nexus/';

final _directive = RegExp(
  r'^\s*(?:import|export)\s+([^;]+);',
  multiLine: true,
);
final _quoted = RegExp('''['"]([^'"]+)['"]''');

/// Every URI an `import` or `export` of [source] names, conditional ones
/// (`if (dart.library.io) '...'`) included.
Iterable<String> _directiveUris(String source) sync* {
  for (final directive in _directive.allMatches(source)) {
    for (final uri in _quoted.allMatches(directive.group(1)!)) {
      yield uri.group(1)!;
    }
  }
}

/// The repository path of [uri] as imported by [from]; null for a library
/// outside this package.
String? _resolve(String from, String uri) {
  if (uri.startsWith(_package)) {
    return 'lib/${uri.substring(_package.length)}';
  }
  if (uri.contains(':')) {
    return null;
  }
  return Uri.parse(from).resolve(uri).path;
}

void main() {
  test('pack specs and their imports stay inside the generator', () {
    final problems = <String>[];
    final visited = <String>{};
    final pending = [_registry];
    while (pending.isNotEmpty) {
      final path = pending.removeLast();
      if (!visited.add(path)) {
        continue;
      }
      if (!_fingerprintPaths.any(
        (allowed) =>
            allowed.endsWith('/') ? path.startsWith(allowed) : path == allowed,
      )) {
        problems.add('$path is outside the fingerprint paths');
      }
      final file = File(path);
      if (!file.existsSync()) {
        problems.add('$path does not exist');
        continue;
      }
      for (final uri in _directiveUris(file.readAsStringSync())) {
        if (_forbidden.any(uri.startsWith)) {
          problems.add('$path imports $uri');
        }
        final target = _resolve(path, uri);
        if (target != null) {
          pending.add(target);
        }
      }
    }

    expect(problems, isEmpty, reason: problems.join('\n'));
    // The walk really followed the imports.
    expect(
      visited,
      containsAll([
        _registry,
        'lib/services/normalizers/packs/events_pack.dart',
        'lib/services/normalizers/packs/level_index_pack.dart',
        'lib/domain/packs/pack_spec.dart',
        'lib/data_sources/region_code.dart',
        'lib/core/errors/app_failure.dart',
      ]),
    );
  });

  test('the walk reads every form of import', () {
    const source = '''
// import 'commented.dart';
import 'a.dart';
import "b.dart" as b;
export 'c.dart' show C;
import 'web.dart'
    if (dart.library.io) 'io.dart' as impl;
import 'package:arknight_nexus/domain/item.dart';
part 'ignored.dart';
''';

    expect(_directiveUris(source), [
      'a.dart',
      'b.dart',
      'c.dart',
      'web.dart',
      'io.dart',
      'package:arknight_nexus/domain/item.dart',
    ]);
    expect(_resolve('lib/a/b.dart', '../c/d.dart'), 'lib/c/d.dart');
    expect(_resolve('lib/a/b.dart', 'e.dart'), 'lib/a/e.dart');
    expect(
      _resolve('lib/a/b.dart', 'package:arknight_nexus/domain/item.dart'),
      'lib/domain/item.dart',
    );
    expect(_resolve('lib/a/b.dart', 'package:crypto/crypto.dart'), isNull);
    expect(_resolve('lib/a/b.dart', 'dart:convert'), isNull);
  });

  test('the workflow fingerprints the paths this test allows', () {
    final workflow = File('.github/workflows/pages.yml').readAsStringSync();
    final start = workflow.indexOf('FINGERPRINT_PATHS: >-');
    expect(start, isNonNegative);
    final fingerprinted = workflow.substring(start).split(RegExp(r'\s+'));

    for (final path in _fingerprintPaths) {
      final entry =
          path.endsWith('/') ? path.substring(0, path.length - 1) : path;
      expect(fingerprinted, contains(entry));
    }
  });

  test('the registered packs have distinct, well-formed ids', () {
    final ids = [for (final spec in nexusPackSpecs) spec.id];

    expect(ids.toSet(), hasLength(ids.length), reason: '$ids');
    for (final id in ids) {
      expect(isValidPackId(id), isTrue, reason: id);
    }
  });
}
