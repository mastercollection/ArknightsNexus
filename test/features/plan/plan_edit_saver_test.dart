import 'dart:async';

import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/plan/plan_edit_saver.dart';
import 'package:flutter_test/flutter_test.dart';

UserPlanOperator _plan(String id, int level) => UserPlanOperator(
      operatorId: id,
      current: const UserPlanOperatorState(elite: 0, level: 1),
      target: UserPlanOperatorState(elite: 0, level: level),
    );

void main() {
  late List<(String, int)> saved;
  late List<Object> errors;
  late int announced;
  Completer<void>? gate;
  var fail = false;

  PlanEditSaver create() => PlanEditSaver(
        delay: const Duration(milliseconds: 20),
        save: (plan) async {
          await gate?.future;
          if (fail) {
            throw StateError('disk full');
          }
          saved.add((plan.operatorId, plan.target.level));
        },
        onSaved: () => announced++,
        onError: (error, _) => errors.add(error),
      );

  setUp(() {
    saved = [];
    errors = [];
    announced = 0;
    gate = null;
    fail = false;
  });

  test('stores the last edit of each operator after the delay', () async {
    final saver = create()
      ..put(_plan('a', 2))
      ..put(_plan('b', 5))
      ..put(_plan('a', 3));
    expect(saved, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(saved, [('a', 3), ('b', 5)]);
    expect(announced, 1);
    expect(saver.hasPending, isFalse);
  });

  test('an edit during a save is stored after it', () async {
    gate = Completer<void>();
    final saver = create()..put(_plan('a', 2));
    final done = saver.flush();
    saver.put(_plan('a', 3));
    expect(
      saver
          .overlay(UserPlan(operators: [_plan('a', 1), _plan('b', 1)]))
          .operators
          .map((plan) => (plan.operatorId, plan.target.level)),
      [('b', 1), ('a', 3)],
    );
    gate!.complete();
    await done;
    expect(saved, [('a', 2), ('a', 3)]);
  });

  test('a failed save is reported and tried again', () async {
    fail = true;
    final saver = create()..put(_plan('a', 2));
    await saver.flush();
    expect(errors, hasLength(1));
    expect(announced, 0);
    expect(saver.hasPending, isTrue);

    fail = false;
    await saver.flush();
    expect(saved, [('a', 2)]);
  });

  test('a removed operator is not saved again', () async {
    final saver = create()
      ..put(_plan('a', 2))
      ..put(_plan('b', 2));
    await saver.discard(['a']);
    await saver.flush();
    expect(saved, [('b', 2)]);
    saver.put(_plan('b', 3));
    await saver.discard();
    await saver.flush();
    expect(saved, [('b', 2)]);
  });

  test('closing stores what waits', () async {
    create()
      ..put(_plan('a', 2))
      ..dispose();
    await Future<void>.delayed(Duration.zero);
    expect(saved, [('a', 2)]);
    expect(announced, 1);
  });
}
