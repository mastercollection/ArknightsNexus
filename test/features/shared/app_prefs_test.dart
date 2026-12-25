import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The stored document behind a gate: reads wait while [gate] is set, and
/// the next write fails when [failNextWrite] is.
class _Repository implements UserDataRepository {
  final _inner = KeyValueUserDataRepository(MemoryKeyValueStore());

  Completer<void>? gate;
  bool failNextWrite = false;
  int reads = 0;

  @override
  Future<UserData> read() async {
    reads++;
    await gate?.future;
    return _inner.read();
  }

  @override
  Future<void> write(UserData data) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw const CacheFailure('disk full');
    }
    await _inner.write(data);
  }

  @override
  Future<void> backup() => _inner.backup();
}

ProviderContainer _container(_Repository repository) {
  final container = ProviderContainer(
    overrides: [userDataRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  return container;
}

const _regionServers = {
  RegionCode.kr: PenguinServer.kr,
  RegionCode.jp: PenguinServer.jp,
  RegionCode.en: PenguinServer.us,
  RegionCode.cn: PenguinServer.cn,
  RegionCode.tw: PenguinServer.cn,
};

void main() {
  test('defaultPenguinServer covers the five regions', () {
    expect(_regionServers.keys.toSet(), RegionCode.values.toSet());
    for (final entry in _regionServers.entries) {
      expect(defaultPenguinServer(entry.key), entry.value, reason: '$entry');
    }
  });

  test('before the preferences load, the defaults apply', () async {
    final repository = _Repository()..gate = Completer<void>();
    await repository.write(
      const UserData(
        prefs: UserPrefs(
          includeUnreleased: false,
          penguinServer: PenguinServer.us,
        ),
      ),
    );
    final container = _container(repository);
    container.read(regionProvider.notifier).state = RegionCode.jp;

    expect(container.read(userPrefsProvider).isLoading, isTrue);
    expect(container.read(includeUnreleasedProvider), isTrue);
    expect(container.read(penguinServerProvider), PenguinServer.jp);

    repository.gate!.complete();
    await container.read(userPrefsProvider.future);

    expect(container.read(includeUnreleasedProvider), isFalse);
    expect(container.read(penguinServerProvider), PenguinServer.us);
  });

  test('without stored preferences the defaults stay after loading', () async {
    final container = _container(_Repository());

    expect(await container.read(userPrefsProvider.future), const UserPrefs());
    expect(container.read(includeUnreleasedProvider), isTrue);
    expect(container.read(penguinServerProvider), PenguinServer.kr);
  });

  test('the Penguin server follows the region until one is chosen', () async {
    final container = _container(_Repository());
    await container.read(userPrefsProvider.future);

    for (final entry in _regionServers.entries) {
      container.read(regionProvider.notifier).state = entry.key;
      expect(container.read(penguinServerProvider), entry.value);
    }

    final notifier = container.read(userPrefsProvider.notifier);
    await notifier.setPenguinServer(PenguinServer.us);
    for (final region in RegionCode.values) {
      container.read(regionProvider.notifier).state = region;
      expect(container.read(penguinServerProvider), PenguinServer.us);
    }

    await notifier.setPenguinServer(null);
    container.read(regionProvider.notifier).state = RegionCode.jp;
    expect(container.read(penguinServerProvider), PenguinServer.jp);
  });

  test('setters persist and update the state without a data revision',
      () async {
    final repository = _Repository();
    final container = _container(repository);
    final revisions = <int>[];
    container.listen(dataRevisionProvider, (_, next) => revisions.add(next));
    final notifier = container.read(userPrefsProvider.notifier);

    await notifier.setIncludeUnreleased(false);
    expect(
      container.read(userPrefsProvider).value,
      const UserPrefs(includeUnreleased: false),
    );
    expect(container.read(includeUnreleasedProvider), isFalse);

    await notifier.setPenguinServer(PenguinServer.cn);
    expect(container.read(penguinServerProvider), PenguinServer.cn);

    const expected = UserPrefs(
      includeUnreleased: false,
      penguinServer: PenguinServer.cn,
    );
    expect((await repository.read()).prefs, expected);
    expect(revisions, isEmpty);

    // A new session reads what was stored.
    final next = _container(repository);
    expect(await next.read(userPrefsProvider.future), expected);

    await notifier.setIncludeUnreleased(true);
    await notifier.setPenguinServer(null);
    expect((await repository.read()).prefs, const UserPrefs());
  });

  test('setters keep the rest of the user data', () async {
    final repository = _Repository();
    await repository.write(
      const UserData(
        favorites: ['char_002_amiya'],
        toolState: {
          'recruit': {'v': 1},
        },
      ),
    );
    final container = _container(repository);

    await container
        .read(userPrefsProvider.notifier)
        .setIncludeUnreleased(false);

    final stored = await repository.read();
    expect(stored.favorites, ['char_002_amiya']);
    expect(stored.toolState, {
      'recruit': {'v': 1},
    });
    expect(stored.prefs, const UserPrefs(includeUnreleased: false));
  });

  test('setters called back to back keep each other\'s change', () async {
    final repository = _Repository();
    final container = _container(repository);
    final notifier = container.read(userPrefsProvider.notifier);

    // Neither waits for the load or for the other.
    await Future.wait([
      notifier.setIncludeUnreleased(false),
      notifier.setPenguinServer(PenguinServer.jp),
    ]);

    const expected = UserPrefs(
      includeUnreleased: false,
      penguinServer: PenguinServer.jp,
    );
    expect(container.read(userPrefsProvider).value, expected);
    expect((await repository.read()).prefs, expected);

    // A later setter starts from the stored value again.
    await notifier.setPenguinServer(PenguinServer.kr);
    expect(
      (await repository.read()).prefs,
      expected.copyWith(penguinServer: PenguinServer.kr),
    );
  });

  test('a failed save leaves the state and reports the failure', () async {
    final repository = _Repository();
    final container = _container(repository);
    final notifier = container.read(userPrefsProvider.notifier);
    await notifier.setPenguinServer(PenguinServer.jp);

    repository.failNextWrite = true;
    await expectLater(
      notifier.setIncludeUnreleased(false),
      throwsA(isA<CacheFailure>()),
    );

    const kept = UserPrefs(penguinServer: PenguinServer.jp);
    expect(container.read(userPrefsProvider).value, kept);
    expect(container.read(includeUnreleasedProvider), isTrue);
    expect((await repository.read()).prefs, kept);

    // The refused change is not carried into the next save.
    await notifier.setPenguinServer(PenguinServer.us);
    expect(
      (await repository.read()).prefs,
      const UserPrefs(penguinServer: PenguinServer.us),
    );
  });

  test('reloads when dataRevisionProvider changes', () async {
    final repository = _Repository();
    final container = _container(repository);
    await container
        .read(userPrefsProvider.notifier)
        .setIncludeUnreleased(false);

    // What an import does: replace the stored data, then bump the revision.
    const imported = UserPrefs(penguinServer: PenguinServer.us);
    await container.read(userDataServiceProvider).writePrefs(imported);
    expect(
      container.read(userPrefsProvider).value,
      const UserPrefs(includeUnreleased: false),
    );

    repository.gate = Completer<void>();
    container.read(dataRevisionProvider.notifier).state++;

    // The previous values stay in place while the reload runs.
    expect(container.read(userPrefsProvider).isLoading, isTrue);
    expect(container.read(includeUnreleasedProvider), isFalse);
    expect(container.read(penguinServerProvider), PenguinServer.kr);

    repository.gate!.complete();
    expect(await container.read(userPrefsProvider.future), imported);
    expect(container.read(includeUnreleasedProvider), isTrue);
    expect(container.read(penguinServerProvider), PenguinServer.us);
  });

  test('a save started during a reload ends on the stored value', () async {
    final repository = _Repository();
    final container = _container(repository);
    final notifier = container.read(userPrefsProvider.notifier);
    await container.read(userPrefsProvider.future);

    repository.gate = Completer<void>();
    container.read(dataRevisionProvider.notifier).state++;
    final reload = container.read(userPrefsProvider.future);
    final save = notifier.setIncludeUnreleased(false);
    repository.gate!.complete();

    expect(await reload, const UserPrefs());
    await save;
    const expected = UserPrefs(includeUnreleased: false);
    expect(container.read(userPrefsProvider).value, expected);
    expect(container.read(userPrefsProvider).isLoading, isFalse);
    expect((await repository.read()).prefs, expected);
  });

  test('a reload started during a save ends on the stored value', () async {
    final repository = _Repository();
    final container = _container(repository);
    final notifier = container.read(userPrefsProvider.notifier);
    await container.read(userPrefsProvider.future);

    repository.gate = Completer<void>();
    final save = notifier.setIncludeUnreleased(false);
    // Let the save reach the repository before the reload queues behind it.
    await Future<void>.delayed(Duration.zero);
    expect(repository.reads, 2);
    container.read(dataRevisionProvider.notifier).state++;
    final reload = container.read(userPrefsProvider.future);
    repository.gate!.complete();
    await save;

    const expected = UserPrefs(includeUnreleased: false);
    expect(await reload, expected);
    expect(container.read(userPrefsProvider).value, expected);
    expect(container.read(userPrefsProvider).isLoading, isFalse);
    expect((await repository.read()).prefs, expected);
  });
}
