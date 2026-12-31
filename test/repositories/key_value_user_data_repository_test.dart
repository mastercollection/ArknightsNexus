import 'dart:convert';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _dataKey = KeyValueUserDataRepository.dataKey;
const _backupKey = KeyValueUserDataRepository.backupKey;

void main() {
  group('KeyValueUserDataRepository', () {
    late MemoryKeyValueStore store;
    late KeyValueUserDataRepository repository;

    setUp(() {
      store = MemoryKeyValueStore();
      repository = KeyValueUserDataRepository(store);
    });

    test('returns the default data when nothing is stored', () async {
      final data = await repository.read();

      expect(data.schemaVersion, UserData.schemaVersionValue);
      expect(data.favorites, isEmpty);
      expect(data.operatorPlans, isEmpty);
      expect(data.itemCounts, isEmpty);
    });

    test('stores the same user_data.json document as the file repository',
        () async {
      await repository.write(
        const UserData(favorites: ['char_002_amiya'], itemCounts: {'30012': 5}),
      );

      final json = jsonDecode(store.values[_dataKey]!) as Map<String, Object?>;
      expect(json['schemaVersion'], UserData.schemaVersionValue);
      expect(json['favorites'], ['char_002_amiya']);
      expect(json['itemCounts'], {'30012': 5});

      final read = await repository.read();
      expect(read.favorites, ['char_002_amiya']);
      expect(read.itemCounts, {'30012': 5});
    });

    test('a stored document with tool state and preferences round-trips',
        () async {
      const data = UserData(
        favorites: ['char_002_amiya'],
        toolState: {
          'recruit': {
            'v': 1,
            'tags': [11, 14],
            'note': '고급 특별 채용',
          },
          'tool_from_a_later_build': {'v': 9},
        },
        prefs: UserPrefs(
          includeUnreleased: false,
          penguinServer: PenguinServer.jp,
        ),
      );
      await repository.write(data);

      final json = jsonDecode(store.values[_dataKey]!) as Map<String, Object?>;
      expect(json['schemaVersion'], 5);
      expect(json['toolState'], data.toolState);
      expect(json['prefs'], {
        'includeUnreleased': false,
        'penguinServer': 'JP',
      });

      final read = await repository.read();
      expect(read.favorites, ['char_002_amiya']);
      expect(read.toolState, data.toolState);
      expect(read.prefs, data.prefs);

      await repository.write(read);
      expect(jsonDecode(store.values[_dataKey]!), json);
    });

    test('a document with broken tool state or preferences still reads',
        () async {
      store.values[_dataKey] = jsonEncode({
        'schemaVersion': 5,
        'favorites': ['char_002_amiya'],
        'toolState': ['recruit'],
        'prefs': {'includeUnreleased': 'no', 'penguinServer': 7},
      });

      final data = await repository.read();

      expect(data.favorites, ['char_002_amiya']);
      expect(data.toolState, isEmpty);
      expect(data.prefs, const UserPrefs());
    });

    test('reads what another tab stored in the meantime', () async {
      await repository.read();
      store.values[_dataKey] = jsonEncode(
        const UserData(favorites: ['char_003_kalts']).toJson(),
      );

      expect((await repository.read()).favorites, ['char_003_kalts']);
    });

    test('backup keeps the previous document', () async {
      await repository.backup();
      expect(store.values.containsKey(_backupKey), isFalse);

      await repository.write(const UserData(favorites: ['a']));
      await repository.backup();
      await repository.write(const UserData(favorites: ['b']));

      final backup =
          jsonDecode(store.values[_backupKey]!) as Map<String, Object?>;
      expect(backup['favorites'], ['a']);
      expect((await repository.read()).favorites, ['b']);
    });

    test('unreadable stored data is a CacheFailure', () async {
      store.values[_dataKey] = '{not json';

      await expectLater(repository.read(), throwsA(isA<CacheFailure>()));
    });

    test('a refused write (full quota) is a CacheFailure', () async {
      final refusing = KeyValueUserDataRepository(_RefusingStore());

      await expectLater(
        refusing.write(const UserData(favorites: ['a'])),
        throwsA(isA<CacheFailure>()),
      );
    });

    test('works behind UserDataService, including import and export', () async {
      final service = UserDataService(repository);

      await Future.wait([
        service.toggleOperatorFavorite('char_002_amiya'),
        service.saveUserItemCount('30012', 7),
        service.saveUserPlanSelection(['char_002_amiya']),
        service.writeToolState('recruit', {'v': 1}),
        service.writePrefs(const UserPrefs(penguinServer: PenguinServer.us)),
      ]);

      final exported = await service.exportUserData();
      final fresh = UserDataService(
        KeyValueUserDataRepository(MemoryKeyValueStore()),
      );
      await fresh.importUserData(exported);

      expect(await fresh.getFavorites(), ['char_002_amiya']);
      expect(
        (await fresh.getUserPlan()).selectedOperatorIds,
        ['char_002_amiya'],
      );
      expect(await fresh.readToolState('recruit'), {'v': 1});
      expect(
        await fresh.readPrefs(),
        const UserPrefs(penguinServer: PenguinServer.us),
      );
      final stored = await repository.read();
      expect(stored.itemCounts, {'30012': 7});
    });
  });
}

class _RefusingStore implements KeyValueStore {
  @override
  String? read(String key) => null;

  @override
  void write(String key, String value) {
    throw StateError('QuotaExceededError');
  }

  @override
  Stream<void> writtenElsewhere(String key) => const Stream.empty();
}
