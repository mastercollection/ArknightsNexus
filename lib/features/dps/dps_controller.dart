import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_curve.dart';
import '../../services/dps/dps_engine.dart';
import '../../services/dps/dps_loadout.dart';
import '../shared/region_async.dart';
import '../shared/tool_state_persister.dart';
import 'dps_tool.dart';

/// One operator of the region; null when the region does not have it.
/// Reloads with the region and the data revision.
final dpsOperatorOfProvider = FutureProvider.autoDispose
    .family<OperatorDetail?, (RegionCode, String)>((ref, key) {
  final (region, id) = key;
  ref.watch(dataRevisionProvider);
  return ref.watch(operatorServiceProvider).getOperatorDetail(region, id);
});

/// [dpsOperatorOfProvider] of the selected region.
final dpsOperatorProvider =
    ofSelectedRegionFamilyAutoDispose(dpsOperatorOfProvider);

/// The plan of each operator that has one.
final dpsPlansProvider =
    FutureProvider.autoDispose<Map<String, UserPlanOperator>>((ref) async {
  ref.watch(dataRevisionProvider);
  final plan = await ref.watch(userDataServiceProvider).getUserPlan();
  return {for (final entry in plan.operators) entry.operatorId: entry};
});

/// Where the numbers of a loadout come from.
enum DpsPreset { account, plan, full }

/// Why an operator was not added to the list.
enum DpsRefusal {
  /// The calculator has no numbers for it.
  noDamage,

  /// The region does not have it.
  missing,

  /// Its data could not be read.
  unread,

  /// The list has as many loadouts as it takes.
  noRoom,
}

/// An operator that was not added; the name is its id when nothing gave one.
typedef DpsRefused = ({String name, DpsRefusal reason});

/// The enemy and the loadouts of the page, saved in `toolState['dps']`, and
/// how the results are shown, which is not.
///
/// Lives as long as the page: leaving it saves what is not saved yet.
class DpsController extends ChangeNotifier {
  DpsController(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: dpsTool.id,
      snapshot: () => DpsPageState(enemy: _enemy, loadouts: _loadouts).toJson(),
      onReplaced: () => unawaited(load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('dps: saving the comparison failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(load()));
    unawaited(load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  bool _disposed = false;

  bool _loaded = false;
  DpsEnemy _enemy = const DpsEnemy();
  List<DpsLoadout> _loadouts = const [];
  int _nextId = 1;

  /// False until the saved comparison was read; changes wait for it.
  bool get isLoaded => _loaded;
  DpsEnemy get enemy => _enemy;
  List<DpsLoadout> get loadouts => _loadouts;
  int get freeSlots => DpsPageState.maxLoadouts - _loadouts.length;

  /// The loadout whose settings are open, by id.
  int? _open;
  int? get open => _open;

  DpsMetric _sort = DpsMetric.average;
  bool _reversed = false;
  DpsMetric get sort => _sort;

  /// Whether the weakest row is first.
  bool get reversed => _reversed;

  DpsMetric _chartMetric = DpsMetric.average;
  DpsAxis _axis = DpsAxis.defense;
  DpsMetric get chartMetric => _chartMetric;
  DpsAxis get axis => _axis;

  /// Reads the saved comparison, at first and after a user data import.
  Future<void> load() async {
    var state = const DpsPageState();
    try {
      state = DpsPageState.fromJson(await _persister.load());
    } catch (error, stackTrace) {
      if (_disposed) {
        return;
      }
      _ref
          .read(appLoggerProvider)
          .warning('dps: reading the comparison failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    _enemy = state.enemy;
    _loadouts = state.loadouts;
    _nextId = _loadouts.length + 1;
    _open = null;
    _loaded = true;
    notifyListeners();
  }

  void setEnemy(DpsEnemy enemy) {
    if (enemy != _enemy) {
      _enemy = enemy;
      _changed();
    }
  }

  /// Adds the operators, each as [presets] of it say, until the list is
  /// full. The first operator of an empty list gets a line for each skill,
  /// any other one for its last skill.
  ///
  /// Returns those that were not added, with the reason.
  Future<List<DpsRefused>> addOperators(
    List<String> operatorIds, {
    bool openLast = false,
  }) async {
    final region = _ref.read(regionProvider);
    final service = _ref.read(operatorServiceProvider);
    final (account, _) = await _read(_ref.read(accountProfileProvider.future));
    final (plans, _) = await _read(
      _ref.read(userDataServiceProvider).getUserPlan().then(
            (plan) => {
              for (final entry in plan.operators) entry.operatorId: entry,
            },
          ),
    );
    final refused = <DpsRefused>[];
    for (final operatorId in operatorIds) {
      final (detail, failed) = await _read(
        service.getOperatorDetail(region, operatorId),
      );
      if (_disposed) {
        return refused;
      }
      if (detail == null) {
        refused.add(
          (
            name: operatorId,
            reason: failed ? DpsRefusal.unread : DpsRefusal.missing,
          ),
        );
        continue;
      }
      if (!dpsSupports(detail)) {
        refused.add((name: detail.name, reason: DpsRefusal.noDamage));
        continue;
      }
      if (freeSlots <= 0) {
        refused.add((name: detail.name, reason: DpsRefusal.noRoom));
        continue;
      }
      final owned = dpsOwned(account, operatorId);
      final plan = plans?[operatorId];
      final loadout = dpsPresetLoadout(
        detail,
        owned != null
            ? DpsPreset.account
            : (plan != null ? DpsPreset.plan : DpsPreset.full),
        id: _nextId++,
        owned: owned,
        plan: plan,
      );
      final skills = dpsLineSkills(detail, loadout);
      final first = _loadouts.isEmpty && operatorIds.length == 1;
      _loadouts = [
        ..._loadouts,
        loadout.copyWith(
          lines: _withLines(
            const {},
            first ? skills : [skills.last],
          ),
        ),
      ];
      if (openLast) {
        _open = loadout.id;
      }
    }
    _changed();
    return refused;
  }

  /// What [value] gives and whether reading it failed.
  Future<(T?, bool)> _read<T>(Future<T> value) async {
    try {
      return (await value, false);
    } catch (error, stackTrace) {
      if (!_disposed) {
        _ref
            .read(appLoggerProvider)
            .warning('dps: adding an operator failed', error, stackTrace);
      }
      return (null, true);
    }
  }

  /// Puts [loadout] in the place of the one with its id, within what
  /// [detail] allows. A skill that is no longer open gives its line back.
  void update(DpsLoadout loadout, OperatorDetail detail) {
    final fitted = loadout.fitted(detail);
    final skills = dpsLineSkills(detail, fitted);
    final next = fitted.copyWith(
      lines: {
        for (final MapEntry(:key, :value) in fitted.lines.entries)
          if (skills.contains(key)) key: value,
      },
    );
    _loadouts = [
      for (final entry in _loadouts) entry.id == next.id ? next : entry,
    ];
    _changed();
  }

  /// A copy right behind the loadout, opened to be changed.
  void duplicate(DpsLoadout loadout) {
    if (freeSlots <= 0) {
      return;
    }
    final copy = loadout.copyWith(id: _nextId++, lines: const {});
    final last = loadout.lines.keys.fold<int?>(
      null,
      (last, skill) => last == null || skill > last ? skill : last,
    );
    _loadouts = [
      for (final entry in _loadouts) ...[
        entry,
        if (entry.id == loadout.id)
          copy.copyWith(lines: _withLines(const {}, [if (last != null) last])),
      ],
    ];
    _open = copy.id;
    _changed();
  }

  void remove(int id) {
    _loadouts = [
      for (final entry in _loadouts)
        if (entry.id != id) entry,
    ];
    if (_open == id) {
      _open = null;
    }
    _changed();
  }

  void clear() {
    _loadouts = const [];
    _open = null;
    _changed();
  }

  /// Opens the settings of a loadout and closes the others'.
  void setOpen(int? id) {
    _open = id;
    notifyListeners();
  }

  /// Sorts by [metric], best first; the same one again turns the order.
  void sortBy(DpsMetric metric) {
    _reversed = metric == _sort && !_reversed;
    _sort = metric;
    notifyListeners();
  }

  void setChart({DpsMetric? metric, DpsAxis? axis}) {
    _chartMetric = metric ?? _chartMetric;
    _axis = axis ?? _axis;
    notifyListeners();
  }

  Set<int> get _colours =>
      {for (final entry in _loadouts) ...entry.lines.values};

  bool get canAddLine => _colours.length < dpsChartLines;

  /// Draws the skill's line in the chart or takes it out. False when the
  /// chart has as many lines as it can take.
  bool toggleLine(DpsLoadout loadout, int skill) {
    final lines = Map.of(loadout.lines);
    if (lines.remove(skill) == null) {
      if (!canAddLine) {
        return false;
      }
      lines.addAll(_withLines(const {}, [skill]));
    }
    final next = loadout.copyWith(lines: lines);
    _loadouts = [
      for (final entry in _loadouts) entry.id == next.id ? next : entry,
    ];
    _changed();
    return true;
  }

  /// [lines] and one for each of [skills], in the first free colours, as
  /// long as there are any.
  Map<int, int> _withLines(Map<int, int> lines, List<int> skills) {
    final result = Map.of(lines);
    final used = {..._colours, ...lines.values};
    for (final skill in skills) {
      for (var colour = 0; colour < dpsChartLines; colour++) {
        if (used.add(colour)) {
          result[skill] = colour;
          break;
        }
      }
    }
    return result;
  }

  void _changed() {
    _persister.notifyChanged();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _persister.dispose();
    super.dispose();
  }
}

final dpsControllerProvider = ChangeNotifierProvider.autoDispose<DpsController>(
  DpsController.new,
);

AccountOperator? dpsOwned(AccountProfile? account, String operatorId) =>
    account?.operators
        .where((entry) => entry.operatorId == operatorId)
        .firstOrNull;

/// The operator as [preset] has it; at its limits when the account or the
/// plan does not know it.
DpsLoadout dpsPresetLoadout(
  OperatorDetail detail,
  DpsPreset preset, {
  required int id,
  AccountOperator? owned,
  UserPlanOperator? plan,
}) =>
    switch (preset) {
      DpsPreset.account when owned != null =>
        DpsLoadout.fromAccount(detail, owned, id: id),
      DpsPreset.plan when plan != null =>
        DpsLoadout.fromPlan(detail, plan, id: id),
      _ => DpsLoadout.full(detail, id: id),
    };

/// The skills a loadout has rows for: the open ones, or 0 for the one row of
/// an operator without any.
List<int> dpsLineSkills(OperatorDetail detail, DpsLoadout loadout) {
  final open = dpsOpenSkills(detail, loadout);
  return open.isEmpty ? const [0] : open;
}

/// A loadout with its operator and results.
class DpsEntry {
  const DpsEntry({
    required this.loadout,
    required this.detail,
    required this.isLoading,
    required this.isUnread,
    required this.copy,
    required this.rows,
  });

  /// Within what the operator allows in this region.
  final DpsLoadout loadout;

  /// Null while it loads, when it could not be read and when the region does
  /// not have the operator.
  final OperatorDetail? detail;
  final bool isLoading;

  /// Whether reading the operator failed.
  final bool isUnread;

  /// 1, 2, ... when the operator is in the list several times, else 0.
  final int copy;

  /// One per open skill, or one for the attacks alone. Empty without
  /// numbers.
  final List<DpsRow> rows;
}

/// One line of the results.
class DpsRow {
  const DpsRow({
    required this.loadout,
    required this.detail,
    required this.copy,
    required this.skill,
    required this.profile,
    required this.numbers,
  });

  final DpsLoadout loadout;
  final OperatorDetail detail;
  final int copy;

  /// Null for an operator without an open skill.
  final int? skill;
  final DpsProfile profile;
  final DpsNumbers numbers;

  int get lineSkill => skill ?? 0;

  /// The number of its colour in the chart; null when it has no line.
  int? get colour => loadout.lines[lineSkill];
}

/// The loadouts with what each does to the enemy, in the list's order.
final dpsEntriesProvider = Provider.autoDispose<List<DpsEntry>>((ref) {
  final controller = ref.watch(dpsControllerProvider);
  final loadouts = controller.loadouts;
  final counts = <String, int>{};
  for (final loadout in loadouts) {
    counts.update(loadout.operatorId, (count) => count + 1, ifAbsent: () => 1);
  }
  final seen = <String, int>{};
  return [
    for (final loadout in loadouts)
      _entry(
        loadout,
        ref.watch(dpsOperatorProvider(loadout.operatorId)),
        controller.enemy,
        copy: counts[loadout.operatorId] == 1
            ? 0
            : seen.update(
                loadout.operatorId,
                (count) => count + 1,
                ifAbsent: () => 1,
              ),
      ),
  ];
});

DpsEntry _entry(
  DpsLoadout saved,
  AsyncValue<OperatorDetail?> value,
  DpsEnemy enemy, {
  required int copy,
}) {
  final detail = value.valueOrNull;
  if (detail == null) {
    return DpsEntry(
      loadout: saved,
      detail: null,
      isLoading: value.isLoading,
      isUnread: value.hasError && !value.isLoading,
      copy: copy,
      rows: const [],
    );
  }
  final loadout = saved.fitted(detail);
  final open = dpsOpenSkills(detail, loadout);
  return DpsEntry(
    loadout: loadout,
    detail: detail,
    isLoading: false,
    isUnread: false,
    copy: copy,
    rows: [
      for (final skill in open.isEmpty ? const [null] : open)
        if (dpsProfile(detail, loadout, skillIndex: skill) case final profile?)
          DpsRow(
            loadout: loadout,
            detail: detail,
            copy: copy,
            skill: skill,
            profile: profile,
            numbers: profile.against(enemy),
          ),
    ],
  );
}

/// [rows] by [metric], best first ([reversed]: worst first). A row without
/// the number is always at the end.
List<DpsRow> sortDpsRows(
  Iterable<DpsRow> rows,
  DpsMetric metric, {
  bool reversed = false,
}) {
  final ascending = metric.lowerIsBetter != reversed;
  final indexed = rows.indexed.toList();
  indexed.sort((a, b) {
    final left = a.$2.numbers.of(metric);
    final right = b.$2.numbers.of(metric);
    final order = switch ((left, right)) {
      (null, null) => 0,
      (null, _) => 1,
      (_, null) => -1,
      (final left?, final right?) =>
        ascending ? left.compareTo(right) : right.compareTo(left),
    };
    return order != 0 ? order : a.$1.compareTo(b.$1);
  });
  return [for (final (_, row) in indexed) row];
}
