import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/tool_state_persister.dart';
import 'package:arknight_nexus/features/sim/sim_controller.dart';
import 'package:arknight_nexus/features/sim/sim_layouts.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_controller.dart';
import 'package:arknight_nexus/features/stories/stories_controller.dart';
import 'package:arknight_nexus/features/stories/stories_state.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/services/sim/sim_saved_layouts.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/noop_app_logger.dart';

/// What the tabs of one browser share. A write is told to the other tabs, as
/// `localStorage` does, unless [tells] is off.
class _Browser {
  final values = <String, String>{};
  final tabs = <_Tab>[];
  bool tells = true;
  int writes = 0;
}

class _Tab implements KeyValueStore {
  _Tab(this._browser) {
    _browser.tabs.add(this);
  }

  final _Browser _browser;
  final _elsewhere = StreamController<String>.broadcast();

  @override
  String? read(String key) => _browser.values[key];

  @override
  void write(String key, String value) {
    _browser.values[key] = value;
    _browser.writes++;
    if (_browser.tells) {
      for (final tab in _browser.tabs) {
        if (tab != this) {
          tab._elsewhere.add(key);
        }
      }
    }
  }

  @override
  Stream<void> writtenElsewhere(String key) =>
      _elsewhere.stream.where((written) => written == key);
}

/// The app in a tab of its own.
ProviderContainer _open(_Browser browser) {
  final container = ProviderContainer(
    overrides: [
      appLoggerProvider.overrideWithValue(NoopAppLogger()),
      userDataRepositoryProvider
          .overrideWithValue(KeyValueUserDataRepository(_Tab(browser))),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

const _second = Duration(seconds: 1);

void main() {
  late _Browser browser;
  setUp(() => browser = _Browser());

  group('saved simulator layouts', () {
    List<String> names(ProviderContainer tab) => [
          for (final layout in tab.read(simLayoutsProvider).layouts)
            layout.name,
        ];
    Future<List<String>> stored() async => [
          for (final layout in simLayoutsFromJson(
            await UserDataService(KeyValueUserDataRepository(_Tab(browser)))
                .readToolState(simLayoutsToolId),
          ))
            layout.name,
        ];

    test('a change keeps what another tab saved, though it was not told',
        () async {
      browser.tells = false;
      final first = _open(browser);
      final second = _open(browser);
      for (final tab in [first, second]) {
        tab.read(simLayoutsProvider);
      }
      await pumpEventQueue();

      final saves = [
        await first.read(simLayoutsProvider.notifier).save('A', 'a'),
        await second.read(simLayoutsProvider.notifier).save('B', 'b'),
      ];
      expect(saves, everyElement(SimLayoutsResult.done));
      expect(await stored(), ['B', 'A']);
      expect(names(second), ['B', 'A']);

      // The first tab does not know of B yet.
      expect(
        await first.read(simLayoutsProvider.notifier).rename('A', 'B'),
        SimLayoutsResult.nameTaken,
      );
      expect(names(first), ['B', 'A']);
      await first.read(simLayoutsProvider.notifier).delete('A');
      expect(await stored(), ['B']);
    });

    test('the list follows the other tab', () async {
      final first = _open(browser);
      final second = _open(browser);
      first.read(simLayoutsProvider);
      await pumpEventQueue();
      await second.read(simLayoutsProvider.notifier).save('B', 'b');
      await pumpEventQueue();
      expect(names(first), ['B']);
    });
  });

  test('a preference keeps the others another tab changed', () async {
    // As between two sessions that do not hear of each other.
    browser.tells = false;
    final old = _open(browser);
    final other = _open(browser);
    for (final tab in [old, other]) {
      await tab.read(userPrefsProvider.future);
    }
    final prefs = other.read(userPrefsProvider.notifier);
    await prefs.setRegion(RegionCode.jp);
    await prefs.setPenguinServer(PenguinServer.us);
    expect(old.read(userPrefsProvider).requireValue, const UserPrefs());

    await old.read(userPrefsProvider.notifier).setIncludeUnreleased(false);

    const expected = UserPrefs(
      includeUnreleased: false,
      region: RegionCode.jp,
      penguinServer: PenguinServer.us,
    );
    expect(await _open(browser).read(userPrefsProvider.future), expected);
    expect(old.read(userPrefsProvider).requireValue, expected);

    // And the other way round.
    await prefs.setRegion(RegionCode.en);
    expect(
      await _open(browser).read(userPrefsProvider.future),
      expected.copyWith(region: RegionCode.en),
    );
  });

  testWidgets('the outfit planner keeps what both tabs put on the list',
      (tester) async {
    final first = _open(browser);
    final second = _open(browser);
    final tabs = [
      for (final tab in [first, second])
        tab.listen(skinPlannerControllerProvider, (_, __) {}),
    ];
    await tester.pump();

    tabs[0].read().toggle('o1');
    await tester.pump(_second);
    expect(tabs[1].read().state.wanted, {'o1'});
    tabs[1].read().toggle('o2');
    await tester.pump(_second);
    for (final tab in tabs) {
      expect(tab.read().state.wanted, {'o1', 'o2'});
    }
    // Taking over a state does not save it again.
    await tester.pump(_second);
    expect(browser.writes, 2);
  });

  testWidgets('the story pages keep the places of both tabs', (tester) async {
    final tabs = [
      for (final tab in [_open(browser), _open(browser)])
        tab.listen(storiesControllerProvider, (_, __) {}),
    ];
    await tester.pump();

    tabs[0].read().setPlace('main_1', const StoryPlace('a', block: 3));
    await tester.pump(_second);
    tabs[1].read().setPlace('main_2', const StoryPlace('b', block: 4));
    await tester.pump(_second);
    for (final tab in tabs) {
      expect(tab.read().state.places.keys, ['main_1', 'main_2']);
    }
    expect(browser.writes, 2);
  });

  testWidgets('two boards of the simulator do not save in turns',
      (tester) async {
    final tabs = [
      for (final tab in [_open(browser), _open(browser)])
        tab..listen(simControllerProvider, (_, __) {}),
    ];
    await tester.pump();
    tabs[0].read(simControllerProvider.notifier).openedStage('main_01-07');
    await tester.pump(_second);
    tabs[1].read(simControllerProvider.notifier).openedStage('main_01-08');
    await tester.pump(_second);
    tabs[0].read(simControllerProvider.notifier).setMembers(['char_1']);
    for (var i = 0; i < 5; i++) {
      await tester.pump(_second);
    }
    expect(browser.writes, 3);
    expect(
      tabs[1]
          .read(simControllerProvider)
          .squad
          .members
          .map((member) => member.operatorId),
      ['char_1'],
    );
  });

  group('a page', () {
    late UserDataService other;
    late Map<String, Object?> state;
    late int replaced;
    late ToolStatePersister persister;

    // In the test, whose clock then runs what the page listens to.
    void open() {
      final service = UserDataService(
        KeyValueUserDataRepository(_Tab(browser)),
      );
      other = UserDataService(KeyValueUserDataRepository(_Tab(browser)));
      state = {'n': 0};
      replaced = 0;
      persister = ToolStatePersister(
        service: service,
        toolId: 'sim',
        snapshot: () => state,
        onReplaced: () => replaced++,
      );
    }

    testWidgets('hears of its own object only', (tester) async {
      open();
      await persister.load();
      await other.writeToolState('dps', {'n': 1});
      await tester.pump(_second);
      expect(replaced, 0);
      await other.writeToolState('sim', {'n': 1});
      await tester.pump(_second);
      expect(replaced, 1);
      persister.dispose();
      await other.writeToolState('sim', {'n': 2});
      await tester.pump(_second);
      expect(replaced, 1);
    });

    testWidgets('does not lose a change that waits to be saved',
        (tester) async {
      open();
      await persister.load();
      state = {'n': 5};
      persister.notifyChanged();
      await other.writeToolState('sim', {'n': 1});
      await tester.pump(_second);
      expect(replaced, 0);
      expect(await other.readToolState('sim'), {'n': 5});
      persister.dispose();
    });
  });
}
