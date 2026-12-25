import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/operator_favorites.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The stored document behind a gate: reads wait while [gate] is set.
class _Repository implements UserDataRepository {
  final _inner = KeyValueUserDataRepository(MemoryKeyValueStore());

  Completer<void>? gate;

  @override
  Future<UserData> read() async {
    await gate?.future;
    return _inner.read();
  }

  @override
  Future<void> write(UserData data) => _inner.write(data);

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

void main() {
  test('has no value before the favourites load, then the stored ids',
      () async {
    final repository = _Repository()..gate = Completer<void>();
    await repository.write(
      const UserData(favorites: [' char_003_kalts ', 'char_002_amiya', '']),
    );
    final container = _container(repository);

    final loading = container.read(operatorFavoritesProvider);
    expect(loading.isLoading, isTrue);
    expect(loading.valueOrNull, isNull);

    repository.gate!.complete();
    expect(
      await container.read(operatorFavoritesProvider.future),
      {'char_002_amiya', 'char_003_kalts'},
    );
  });

  test('is empty when nothing is stored', () async {
    final container = _container(_Repository());

    expect(await container.read(operatorFavoritesProvider.future), isEmpty);
  });

  test('toggle persists, updates the state and says what it did', () async {
    final repository = _Repository();
    final container = _container(repository);
    final revisions = <int>[];
    container.listen(dataRevisionProvider, (_, next) => revisions.add(next));
    final states = <Set<String>>[];
    container.listen(
      operatorFavoritesProvider,
      (_, next) {
        if (next case AsyncData(:final value)) {
          states.add(value);
        }
      },
    );
    final notifier = container.read(operatorFavoritesProvider.notifier);

    expect(await notifier.toggle('char_002_amiya'), isTrue);
    expect(
      container.read(operatorFavoritesProvider).value,
      {'char_002_amiya'},
    );
    // The service's id rules apply: the stored id has no padding.
    expect(await notifier.toggle(' char_003_kalts '), isTrue);
    expect(
      container.read(operatorFavoritesProvider).value,
      {'char_002_amiya', 'char_003_kalts'},
    );
    expect(await notifier.toggle('char_002_amiya'), isFalse);
    expect(
      container.read(operatorFavoritesProvider).value,
      {'char_003_kalts'},
    );
    expect(await notifier.toggle('  '), isFalse);

    expect((await repository.read()).favorites, ['char_003_kalts']);
    expect(states.last, {'char_003_kalts'});
    expect(revisions, isEmpty);

    // A new session reads what was stored.
    final next = _container(repository);
    expect(
      await next.read(operatorFavoritesProvider.future),
      {'char_003_kalts'},
    );
  });

  test('toggle before the first load finishes is not lost', () async {
    final repository = _Repository()..gate = Completer<void>();
    await repository.write(const UserData(favorites: ['char_002_amiya']));
    final container = _container(repository);

    final toggled = container
        .read(operatorFavoritesProvider.notifier)
        .toggle('char_003_kalts');
    repository.gate!.complete();

    expect(await toggled, isTrue);
    expect(
      container.read(operatorFavoritesProvider).value,
      {'char_002_amiya', 'char_003_kalts'},
    );
  });

  test('toggle keeps the rest of the user data', () async {
    final repository = _Repository();
    await repository.write(
      const UserData(
        itemCounts: {'30012': 4},
        toolState: {
          'recruit': {'v': 1},
        },
        prefs: UserPrefs(includeUnreleased: false),
      ),
    );
    final container = _container(repository);

    await container
        .read(operatorFavoritesProvider.notifier)
        .toggle('char_002_amiya');

    final stored = await repository.read();
    expect(stored.favorites, ['char_002_amiya']);
    expect(stored.itemCounts, {'30012': 4});
    expect(stored.toolState, {
      'recruit': {'v': 1},
    });
    expect(stored.prefs, const UserPrefs(includeUnreleased: false));
  });

  test('the set cannot be changed from outside', () async {
    final container = _container(_Repository());
    await container
        .read(operatorFavoritesProvider.notifier)
        .toggle('char_002_amiya');

    final favorites = container.read(operatorFavoritesProvider).value!;
    expect(() => favorites.add('char_003_kalts'), throwsUnsupportedError);
    expect(
      await container.read(operatorFavoritesProvider.future),
      {'char_002_amiya'},
    );
  });

  test('reloads when dataRevisionProvider changes', () async {
    final repository = _Repository();
    final container = _container(repository);
    await container
        .read(operatorFavoritesProvider.notifier)
        .toggle('char_002_amiya');

    // What an import does: replace the stored data, then bump the revision.
    await container.read(userDataServiceProvider).importUserData(
          '{"schemaVersion": 5, "favorites": ["char_017_huang"]}',
        );
    expect(
      container.read(operatorFavoritesProvider).value,
      {'char_002_amiya'},
    );

    repository.gate = Completer<void>();
    container.read(dataRevisionProvider.notifier).state++;

    // The previous set stays in place while the reload runs.
    final reloading = container.read(operatorFavoritesProvider);
    expect(reloading.isLoading, isTrue);
    expect(reloading.value, {'char_002_amiya'});

    repository.gate!.complete();
    expect(
      await container.read(operatorFavoritesProvider.future),
      {'char_017_huang'},
    );
  });
}
