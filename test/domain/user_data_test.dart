import 'dart:convert';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// [data] as the repositories store and read it.
UserData _stored(UserData data) {
  return UserData.fromJson(
    jsonDecode(jsonEncode(data.toJson())) as Map<String, Object?>,
  );
}

UserData _parse(Map<String, Object?> json) {
  return UserData.fromJson(
    jsonDecode(jsonEncode(json)) as Map<String, Object?>,
  );
}

/// A tool document as JSON text: an object around lists, [depth] of them
/// nested in all.
String _nestedText(int depth) {
  return '{"a":${'[' * (depth - 1)}${']' * (depth - 1)}}';
}

void main() {
  group('UserData JSON', () {
    test('round trip with every field set', () {
      final data = UserData(
        favorites: const ['char_002_amiya'],
        selectedOperatorIds: const ['char_003_kalts'],
        operatorPlans: const [
          UserPlanOperator(
            operatorId: 'char_003_kalts',
            current: UserPlanOperatorState(
              elite: 1,
              level: 40,
              skillLevels: [7, 7, 7],
              modules: [
                UserPlanModule(
                  moduleId: 'uniequip_002_kalts',
                  currentStage: 0,
                  targetStage: 3,
                ),
              ],
            ),
            target: UserPlanOperatorState(elite: 2, level: 90),
          ),
        ],
        itemCounts: const {'30012': 4},
        account: AccountProfile(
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
        toolState: const {
          'recruit': {
            'v': 1,
            'tags': [11, 14],
            'nested': {
              'on': true,
              'ratio': 0.5,
              'label': '고급 특별 채용',
              'none': null,
            },
          },
          'farm': {'v': 1},
        },
        prefs: const UserPrefs(
          includeUnreleased: false,
          penguinServer: PenguinServer.jp,
        ),
      );

      final json = data.toJson();
      expect(json['schemaVersion'], 5);
      expect(json['prefs'], {
        'includeUnreleased': false,
        'penguinServer': 'JP',
      });

      final read = _stored(data);
      expect(read.schemaVersion, 5);
      expect(read.favorites, ['char_002_amiya']);
      expect(read.selectedOperatorIds, ['char_003_kalts']);
      expect(read.operatorPlans.single.current.modules.single.targetStage, 3);
      expect(read.itemCounts, {'30012': 4});
      expect(read.account!.operator('char_002_amiya')!.level, 80);
      expect(read.toolState, data.toolState);
      expect(read.prefs, data.prefs);
      expect(read.toJson(), json);
    });

    test('defaults write the preferences and no tool state', () {
      final json = const UserData().toJson();

      expect(json.containsKey('toolState'), isFalse);
      expect(json['prefs'], {'includeUnreleased': true});
    });

    test('schema-4 JSON reads with empty tool state and default preferences',
        () {
      final data = _parse({
        'schemaVersion': 4,
        'favorites': ['char_002_amiya'],
        'selectedOperatorIds': <String>[],
        'operatorPlans': <Object>[],
        'itemCounts': {'4001': 1200},
      });

      expect(data.schemaVersion, 4);
      expect(data.favorites, ['char_002_amiya']);
      expect(data.itemCounts, {'4001': 1200});
      expect(data.toolState, isEmpty);
      expect(data.prefs, const UserPrefs());
      expect(data.prefs.includeUnreleased, isTrue);
      expect(data.prefs.penguinServer, isNull);
    });

    test('the existing fields stay strict', () {
      expect(
        () => _parse({
          'favorites': [1],
        }),
        throwsA(isA<TypeError>()),
      );
    });

    test('tool state that is not an object reads as empty', () {
      for (final value in <Object?>[
        ['recruit'],
        'recruit',
        7,
        null,
      ]) {
        final data = _parse({'favorites': <String>[], 'toolState': value});
        expect(data.toolState, isEmpty, reason: '$value');
      }
    });

    test('drops entries that are not objects or have a bad id', () {
      final data = _parse({
        'toolState': {
          'recruit': {'v': 1},
          'farm': 'not an object',
          'events': [1, 2],
          'enemies': null,
          'Recruit': {'v': 1},
          '1st': {'v': 1},
          'my-tool': {'v': 1},
          '': {'v': 1},
          'tool_2': <String, Object?>{},
        },
      });

      expect(data.toolState, {
        'recruit': {'v': 1},
        'tool_2': <String, Object?>{},
      });
    });

    test('drops a document holding a number that cannot be written', () {
      // What a hand-edited file can hold: the text is valid JSON, and the
      // value it decodes to is one the encoder refuses.
      final data = UserData.fromJson(
        jsonDecode(
          '{"favorites":["char_002_amiya"],"toolState":{'
          '"recruit":{"v":1e999},'
          '"farm":{"v":1,"rows":[{"count":-1e999}]},'
          '"events":{"v":1,"ratio":1e308}}}',
        ) as Map<String, Object?>,
      );

      expect(data.favorites, ['char_002_amiya']);
      expect(data.toolState, {
        'events': {'v': 1, 'ratio': 1e308},
      });
      // The rest of the file can be saved again.
      expect(_stored(data).toolState, data.toolState);
    });

    test('toJson leaves out a document with a number JSON cannot hold', () {
      const data = UserData(
        toolState: {
          'recruit': {'v': double.nan},
          'farm': {'v': 1},
        },
      );

      expect(jsonDecode(jsonEncode(data.toJson()))['toolState'], {
        'farm': {'v': 1},
      });
    });

    test('drops a document nested deeper than the size limit has room for', () {
      UserData parse(int depth) {
        return UserData.fromJson(
          jsonDecode(
            '{"toolState":{"deep":${_nestedText(depth)},"farm":{"v":1}}}',
          ) as Map<String, Object?>,
        );
      }

      final kept = parse(128);
      expect(kept.toolState.keys, ['deep', 'farm']);
      expect(jsonEncode(kept.toolState['deep']), _nestedText(128));

      expect(parse(129).toolState.keys, ['farm']);
      // Far past where walking the document would overflow the stack.
      expect(parse(20000).toolState, {
        'farm': {'v': 1},
      });
    });

    test('ids no tool of this build has survive a round trip untouched', () {
      const document = {
        'v': 7,
        'rows': [
          {'id': 'a', 'count': 2},
        ],
      };
      final data = _parse({
        'toolState': {'tool_from_a_later_build': document},
      });

      expect(_stored(data).toolState, {'tool_from_a_later_build': document});
    });

    test('tool documents are copied in and out', () {
      final source = <String, Object?>{
        'toolState': <String, Object?>{
          'recruit': <String, Object?>{
            'tags': <Object?>[1],
          },
        },
      };
      final data = UserData.fromJson(source);
      ((source['toolState'] as Map)['recruit'] as Map)['tags'] = 'changed';
      expect(data.toolState['recruit'], {
        'tags': [1],
      });

      final written = data.toJson();
      (((written['toolState'] as Map)['recruit'] as Map)['tags'] as List)
          .add(2);
      expect(data.toolState['recruit'], {
        'tags': [1],
      });
    });

    test('preferences that are not an object read as the defaults', () {
      for (final value in <Object?>[
        'fast',
        [true],
        3,
        null,
      ]) {
        final data = _parse({'prefs': value});
        expect(data.prefs, const UserPrefs(), reason: '$value');
      }
    });

    test('wrong-typed and unknown preference values read as the default', () {
      expect(
        UserPrefs.fromJson({'includeUnreleased': 'no', 'penguinServer': 3}),
        const UserPrefs(),
      );
      expect(
        UserPrefs.fromJson({'includeUnreleased': 0, 'penguinServer': 'TW'}),
        const UserPrefs(),
      );
      // One bad member does not cost the other.
      expect(
        UserPrefs.fromJson({'includeUnreleased': false, 'penguinServer': []}),
        const UserPrefs(includeUnreleased: false),
      );
      expect(
        UserPrefs.fromJson({'includeUnreleased': null, 'penguinServer': 'KR'}),
        const UserPrefs(penguinServer: PenguinServer.kr),
      );
    });

    test('the Penguin server is matched whatever its case', () {
      for (final server in PenguinServer.values) {
        expect(
          UserPrefs.fromJson({'penguinServer': server.value}).penguinServer,
          server,
        );
        expect(
          UserPrefs.fromJson({'penguinServer': server.value.toLowerCase()})
              .penguinServer,
          server,
        );
      }
      expect(
        UserPrefs.fromJson({'penguinServer': 'Us'}).penguinServer,
        PenguinServer.us,
      );
    });

    test('copyWith keeps tool state and preferences', () {
      const data = UserData(
        favorites: ['char_002_amiya'],
        toolState: {
          'recruit': {'v': 1},
        },
        prefs: UserPrefs(includeUnreleased: false),
      );

      final next = data.copyWith(favorites: const [], clearAccount: true);
      expect(next.favorites, isEmpty);
      expect(next.toolState, same(data.toolState));
      expect(next.prefs, same(data.prefs));

      final replaced = data.copyWith(
        toolState: const {},
        prefs: const UserPrefs(penguinServer: PenguinServer.us),
      );
      expect(replaced.favorites, ['char_002_amiya']);
      expect(replaced.toolState, isEmpty);
      expect(replaced.prefs.includeUnreleased, isTrue);
      expect(replaced.prefs.penguinServer, PenguinServer.us);
    });
  });

  group('UserData.isToolId', () {
    test('accepts lower-case ids that start with a letter', () {
      for (final id in ['recruit', 'farm', 'tool_2', 'a', 'events_missions']) {
        expect(UserData.isToolId(id), isTrue, reason: id);
      }
      for (final id in ['', 'Recruit', '2tool', '_tool', 'my-tool', 'a b']) {
        expect(UserData.isToolId(id), isFalse, reason: id);
      }
      expect(UserData.isToolId('recruit\n'), isFalse);
    });
  });

  group('UserPrefs', () {
    test('copyWith replaces only the given fields', () {
      const prefs = UserPrefs(penguinServer: PenguinServer.kr);

      expect(
        prefs.copyWith(includeUnreleased: false),
        const UserPrefs(
          includeUnreleased: false,
          penguinServer: PenguinServer.kr,
        ),
      );
      expect(prefs.copyWith(), prefs);
      expect(
        prefs.copyWith(penguinServer: PenguinServer.cn).penguinServer,
        PenguinServer.cn,
      );
    });

    test('followRegion clears the chosen server', () {
      const prefs = UserPrefs(
        includeUnreleased: false,
        penguinServer: PenguinServer.kr,
      );

      expect(
        prefs.copyWith(followRegion: true),
        const UserPrefs(includeUnreleased: false),
      );
    });

    test('the region is stored by its code and an unknown one is dropped', () {
      const prefs = UserPrefs(region: RegionCode.tw);

      expect(prefs.toJson(), {'includeUnreleased': true, 'region': 'tw'});
      expect(UserPrefs.fromJson(prefs.toJson()), prefs);
      expect(prefs, isNot(const UserPrefs()));
      expect(
        prefs.copyWith(includeUnreleased: false),
        const UserPrefs(includeUnreleased: false, region: RegionCode.tw),
      );
      for (final value in ['xx', 3, null]) {
        expect(UserPrefs.fromJson({'region': value}), const UserPrefs());
      }
    });

    test('equality and hash follow the values', () {
      const a = UserPrefs(penguinServer: PenguinServer.jp);
      const b = UserPrefs(penguinServer: PenguinServer.jp);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(const UserPrefs()));
      expect(a, isNot(a.copyWith(includeUnreleased: false)));
    });

    test('toJson omits a server that follows the region', () {
      expect(const UserPrefs().toJson(), {'includeUnreleased': true});
      expect(
        UserPrefs.fromJson(
          const UserPrefs(penguinServer: PenguinServer.us).toJson(),
        ),
        const UserPrefs(penguinServer: PenguinServer.us),
      );
    });
  });
}
