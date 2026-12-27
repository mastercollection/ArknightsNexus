import 'dart:convert';

import 'package:arknight_nexus/domain/packs/story_cast.dart';
import 'package:flutter_test/flutter_test.dart';

const _data = StoryCastData(
  names: ['아미야', '켈시', '정체불명의 목소리', '샤이닝'],
  operators: {0: 'char_002_amiya', 1: 'char_003_kalts', 3: 'char_147_shining'},
  sets: {
    'main_0': {
      'level_main_00-01_beg': [0, 12, 2, 3],
      'level_main_00-01_end': [0, 5, 1, 9],
    },
    'act1': {
      'level_act1_01': [1, 4, 2, 30],
      'level_act1_02': [0, 40, 1, 4],
    },
    'empty': {},
    'act2': {
      'level_act2_01': [1, 9],
    },
  },
);

void main() {
  StoryCastData decoded(StoryCastData data) => StoryCastData.fromJson(
        jsonDecode(jsonEncode(data.toJson())) as Map<String, Object?>,
      );

  test('round-trips through JSON', () {
    final copy = decoded(_data);
    expect(copy.names, _data.names);
    expect(copy.operators, _data.operators);
    expect(copy.sets, _data.sets);
    expect(copy.toJson(), _data.toJson());
    expect(decoded(const StoryCastData()).sets, isEmpty);
    expect(StoryCastData.fromJson(const {}).names, isEmpty);
  });

  test('lists the sets of an operator, most lines first', () {
    List<(String, int, int)> of(String id) => [
          for (final set in _data.ofOperator(id))
            (set.setId, set.episodes, set.lines),
        ];

    expect(of('char_002_amiya'), [('act1', 1, 40), ('main_0', 2, 17)]);
    // The same number of lines: in the order of the sets.
    expect(
      of('char_003_kalts'),
      [('main_0', 1, 9), ('act2', 1, 9), ('act1', 2, 8)],
    );
    // One who never speaks, and an id the pack does not have.
    expect(of('char_147_shining'), isEmpty);
    expect(of('char_010_chen'), isEmpty);
  });

  test('lists the speakers of a set, most lines first', () {
    List<(String, String?, int)> of(String id) => [
          for (final speaker in _data.ofSet(id))
            (speaker.name, speaker.operatorId, speaker.lines),
        ];

    expect(of('act1'), [
      ('아미야', 'char_002_amiya', 40),
      ('정체불명의 목소리', null, 30),
      ('켈시', 'char_003_kalts', 8),
    ]);
    expect(of('empty'), isEmpty);
    expect(of('nowhere'), isEmpty);
  });
}
