import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/repositories/json_user_data_repository.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_directories.dart';

void main() {
  group('applyAccountOperator', () {
    UserPlanModule module(String id, int current, int target) => UserPlanModule(
          moduleId: id,
          currentStage: current,
          targetStage: target,
        );

    test('keeps a module only the target names', () {
      final applied = applyAccountOperator(
        UserPlanOperator(
          operatorId: 'char_2025_shu',
          current: UserPlanOperatorState(
            elite: 0,
            level: 1,
            modules: [module('uniequip_002_shu', 0, 0)],
          ),
          target: UserPlanOperatorState(
            elite: 2,
            level: 90,
            modules: [
              module('uniequip_002_shu', 0, 2),
              module('uniequip_003_shu', 0, 3),
            ],
          ),
        ),
        const AccountOperator(
          operatorId: 'char_2025_shu',
          elite: 2,
          level: 60,
          modules: {'uniequip_002_shu': 3},
        ),
      );
      expect(
        [
          for (final module in applied.target.modules)
            (module.moduleId, module.targetStage),
        ],
        [('uniequip_002_shu', 3), ('uniequip_003_shu', 3)],
      );
    });

    test('a form is matched by its own id', () {
      // An account lists every class of Amiya as an operator of its own.
      final profile = AccountProfile(
        region: 'kr',
        uid: '1',
        nickName: '',
        nickNumber: '',
        level: 1,
        syncedAt: DateTime.utc(2026),
        operators: const [
          AccountOperator(
            operatorId: 'char_002_amiya',
            elite: 2,
            level: 80,
            skillLevels: [7, 7, 10],
          ),
          AccountOperator(
            operatorId: 'char_1001_amiya2',
            elite: 2,
            level: 80,
            skillLevels: [8, 9],
            modules: {'uniequip_002_amiya2': 1},
          ),
        ],
      );
      final applied = applyAccountOperator(
        UserPlanOperator(
          operatorId: 'char_1001_amiya2',
          current: UserPlanOperatorState(
            elite: 0,
            level: 1,
            modules: [module('uniequip_002_amiya2', 0, 0)],
          ),
          target: const UserPlanOperatorState(elite: 0, level: 1),
        ),
        profile.operator('char_1001_amiya2')!,
      );
      expect(applied.current.skillLevels.take(2), [8, 9]);
      expect(applied.current.modules.single.currentStage, 1);
    });
  });

  group('UserDataService', () {
    late Directory tempRoot;
    late JsonUserDataRepository repository;
    late UserDataService service;

    setUp(() async {
      tempRoot =
          await Directory.systemTemp.createTemp('nexus-user-service-test-');
      repository = JsonUserDataRepository(FakeAppDirectories(tempRoot));
      service = UserDataService(repository);
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('toggles favorites with trim, sort, and dedup behavior', () async {
      await repository.write(
        const UserData(favorites: [' char_003_kalts ', '', 'char_002_amiya']),
      );

      expect(
        await service.getFavorites(),
        ['char_002_amiya', 'char_003_kalts'],
      );
      expect(await service.toggleOperatorFavorite(' char_001_doctor '), isTrue);
      expect(await service.getFavorites(), [
        'char_001_doctor',
        'char_002_amiya',
        'char_003_kalts',
      ]);
      expect(await service.toggleOperatorFavorite('char_002_amiya'), isFalse);
      expect(
        await service.getFavorites(),
        ['char_001_doctor', 'char_003_kalts'],
      );
    });

    test('saves plan selection and removes stale operator plans', () async {
      await service.saveUserPlanOperator(_plan('char_002_amiya'));
      await service.saveUserPlanOperator(_plan('char_003_kalts'));

      final selected =
          await service.saveUserPlanSelection([' char_003_kalts ', '']);
      final plan = await service.getUserPlan();

      expect(selected, ['char_003_kalts']);
      expect(plan.selectedOperatorIds, ['char_003_kalts']);
      expect(plan.operators.single.operatorId, 'char_003_kalts');
    });

    test('saves operator plan with default skill levels and selection append',
        () async {
      final saved = await service.saveUserPlanOperator(
        _plan(
          ' char_002_amiya ',
          current: const UserPlanOperatorState(elite: 0, level: 1),
          target: const UserPlanOperatorState(
            elite: 2,
            level: 90,
            skillLevels: [7, 10, 10],
            modules: [
              UserPlanModule(
                moduleId: 'uniequip_002_amiya',
                currentStage: 0,
                targetStage: 3,
              ),
            ],
          ),
        ),
      );

      final plan = await service.getUserPlan();

      expect(saved.operatorId, 'char_002_amiya');
      expect(saved.current.skillLevels, [1, 1, 1]);
      expect(saved.target.modules.single.targetStage, 3);
      expect(plan.selectedOperatorIds, ['char_002_amiya']);
      expect(plan.operators.single.target.skillLevels, [7, 10, 10]);
    });

    test('rejects invalid plan state values', () async {
      await expectLater(
        service.saveUserPlanOperator(
          _plan(
            'char_002_amiya',
            target: const UserPlanOperatorState(elite: 3, level: 90),
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
      await expectLater(
        service.saveUserPlanOperator(
          _plan(
            'char_002_amiya',
            target: const UserPlanOperatorState(elite: 2, level: 0),
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
      await expectLater(
        service.saveUserPlanOperator(
          _plan(
            'char_002_amiya',
            target: const UserPlanOperatorState(
              elite: 2,
              level: 90,
              skillLevels: [11],
            ),
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
      await expectLater(
        service.saveUserPlanOperator(
          _plan(
            'char_002_amiya',
            target: const UserPlanOperatorState(
              elite: 2,
              level: 90,
              modules: [
                UserPlanModule(
                  moduleId: 'uniequip_002_amiya',
                  currentStage: 0,
                  targetStage: 4,
                ),
              ],
            ),
          ),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
    });

    test('removes operator plan and selection together', () async {
      await service.saveUserPlanOperator(_plan('char_002_amiya'));

      expect(await service.removeUserPlanOperator('char_002_amiya'), isTrue);
      expect(await service.removeUserPlanOperator('char_002_amiya'), isFalse);
      expect((await service.getUserPlan()).operators, isEmpty);
    });

    test('saves item count and removes zero counts', () async {
      expect(await service.saveUserItemCount(' 30012 ', 4), 4);
      expect((await repository.read()).itemCounts, {'30012': 4});

      expect(await service.saveUserItemCount('30012', 0), 0);
      expect((await repository.read()).itemCounts, isEmpty);

      await expectLater(
        service.saveUserItemCount(' ', 1),
        throwsA(isA<InvalidInputFailure>()),
      );
    });

    test('imports item counts by merging non-zero sanitized entries', () async {
      await service.saveUserItemCount('30012', 1);

      final imported = await service.importUserItemCounts(
        jsonEncode({' 30012 ': 5, '4001': 0, '32001': 2}),
      );

      expect(imported, 2);
      expect((await repository.read()).itemCounts, {'30012': 5, '32001': 2});
      await expectLater(
        service.importUserItemCounts(jsonEncode({'30012': 0})),
        throwsA(isA<InvalidInputFailure>()),
      );
    });

    test('exports and imports normalized user data with backup', () async {
      await repository.write(
        const UserData(
          favorites: [' char_003_kalts ', 'char_002_amiya', 'char_002_amiya'],
          selectedOperatorIds: ['char_002_amiya'],
          operatorPlans: [_rawPlanWithMissingSkillLevels],
          itemCounts: {'': 1, '30012': 0, '32001': 8},
        ),
      );

      final exported = await service.exportUserData();
      final exportedJson = jsonDecode(exported) as Map<String, Object?>;

      expect(exportedJson['schemaVersion'], UserData.schemaVersionValue);
      expect(exportedJson['favorites'], ['char_002_amiya', 'char_003_kalts']);
      expect(exportedJson['itemCounts'], {'32001': 8});

      await service.importUserData(
        jsonEncode({
          'schemaVersion': 1,
          'favorites': [' char_001_doctor '],
          'selectedOperatorIds': ['char_001_doctor'],
          'operatorPlans': [_plan('char_001_doctor').toJson()],
          'itemCounts': {'30012': 6},
        }),
      );

      final imported = await repository.read();
      expect(imported.schemaVersion, UserData.schemaVersionValue);
      expect(imported.favorites, ['char_001_doctor']);
      expect(imported.itemCounts, {'30012': 6});

      final backup = File.fromUri(
        tempRoot.uri.resolve('user-data/user/user_data.json.bak'),
      );
      expect(await backup.exists(), isTrue);
    });

    test('rejects empty and oversized imports', () async {
      await expectLater(
        service.importUserData('   '),
        throwsA(isA<InvalidInputFailure>()),
      );
      await expectLater(
        service.importUserData(
          'x' * (UserDataService.maxUserDataImportBytes + 1),
        ),
        throwsA(isA<InvalidInputFailure>()),
      );
    });

    test('the import limit is 2 MiB', () async {
      expect(UserDataService.maxUserDataImportBytes, 2 * 1024 * 1024);

      // The app's own export on both sides of the limit, so only the size
      // decides.
      String content(int bytes) {
        String export(int idLength) => _storedText(
              UserData(favorites: ['a' * idLength]),
            );
        return export(bytes - utf8.encode(export(0)).length);
      }

      await service.importUserData(content(2 * 1024 * 1024));
      expect((await service.getFavorites()).single.length, greaterThan(2e6));
      await expectLater(
        service.importUserData(content(2 * 1024 * 1024 + 1)),
        throwsA(isA<InvalidInputFailure>()),
      );
    });

    test('the import limit also holds for the document as it is stored',
        () async {
      // A compact file is stored indented, which can nearly double it.
      String content(int storedBytes) {
        UserData data(int idLength) => UserData(
              favorites: [
                for (var i = 0; i < 100000; i++) 'char_$i',
                'b' * idLength,
              ],
            );
        final padding = storedBytes - utf8.encode(_storedText(data(0))).length;
        return jsonEncode(data(padding).toJson());
      }

      await service.importUserData(
        jsonEncode({
          'favorites': ['char_002_amiya'],
        }),
      );
      final backup = File.fromUri(
        tempRoot.uri.resolve('user-data/user/user_data.json.bak'),
      );
      expect(await backup.exists(), isFalse);

      final over = content(2 * 1024 * 1024 + 1);
      // The file itself is well within the limit.
      expect(utf8.encode(over).length, lessThan(1.7 * 1024 * 1024));
      await expectLater(
        service.importUserData(over),
        throwsA(isA<InvalidInputFailure>()),
      );
      // Refused before anything was touched.
      expect(await service.getFavorites(), ['char_002_amiya']);
      expect(await backup.exists(), isFalse);

      await service.importUserData(content(2 * 1024 * 1024));
      final file = File.fromUri(
        tempRoot.uri.resolve('user-data/user/user_data.json'),
      );
      expect(await file.length(), 2 * 1024 * 1024);
    });

    test('an import with a large account profile succeeds', () async {
      final profile = AccountProfile(
        region: 'kr',
        uid: '1234',
        nickName: 'Doctor',
        nickNumber: '0001',
        level: 120,
        syncedAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
        operators: [
          for (var i = 0; i < 4700; i++)
            AccountOperator(
              operatorId: 'char_${i}_operator',
              elite: 2,
              level: 90,
              potential: 5,
              skillLevels: const [10, 10, 10],
              modules: {
                'uniequip_002_operator_$i': 3,
                'uniequip_003_operator_$i': 3,
              },
            ),
        ],
      );
      // Indented, as the app exports it.
      final content = _storedText(const UserData().copyWith(account: profile));
      final megabytes = utf8.encode(content).length / (1024 * 1024);
      expect(megabytes, inInclusiveRange(1.4, 1.6));

      await service.importUserData(content);

      final account = await service.getAccount();
      expect(account!.operators, hasLength(4700));
      expect(account.operator('char_4699_operator')!.modules, {
        'uniequip_002_operator_4699': 3,
        'uniequip_003_operator_4699': 3,
      });
    });

    test('every other save keeps tool state and preferences', () async {
      const toolState = {
        'recruit': {
          'v': 1,
          'tags': [11, 14],
        },
        'tool_from_a_later_build': {'v': 9},
      };
      const prefs = UserPrefs(
        includeUnreleased: false,
        penguinServer: PenguinServer.jp,
      );
      await repository.write(
        const UserData(toolState: toolState, prefs: prefs),
      );

      Future<void> expectKept(String after) async {
        final stored = await repository.read();
        expect(stored.toolState, toolState, reason: after);
        expect(stored.prefs, prefs, reason: after);
        expect(stored.schemaVersion, 5, reason: after);
      }

      await service.toggleOperatorFavorite('char_002_amiya');
      await expectKept('toggleOperatorFavorite');
      await service.saveUserPlanOperator(_plan('char_002_amiya'));
      await expectKept('saveUserPlanOperator');
      await service.saveUserPlanOperator(_plan('char_003_kalts'));
      await service.saveUserPlanSelection(['char_002_amiya']);
      await expectKept('saveUserPlanSelection');
      await service.saveUserItemCount('30012', 4);
      await expectKept('saveUserItemCount');
      await service.importUserItemCounts(jsonEncode({'32001': 2}));
      await expectKept('importUserItemCounts');
      await service.saveAccount(
        AccountProfile(
          region: 'kr',
          uid: '1234',
          nickName: 'Doctor',
          nickNumber: '0001',
          level: 120,
          syncedAt: DateTime.fromMillisecondsSinceEpoch(1700000000000),
          operators: const [
            AccountOperator(operatorId: 'char_002_amiya', elite: 2, level: 80),
          ],
        ),
        {'30012': 9},
      );
      await expectKept('saveAccount');
      await service.clearAccount();
      await expectKept('clearAccount');
      await service.removeUserPlanOperator('char_002_amiya');
      await expectKept('removeUserPlanOperator');

      // The saves themselves happened.
      final stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.operatorPlans, isEmpty);
      expect(stored.itemCounts, {'30012': 9});
      expect(stored.account, isNull);
    });

    test('writes, reads and removes a tool document', () async {
      expect(await service.readToolState('recruit'), isNull);

      await service.writeToolState('recruit', {
        'v': 1,
        'tags': [11, 14],
        'note': '고급 특별 채용',
        'nested': {'on': true, 'ratio': 0.5, 'none': null},
      });
      await service.writeToolState('farm', {'v': 1});

      expect(await service.readToolState('recruit'), {
        'v': 1,
        'tags': [11, 14],
        'note': '고급 특별 채용',
        'nested': {'on': true, 'ratio': 0.5, 'none': null},
      });
      expect(await service.readToolState('farm'), {'v': 1});
      expect(await service.readToolState('events'), isNull);

      // A new document replaces the old one whole.
      await service.writeToolState('recruit', {'v': 2});
      expect(await service.readToolState('recruit'), {'v': 2});

      // An empty document is still a document.
      await service.writeToolState('farm', {});
      expect(await service.readToolState('farm'), <String, Object?>{});

      await service.writeToolState('recruit', null);
      await service.writeToolState('events', null);
      expect(await service.readToolState('recruit'), isNull);
      expect((await repository.read()).toolState.keys, ['farm']);

      // It is in the file, not only in the repository's memory.
      final reopened = UserDataService(
        JsonUserDataRepository(FakeAppDirectories(tempRoot)),
      );
      expect(await reopened.readToolState('farm'), <String, Object?>{});
      expect(await reopened.readToolState('recruit'), isNull);
    });

    test('a caller cannot change stored tool state', () async {
      final tags = [11, 14];
      final document = <String, Object?>{'v': 1, 'tags': tags};
      final write = service.writeToolState('recruit', document);
      // Changed while the save is still queued.
      tags.add(28);
      document['v'] = 2;
      await write;

      final read = await service.readToolState('recruit');
      expect(read, {
        'v': 1,
        'tags': [11, 14],
      });

      (read!['tags']! as List).add(99);
      read['v'] = 3;
      expect(await service.readToolState('recruit'), {
        'v': 1,
        'tags': [11, 14],
      });
    });

    test('rejects a bad tool id', () async {
      for (final id in ['', 'Recruit', '2tool', 'my-tool', ' recruit']) {
        await expectLater(
          service.writeToolState(id, {'v': 1}),
          throwsA(isA<InvalidInputFailure>()),
          reason: id,
        );
        await expectLater(
          service.writeToolState(id, null),
          throwsA(isA<InvalidInputFailure>()),
          reason: id,
        );
        expect(await service.readToolState(id), isNull, reason: id);
      }
      expect((await repository.read()).toolState, isEmpty);
    });

    test('rejects a document JSON cannot hold', () async {
      final cyclic = <String, Object?>{'v': 1};
      cyclic['self'] = cyclic;
      final documents = <String, Map<String, Object?>>{
        'a key that is not a string': {
          'byId': {1: 'one'},
        },
        'NaN': {'ratio': double.nan},
        'infinity': {'ratio': double.infinity},
        'an object': {'at': DateTime(2026)},
        'a set': {
          'tags': {1, 2},
        },
        'a cycle': cyclic,
      };
      await service.writeToolState('recruit', {'v': 1});

      for (final entry in documents.entries) {
        await expectLater(
          service.writeToolState('recruit', entry.value),
          throwsA(isA<InvalidInputFailure>()),
          reason: entry.key,
        );
      }
      expect(await service.readToolState('recruit'), {'v': 1});
    });

    test('a tool document may take 32 KiB and no more', () async {
      expect(UserDataService.maxToolStateBytes, 32 * 1024);

      await service.writeToolState('recruit', _documentOfBytes(32 * 1024));
      await expectLater(
        service.writeToolState('farm', _documentOfBytes(32 * 1024 + 1)),
        throwsA(isA<InvalidInputFailure>()),
      );
      // Bytes, not characters: 12,000 Hangul syllables are 36,000 bytes.
      await expectLater(
        service.writeToolState('farm', {'note': '가' * 12000}),
        throwsA(isA<InvalidInputFailure>()),
      );
      // The refused document did not replace the stored one either.
      await expectLater(
        service.writeToolState('recruit', _documentOfBytes(32 * 1024 + 1)),
        throwsA(isA<InvalidInputFailure>()),
      );

      final stored = (await repository.read()).toolState;
      expect(stored.keys, ['recruit']);
      expect(_bytes(stored['recruit']!), 32 * 1024);
    });

    test('all tool documents together may take 256 KiB and no more', () async {
      expect(UserDataService.maxAllToolStateBytes, 256 * 1024);

      for (var i = 0; i < 8; i++) {
        await service.writeToolState('tool_$i', _documentOfBytes(32 * 1024));
      }
      await expectLater(
        service.writeToolState('tool_8', <String, Object?>{}),
        throwsA(isA<InvalidInputFailure>()),
      );
      expect(await service.readToolState('tool_8'), isNull);

      // A tool's own previous document does not count against its new one.
      await service.writeToolState('tool_0', _documentOfBytes(32 * 1024));
      await service.writeToolState('tool_0', _documentOfBytes(1024));
      await service.writeToolState('tool_8', _documentOfBytes(31 * 1024));
      await expectLater(
        service.writeToolState('tool_9', <String, Object?>{}),
        throwsA(isA<InvalidInputFailure>()),
      );

      // Removing always works and makes room.
      await service.writeToolState('tool_1', null);
      await service.writeToolState('tool_9', {'v': 1});
      expect(await service.readToolState('tool_9'), {'v': 1});
    });

    test('reads and writes the preferences', () async {
      expect(await service.readPrefs(), const UserPrefs());

      const prefs = UserPrefs(
        includeUnreleased: false,
        penguinServer: PenguinServer.us,
      );
      await service.toggleOperatorFavorite('char_002_amiya');
      await service.writeToolState('recruit', {'v': 1});
      expect(await service.writePrefs(prefs), prefs);

      expect(await service.readPrefs(), prefs);
      final stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.toolState, {
        'recruit': {'v': 1},
      });

      final reopened = UserDataService(
        JsonUserDataRepository(FakeAppDirectories(tempRoot)),
      );
      expect(await reopened.readPrefs(), prefs);

      expect(await service.writePrefs(const UserPrefs()), const UserPrefs());
      expect(await service.readPrefs(), const UserPrefs());
    });

    test('an import from a newer schema is rejected and changes nothing',
        () async {
      await service.toggleOperatorFavorite('char_002_amiya');
      await service.writeToolState('recruit', {'v': 1});
      await service.writePrefs(const UserPrefs(includeUnreleased: false));

      for (final schemaVersion in [6, 99, 5.5]) {
        await expectLater(
          service.importUserData(
            jsonEncode({
              'schemaVersion': schemaVersion,
              'favorites': ['char_003_kalts'],
              'toolState': {
                'farm': {'v': 1},
              },
              'prefs': {'includeUnreleased': true},
            }),
          ),
          throwsA(isA<InvalidInputFailure>()),
          reason: '$schemaVersion',
        );
      }

      final stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.toolState, {
        'recruit': {'v': 1},
      });
      expect(stored.prefs, const UserPrefs(includeUnreleased: false));
      final backup = File.fromUri(
        tempRoot.uri.resolve('user-data/user/user_data.json.bak'),
      );
      expect(await backup.exists(), isFalse);
    });

    test('export then import keeps tool state and preferences', () async {
      const prefs = UserPrefs(
        includeUnreleased: false,
        penguinServer: PenguinServer.kr,
      );
      await service.writeToolState('recruit', {
        'v': 1,
        'tags': [11, 14],
      });
      await service.writeToolState('farm', {
        'v': 1,
        'pinned': {'30012': true},
      });
      await service.writePrefs(prefs);

      final exported = await service.exportUserData();
      final exportedJson = jsonDecode(exported) as Map<String, Object?>;
      expect(exportedJson['schemaVersion'], 5);
      expect((exportedJson['toolState']! as Map).keys, ['farm', 'recruit']);
      expect(exportedJson['prefs'], {
        'includeUnreleased': false,
        'penguinServer': 'KR',
      });

      final otherRoot =
          await Directory.systemTemp.createTemp('nexus-user-service-test-');
      addTearDown(() => otherRoot.delete(recursive: true));
      final other = UserDataService(
        JsonUserDataRepository(FakeAppDirectories(otherRoot)),
      );
      await other.writeToolState('events', {'v': 1});
      await other.importUserData(exported);

      expect(await other.readToolState('recruit'), {
        'v': 1,
        'tags': [11, 14],
      });
      expect(await other.readToolState('farm'), {
        'v': 1,
        'pinned': {'30012': true},
      });
      // Import replaces: what only the device had is gone.
      expect(await other.readToolState('events'), isNull);
      expect(await other.readPrefs(), prefs);
      expect(await other.exportUserData(), exported);
    });

    test(
        'an older file replaces tool state and preferences with the '
        'defaults', () async {
      await service.writeToolState('recruit', {'v': 1});
      await service.writePrefs(
        const UserPrefs(
          includeUnreleased: false,
          penguinServer: PenguinServer.jp,
        ),
      );

      // What the desktop app exported: schema 3, no account either.
      await service.importUserData(
        jsonEncode({
          'schemaVersion': 3,
          'favorites': ['char_002_amiya'],
          'selectedOperatorIds': <String>[],
          'operatorPlans': <Object>[],
          'itemCounts': {'4001': 1200},
        }),
      );

      final stored = await repository.read();
      expect(stored.schemaVersion, 5);
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.itemCounts, {'4001': 1200});
      expect(stored.toolState, isEmpty);
      expect(stored.prefs, const UserPrefs());
      expect(await service.readToolState('recruit'), isNull);

      // Schema 4 added the account and nothing of schema 5.
      await service.writePrefs(const UserPrefs(includeUnreleased: false));
      await service.importUserData(
        jsonEncode({
          'schemaVersion': 4,
          'favorites': <String>[],
          'account': {'region': 'kr', 'uid': '1234', 'level': 120},
        }),
      );
      expect((await service.getAccount())!.uid, '1234');
      expect(await service.readPrefs(), const UserPrefs());
    });

    test('an import tolerates malformed tool state and preferences', () async {
      await service.importUserData(
        jsonEncode({
          'schemaVersion': 5,
          'favorites': ['char_002_amiya'],
          'toolState': {
            'recruit': {'v': 1},
            'Bad Id': {'v': 1},
            'farm': 'not an object',
          },
          'prefs': {'includeUnreleased': 'no', 'penguinServer': 'jp'},
        }),
      );

      final stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.toolState, {
        'recruit': {'v': 1},
      });
      expect(stored.prefs, const UserPrefs(penguinServer: PenguinServer.jp));
    });

    test('a stored tool document that cannot be written does not block saves',
        () async {
      // Valid JSON text, but `1e999` reads as infinity, which the encoder
      // refuses: only a hand-edited file holds it.
      final file = File.fromUri(
        tempRoot.uri.resolve('user-data/user/user_data.json'),
      );
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '{"schemaVersion":5,"favorites":["char_002_amiya"],'
        '"toolState":{"recruit":{"v":1e999},"farm":{"v":1}}}',
      );

      expect(await service.getFavorites(), ['char_002_amiya']);
      expect(await service.readToolState('recruit'), isNull);
      expect(await service.readToolState('farm'), {'v': 1});

      expect(await service.toggleOperatorFavorite('char_003_kalts'), isTrue);
      await service.writeToolState('events', {'v': 1});
      await service.writePrefs(const UserPrefs(includeUnreleased: false));

      final reopened = UserDataService(
        JsonUserDataRepository(FakeAppDirectories(tempRoot)),
      );
      final exported =
          jsonDecode(await reopened.exportUserData()) as Map<String, Object?>;
      expect(exported['favorites'], ['char_002_amiya', 'char_003_kalts']);
      expect(exported['toolState'], {
        'events': {'v': 1},
        'farm': {'v': 1},
      });
    });

    test('an import drops only the tool documents that cannot be written',
        () async {
      await service.importUserData(
        '{"schemaVersion":5,"favorites":["char_002_amiya"],"toolState":{'
        '"recruit":{"v":1e999},'
        '"events":{"v":1,"rows":${'[' * 20000}${']' * 20000}},'
        '"farm":{"v":1}}}',
      );

      final stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.toolState, {
        'farm': {'v': 1},
      });
      await service.writeToolState('recruit', {'v': 1});
      expect(await service.readToolState('recruit'), {'v': 1});
    });

    test('the deepest document the size limit has room for is read back',
        () async {
      // An object around lists, [depth] of them nested in all: nothing
      // smaller nests as deep.
      Map<String, Object?> nested(int depth) {
        Object? value = <Object?>[];
        for (var level = 2; level < depth; level++) {
          value = [value];
        }
        return {'': value};
      }

      var depth = 2;
      while (_bytes(nested(depth + 1)) <= 32 * 1024) {
        depth++;
      }
      await service.writeToolState('deep', nested(depth));
      await expectLater(
        service.writeToolState('deep', nested(depth + 1)),
        throwsA(isA<InvalidInputFailure>()),
      );

      // Read from the file again: the parser's own depth bound must not be
      // tighter than what a save accepts.
      final reopened = UserDataService(
        JsonUserDataRepository(FakeAppDirectories(tempRoot)),
      );
      // As text: `equals` gives up at this depth.
      expect(
        jsonEncode(await reopened.readToolState('deep')),
        jsonEncode(nested(depth)),
      );
    });

    test('an import drops only the tool documents that break a limit',
        () async {
      await service.importUserData(
        jsonEncode({
          'schemaVersion': 5,
          'favorites': ['char_002_amiya'],
          'toolState': {
            'small': {'v': 1},
            'huge': _documentOfBytes(32 * 1024 + 1),
            'exact': _documentOfBytes(32 * 1024),
          },
        }),
      );

      var stored = await repository.read();
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.toolState.keys, ['exact', 'small']);

      // Nine full documents and a small one: the first eight by id fit, the
      // ninth does not, and the small one after it still does.
      await service.importUserData(
        jsonEncode({
          'schemaVersion': 5,
          'toolState': {
            'tool_z': {'v': 1},
            for (var i = 8; i >= 0; i--)
              'tool_$i': _documentOfBytes(32 * 1024 - 16),
          },
        }),
      );

      stored = await repository.read();
      expect(stored.toolState.keys, [
        for (var i = 0; i < 8; i++) 'tool_$i',
        'tool_z',
      ]);
      var total = 0;
      for (final document in stored.toolState.values) {
        total += _bytes(document);
      }
      expect(total, lessThanOrEqualTo(256 * 1024));
      // What was kept can be saved again.
      await service.writeToolState('tool_z', {'v': 2});
    });
  });

  group('saveUserPlanOperators', () {
    late _SlowMemoryRepository repository;
    late UserDataService service;

    setUp(() async {
      repository = _SlowMemoryRepository();
      service = UserDataService(repository);
      await service.saveUserPlanOperator(_plan('char_017_huang'));
      await service.saveUserPlanOperator(_plan('char_003_kalts'));
      repository.writes = 0;
    });

    test('stores the whole list with one write', () async {
      const target = UserPlanOperatorState(elite: 2, level: 60);
      final saved = await service.saveUserPlanOperators([
        _plan(' char_017_huang ', target: target),
        _plan('char_002_amiya', target: target),
      ]);

      expect(
        [for (final plan in saved) plan.operatorId],
        ['char_017_huang', 'char_002_amiya'],
      );
      expect(repository.writes, 1);
      expect(
        repository.data.selectedOperatorIds,
        ['char_002_amiya', 'char_003_kalts', 'char_017_huang'],
      );
      expect(
        {
          for (final plan in repository.data.operatorPlans)
            plan.operatorId: plan.target.level,
        },
        {'char_002_amiya': 60, 'char_003_kalts': 50, 'char_017_huang': 60},
      );
    });

    test('of two plans for one operator the last one counts', () async {
      await service.saveUserPlanOperators([
        _plan('char_002_amiya'),
        _plan(
          'char_002_amiya',
          target: const UserPlanOperatorState(elite: 2, level: 10),
        ),
      ]);
      final plan = (await service.getUserPlan())
          .operators
          .singleWhere((plan) => plan.operatorId == 'char_002_amiya');
      expect((plan.target.elite, plan.target.level), (2, 10));
    });

    test('one bad plan keeps all of them out', () async {
      await expectLater(
        service.saveUserPlanOperators([
          _plan('char_002_amiya'),
          _plan(
            'char_010_chen',
            target: const UserPlanOperatorState(elite: 3, level: 1),
          ),
        ]),
        throwsA(isA<InvalidInputFailure>()),
      );
      expect(repository.writes, 0);
    });

    test('an empty list writes nothing', () async {
      expect(await service.saveUserPlanOperators(const []), isEmpty);
      expect(repository.writes, 0);
    });
  });

  group('UserDataService concurrency', () {
    test('overlapping saves keep every update', () async {
      final repository = _SlowMemoryRepository();
      final service = UserDataService(repository);

      await Future.wait<Object?>([
        for (var i = 1; i <= 10; i++) service.saveUserItemCount('item_$i', i),
        service.toggleOperatorFavorite('char_002_amiya'),
        service.saveUserPlanOperator(_plan('char_003_kalts')),
        service.saveUserPlanSelection(['char_003_kalts', 'char_017_huang']),
        service.toggleOperatorFavorite('char_017_huang'),
      ]);

      final stored = repository.data;
      expect(stored.itemCounts, {for (var i = 1; i <= 10; i++) 'item_$i': i});
      expect(stored.favorites, ['char_002_amiya', 'char_017_huang']);
      expect(stored.selectedOperatorIds, ['char_003_kalts', 'char_017_huang']);
      expect(stored.operatorPlans.single.operatorId, 'char_003_kalts');
      expect(repository.maxConcurrentWrites, 1);
    });

    test('overlapping tool state saves for two tools keep both', () async {
      final repository = _SlowMemoryRepository();
      final service = UserDataService(repository);

      await Future.wait<Object?>([
        service.writeToolState('recruit', {'v': 1}),
        service.writeToolState('farm', {'v': 1}),
        service.toggleOperatorFavorite('char_002_amiya'),
        service.writePrefs(const UserPrefs(includeUnreleased: false)),
        service.writeToolState('recruit', {'v': 2}),
        service.saveUserItemCount('30012', 4),
        service.writeToolState('events', {'v': 1}),
        service.writeToolState('events', null),
      ]);

      final stored = repository.data;
      expect(stored.toolState, {
        'farm': {'v': 1},
        'recruit': {'v': 2},
      });
      expect(stored.prefs, const UserPrefs(includeUnreleased: false));
      expect(stored.favorites, ['char_002_amiya']);
      expect(stored.itemCounts, {'30012': 4});
      expect(repository.maxConcurrentWrites, 1);
    });

    test('a refused tool document does not block later saves', () async {
      final repository = _SlowMemoryRepository();
      final service = UserDataService(repository);

      final refused = service.writeToolState('Recruit', {'v': 1});
      final tooLarge = service.writeToolState(
        'recruit',
        _documentOfBytes(UserDataService.maxToolStateBytes + 1),
      );
      final next = service.writeToolState('farm', {'v': 1});

      await expectLater(refused, throwsA(isA<InvalidInputFailure>()));
      await expectLater(tooLarge, throwsA(isA<InvalidInputFailure>()));
      await next;
      expect(repository.data.toolState, {
        'farm': {'v': 1},
      });
    });

    test('a failed save does not block later ones', () async {
      final repository = _SlowMemoryRepository()..failNextWrite = true;
      final service = UserDataService(repository);

      final failing = service.saveUserItemCount('item_1', 1);
      final next = service.saveUserItemCount('item_2', 2);

      await expectLater(failing, throwsA(isA<CacheFailure>()));
      expect(await next, 2);
      expect(repository.data.itemCounts, {'item_2': 2});
    });
  });
}

/// In-memory repository whose reads and writes take a few event-loop turns,
/// so unserialized read-modify-write cycles would interleave.
class _SlowMemoryRepository implements UserDataRepository {
  UserData data = const UserData();
  bool failNextWrite = false;
  int _activeWrites = 0;
  int maxConcurrentWrites = 0;

  /// Writes that succeeded.
  int writes = 0;

  @override
  Future<UserData> read() async {
    await Future<void>.delayed(const Duration(milliseconds: 2));
    return data;
  }

  @override
  Future<void> write(UserData value) async {
    _activeWrites++;
    if (_activeWrites > maxConcurrentWrites) {
      maxConcurrentWrites = _activeWrites;
    }
    try {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      if (failNextWrite) {
        failNextWrite = false;
        throw const CacheFailure('disk full');
      }
      data = value;
      writes++;
    } finally {
      _activeWrites--;
    }
  }

  @override
  Future<void> backup() async {}
}

/// [data] as the repositories write it and the app exports it.
String _storedText(UserData data) {
  return const JsonEncoder.withIndent('  ').convert(data.toJson());
}

/// The size the tool state limits count for [document].
int _bytes(Map<String, Object?> document) {
  return utf8
      .encode(const JsonEncoder.withIndent('  ').convert(document))
      .length;
}

/// A tool document that counts exactly [bytes].
Map<String, Object?> _documentOfBytes(int bytes) {
  final empty = _bytes({'v': 1, 'pad': ''});
  final document = {'v': 1, 'pad': 'x' * (bytes - empty)};
  assert(_bytes(document) == bytes);
  return document;
}

const _rawPlanWithMissingSkillLevels = UserPlanOperator(
  operatorId: 'char_002_amiya',
  current: UserPlanOperatorState(elite: 0, level: 1),
  target: UserPlanOperatorState(elite: 2, level: 90),
);

UserPlanOperator _plan(
  String operatorId, {
  UserPlanOperatorState current =
      const UserPlanOperatorState(elite: 0, level: 1),
  UserPlanOperatorState target =
      const UserPlanOperatorState(elite: 1, level: 50),
}) {
  return UserPlanOperator(
    operatorId: operatorId,
    current: current,
    target: target,
  );
}
