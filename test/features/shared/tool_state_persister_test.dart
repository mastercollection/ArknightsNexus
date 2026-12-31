import 'dart:async';

import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/tool_state_persister.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps the user file in memory and counts the writes, which wait for
/// [gate] when there is one.
class _Repository implements UserDataRepository {
  UserData data = const UserData();
  Completer<void>? gate;
  Object? failure;
  final written = <Object?>[];

  Object? get state => data.toolState['sim'];

  @override
  Future<void> backup() async {}

  @override
  Future<UserData> read() async => data;

  @override
  Future<void> write(UserData data) async {
    await gate?.future;
    if (failure case final failure?) {
      throw failure;
    }
    this.data = data;
    written.add(data.toolState['sim']);
  }
}

const _second = Duration(seconds: 1);

void main() {
  late _Repository repository;
  late UserDataService service;
  late Map<String, Object?> state;
  late List<Object> errors;
  late ToolStatePersister persister;

  setUp(() {
    repository = _Repository();
    service = UserDataService(repository);
    state = {'n': 0};
    errors = [];
    persister = ToolStatePersister(
      service: service,
      toolId: 'sim',
      snapshot: () => state,
      onReplaced: () {},
      onError: (error, _) => errors.add(error),
    );
  });

  void change(int n) {
    state = {'n': n};
    persister.notifyChanged();
  }

  // `testWidgets` for its clock; nothing is pumped into the tree.
  testWidgets('saves once, a moment after the last change', (tester) async {
    expect(await persister.load(), isNull);
    change(1);
    await tester.pump(const Duration(milliseconds: 500));
    change(2);
    await tester.pump(const Duration(milliseconds: 500));
    expect(repository.written, isEmpty);

    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.written, [
      {'n': 2},
    ]);
    await tester.pump(_second);
    expect(repository.written, hasLength(1));
  });

  testWidgets('does not save what is stored already', (tester) async {
    await service.writeToolState('sim', {'n': 4});
    repository.written.clear();
    final loaded = await persister.load();
    expect(loaded, {'n': 4});
    state = loaded!;

    persister.notifyChanged();
    await tester.pump(_second);
    expect(repository.written, isEmpty);

    // Changed and changed back within the delay.
    change(5);
    change(4);
    await tester.pump(_second);
    expect(repository.written, isEmpty);
  });

  testWidgets('a change during a save is saved after it', (tester) async {
    await persister.load();
    final gate = repository.gate = Completer<void>();
    change(1);
    await tester.pump(_second);
    change(2);
    await tester.pump(_second);
    change(3);
    await tester.pump(_second);
    expect(repository.written, isEmpty);

    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(repository.written, [
      {'n': 1},
      {'n': 3},
    ]);
  });

  testWidgets('a load drops a waiting save', (tester) async {
    await persister.load();
    change(1);
    // An import replaced the file; the page loads again before the delay is
    // over, and shows what it gets.
    repository.data = const UserData(
      toolState: {
        'sim': {'n': 9},
      },
    );
    state = (await persister.load())!;
    await tester.pump(_second);

    expect(state, {'n': 9});
    expect(repository.written, isEmpty);
    expect(repository.state, {'n': 9});
  });

  testWidgets('a load drops the change that waits for a save', (tester) async {
    await persister.load();
    final gate = repository.gate = Completer<void>();
    change(1);
    await tester.pump(_second);
    change(2);
    await tester.pump(_second);

    final loading = persister.load();
    gate.complete();
    // The save was queued before the load, which therefore reads it.
    state = (await loading)!;
    await tester.pump(_second);
    expect(state, {'n': 1});
    expect(repository.written, [
      {'n': 1},
    ]);

    // The loaded state counts as saved, a new one does not.
    persister.notifyChanged();
    await tester.pump(_second);
    expect(repository.written, hasLength(1));
    change(2);
    await tester.pump(_second);
    expect(repository.written.last, {'n': 2});
  });

  testWidgets('a change made while loading is saved when it stays',
      (tester) async {
    final loading = persister.load();
    change(3);
    // Nothing was stored, so the page keeps what the user did.
    expect(await loading, isNull);
    await tester.pump(_second);
    expect(repository.written, [
      {'n': 3},
    ]);

    final again = persister.load();
    change(4);
    // This time the page shows the loaded state.
    state = (await again)!;
    await tester.pump(_second);
    expect(repository.written, hasLength(1));
  });

  testWidgets('flush saves at once and waits', (tester) async {
    await persister.load();
    change(1);
    await persister.flush();
    expect(repository.written, [
      {'n': 1},
    ]);
    await tester.pump(_second);
    expect(repository.written, hasLength(1));

    final gate = repository.gate = Completer<void>();
    change(2);
    var done = false;
    unawaited(persister.flush().then((_) => done = true));
    await tester.pump();
    change(3);
    unawaited(persister.flush());
    await tester.pump();
    expect(done, isFalse);
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(done, isTrue);
    expect(repository.state, {'n': 3});
  });

  testWidgets('dispose saves a waiting change and nothing later',
      (tester) async {
    await persister.load();
    change(1);
    persister.dispose();
    await tester.pump();
    expect(repository.written, [
      {'n': 1},
    ]);

    change(2);
    persister.dispose();
    await tester.pump(_second);
    expect(repository.written, hasLength(1));
  });

  testWidgets('dispose without a change writes nothing', (tester) async {
    await persister.load();
    persister.dispose();
    await tester.pump(_second);
    expect(repository.written, isEmpty);
  });

  testWidgets('dispose during a save still saves the change after it',
      (tester) async {
    await persister.load();
    final gate = repository.gate = Completer<void>();
    change(1);
    await tester.pump(_second);
    change(2);
    persister.dispose();
    gate.complete();
    await tester.pump();
    await tester.pump();
    expect(repository.written, [
      {'n': 1},
      {'n': 2},
    ]);
  });

  testWidgets('dispose while the first load runs does not overwrite',
      (tester) async {
    await service.writeToolState('sim', {'n': 4});
    repository.written.clear();
    final loading = persister.load();
    change(1);
    persister.dispose();
    await loading;
    await tester.pump(_second);
    expect(repository.written, isEmpty);
    expect(repository.state, {'n': 4});
  });

  testWidgets('a failed save is reported and tried again with the next change',
      (tester) async {
    await persister.load();
    repository.failure = StateError('disk full');
    change(1);
    await tester.pump(_second);
    expect(errors, hasLength(1));

    repository.failure = null;
    persister.notifyChanged();
    await tester.pump(_second);
    expect(errors, hasLength(1));
    expect(repository.state, {'n': 1});
  });

  testWidgets('a state that JSON cannot hold is an error, not a crash',
      (tester) async {
    await persister.load();
    state = {'when': DateTime(2026)};
    persister.notifyChanged();
    await tester.pump(_second);
    expect(errors, hasLength(1));

    // Over the service's own limit.
    state = {'text': 'x' * UserDataService.maxToolStateBytes};
    persister.notifyChanged();
    await tester.pump(_second);
    expect(errors, hasLength(2));
    expect(repository.written, isEmpty);
  });
}
