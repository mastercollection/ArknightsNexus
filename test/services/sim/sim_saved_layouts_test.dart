import 'dart:convert';

import 'package:arknight_nexus/services/sim/sim_saved_layouts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('survives its JSON, in order', () {
    const layouts = [
      SimSavedLayout(name: 'second', savedAt: 2, code: 's1.b'),
      SimSavedLayout(name: 'first', savedAt: 1, code: 's1.a'),
    ];
    final read = simLayoutsFromJson(
      jsonDecode(jsonEncode(simLayoutsToJson(layouts))) as Map<String, Object?>,
    );
    expect(
      [for (final layout in read) (layout.name, layout.savedAt, layout.code)],
      [('second', 2, 's1.b'), ('first', 1, 's1.a')],
    );
  });

  test('leaves out what is no layout and keeps what it cannot read', () {
    expect(simLayoutsFromJson(null), isEmpty);
    expect(simLayoutsFromJson({'layouts': 'x'}), isEmpty);
    final read = simLayoutsFromJson({
      'layouts': [
        7,
        {'name': '', 'code': 's1.a'},
        {'name': 'no code'},
        {'name': 'a', 'time': 'x', 'code': 's9.of-a-newer-version'},
        {'name': 'a', 'time': 1, 'code': 's1.same-name'},
      ],
    });
    expect(read.single.name, 'a');
    expect(read.single.savedAt, 0);
    expect(read.single.code, 's9.of-a-newer-version');
  });
}
