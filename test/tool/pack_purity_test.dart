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

/// A directive that brings another file in. `part of` is none: what follows
/// the keyword must be the URI.
final _directive = RegExp(
  r'''^\s*(?:import|export|part)\s*(['"][^;]+);''',
  multiLine: true,
);
final _quoted = RegExp('''['"]([^'"]+)['"]''');

/// Every URI an `import`, `export` or `part` of [source] names, conditional
/// ones (`if (dart.library.io) '...'`) included.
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

/// Follows the imports, exports and parts reachable from [entry] (a
/// repository path, read under [root]) and lists what the generator or the
/// workflow's fingerprint would not cover.
({Set<String> visited, List<String> problems}) _walk(
  String entry, {
  String root = '.',
}) {
  final problems = <String>[];
  final visited = <String>{};
  final pending = [entry];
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
    final file = File('$root/$path');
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
  return (visited: visited, problems: problems);
}

void main() {
  test('the normalizer of the snapshot stays inside the generator', () {
    final (:visited, :problems) = _walk('lib/services/region_source.dart');

    expect(problems, isEmpty, reason: problems.join('\n'));
    expect(visited, contains('lib/services/normalizers/game_text.dart'));
  });

  test('pack specs and their imports stay inside the generator', () {
    final (:visited, :problems) = _walk(_registry);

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

  group('the walk reports', () {
    late Directory tempRoot;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('pack-purity-test-');
    });

    tearDown(() => tempRoot.deleteSync(recursive: true));

    void write(String path, String source) {
      File('${tempRoot.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(source);
    }

    List<String> problemsOf(String registrySource) {
      write(_registry, registrySource);
      return _walk(_registry, root: tempRoot.path).problems..sort();
    }

    test('nothing for a spec that keeps to the rules', () {
      write('lib/services/normalizers/packs/good_pack.dart', '''
import 'dart:convert';

import 'package:collection/collection.dart';

import '../../../domain/packs/good.dart';
import '../../region_source.dart';
''');
      write('lib/domain/packs/good.dart', "part 'good.g.dart';\n");
      write('lib/domain/packs/good.g.dart', "part of 'good.dart';\n");
      write('lib/services/region_source.dart', '');

      expect(problemsOf("import 'good_pack.dart';\n"), isEmpty);
    });

    test('a library the generator or the web build cannot load', () {
      write('lib/services/normalizers/packs/bad_pack.dart', '''
import 'dart:io';
import "package:flutter/foundation.dart" show kIsWeb;
export 'dart:ui' show Color;
import'dart:html'as html;
''');

      expect(problemsOf("export 'bad_pack.dart';\n"), [
        'lib/services/normalizers/packs/bad_pack.dart imports dart:html',
        'lib/services/normalizers/packs/bad_pack.dart imports dart:io',
        'lib/services/normalizers/packs/bad_pack.dart imports dart:ui',
        'lib/services/normalizers/packs/bad_pack.dart imports '
            'package:flutter/foundation.dart',
      ]);
    });

    test('one behind a conditional import, however deep', () {
      write('lib/domain/packs/thing.dart', '''
import 'thing_web.dart'
    if (dart.library.io) 'thing_io.dart';
''');
      write('lib/domain/packs/thing_web.dart', '');
      write('lib/domain/packs/thing_io.dart', "import 'dart:io';\n");

      expect(
        problemsOf("import 'package:arknight_nexus/domain/packs/thing.dart';"),
        ['lib/domain/packs/thing_io.dart imports dart:io'],
      );
    });

    test('a file the workflow does not fingerprint', () {
      write('lib/features/events/event_names.dart', '');
      write('lib/services/event_service.dart', '');
      write('lib/services/normalizers/packs/far_pack.dart', '''
import '../../../features/events/event_names.dart';
import 'package:arknight_nexus/services/event_service.dart';
part '../../../features/events/far_pack_part.dart';
''');
      write('lib/features/events/far_pack_part.dart', '');

      expect(problemsOf("import 'far_pack.dart';\n"), [
        'lib/features/events/event_names.dart is outside the fingerprint paths',
        'lib/features/events/far_pack_part.dart is outside the fingerprint '
            'paths',
        'lib/services/event_service.dart is outside the fingerprint paths',
      ]);
    });

    test('an import that leads nowhere', () {
      expect(problemsOf("import 'gone_pack.dart';\n"), [
        'lib/services/normalizers/packs/gone_pack.dart does not exist',
      ]);
    });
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
import'unspaced.dart';
part 'part.dart';
part of 'owner.dart';
final important = 'no_directive.dart';
''';

    expect(_directiveUris(source), [
      'a.dart',
      'b.dart',
      'c.dart',
      'web.dart',
      'io.dart',
      'package:arknight_nexus/domain/item.dart',
      'unspaced.dart',
      'part.dart',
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
