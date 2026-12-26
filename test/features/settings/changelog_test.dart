import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/settings/changelog.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';
import '../home/home_test_support.dart';
import 'settings_test_support.dart';

void main() {
  test('every entry of the real changelog is complete in five locales', () {
    final content = File(changelogAsset).readAsStringSync();
    final raw = jsonDecode(content) as List;
    final entries = parseChangelog(content);
    expect(entries, hasLength(raw.length));

    final version = RegExp(r'^\d+\.\d+\.\d+$');
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final locales = {for (final region in regionOptions) region.value};
    for (final (index, entry) in entries.indexed) {
      expect(entry.version, matches(version));
      expect(entry.date, matches(date), reason: entry.version);
      expect(entry.lines.keys.toSet(), locales, reason: entry.version);
      for (final lines in entry.lines.values) {
        expect(lines, isNotEmpty, reason: entry.version);
        expect(lines, hasLength(entry.lines['kr']!.length));
        expect(lines.every((line) => line.trim().isNotEmpty), isTrue);
      }
      if (index > 0) {
        expect(
          compareAppVersions(entries[index - 1].version, entry.version),
          greaterThan(0),
          reason: 'newest first, one entry per version',
        );
      }
    }
  });

  test('parses entries and leaves broken parts out', () {
    final entries = parseChangelog(
      jsonEncode([
        {
          'version': '0.2.0',
          'date': '2026-12-26',
          'entries': {
            'kr': ['가', 3, '나'],
            'en': ['a', 'b'],
            'jp': 'not a list',
          },
        },
        {'date': '2026-01-01'},
        'odd',
        {'version': '0.1.0'},
      ]),
    );
    expect(entries.map((entry) => entry.version), ['0.2.0', '0.1.0']);
    expect(entries.first.linesFor('kr'), ['가', '나']);
    expect(entries.first.linesFor('jp'), ['a', 'b']);
    expect(entries.last.linesFor('kr'), isEmpty);
    expect(parseChangelog('[]'), isEmpty);
    expect(() => parseChangelog('{}'), throwsFormatException);
  });

  test('orders versions by number', () {
    expect(compareAppVersions('0.10.0', '0.9.9'), greaterThan(0));
    expect(compareAppVersions('0.1.0', '0.1.0+7'), 0);
    expect(compareAppVersions('1', '1.0.0'), 0);
    expect(compareAppVersions('1.0.0', '1.0.1'), lessThan(0));
  });

  group('the one-time mark', () {
    late HomeMemoryUserDataRepository repository;

    setUp(() => repository = HomeMemoryUserDataRepository());

    ProviderContainer start(String? version) {
      final container = ProviderContainer(
        overrides: [
          appLoggerProvider.overrideWithValue(NoopAppLogger()),
          userDataServiceProvider.overrideWithValue(
            UserDataService(repository),
          ),
          ...newsOverrides(version: version),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Object? stored() => repository.data.toolState[changelogStateId];

    void storeSeen(String version) => repository.data = UserData(
          toolState: {
            changelogStateId: {'seen': version},
          },
        );

    test('a first start has seen its version', () async {
      final news = await start('0.2.0').read(whatsNewProvider.future);
      expect(news.hasNews, isFalse);
      expect(stored(), {'seen': '0.2.0'});
    });

    test('an update announces the entries in between until they are seen',
        () async {
      storeSeen('0.1.0');
      final container = start('0.3.0');
      final news = await container.read(whatsNewProvider.future);
      expect(news.version, '0.3.0');
      expect(news.unseen, {'0.3.0', '0.2.0'});
      expect(stored(), {'seen': '0.1.0'});

      await container.read(whatsNewProvider.notifier).markSeen();
      expect(container.read(whatsNewProvider).value!.hasNews, isFalse);
      expect(stored(), {'seen': '0.3.0'});
      expect(
        (await start('0.3.0').read(whatsNewProvider.future)).hasNews,
        isFalse,
      );
    });

    test('entries of a later version are no news yet', () async {
      storeSeen('0.1.0');
      final news = await start('0.2.0').read(whatsNewProvider.future);
      expect(news.unseen, {'0.2.0'});
    });

    test('an update without an entry, or an older app, announces nothing',
        () async {
      storeSeen('0.3.0');
      expect(
        (await start('0.3.1').read(whatsNewProvider.future)).hasNews,
        isFalse,
      );
      expect(
        (await start('0.2.0').read(whatsNewProvider.future)).hasNews,
        isFalse,
      );
      expect(stored(), {'seen': '0.3.0'});
    });

    test('an unknown version stores nothing', () async {
      final news = await start(null).read(whatsNewProvider.future);
      expect(news.hasNews, isFalse);
      expect(stored(), isNull);
    });
  });
}
