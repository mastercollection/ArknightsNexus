import 'dart:async';

import '../../domain/user_data.dart';

/// Saves the edits of several operators' plans, a moment after the last one.
///
/// The plan page edits many operators at once, so unlike `PlanAutoPersist`
/// this keeps one waiting plan per operator. An edit waits until it is
/// stored: one whose save failed is tried again with the next edit or
/// [flush].
class PlanEditSaver {
  PlanEditSaver({
    required this.save,
    required this.onSaved,
    required this.onError,
    this.delay = const Duration(milliseconds: 400),
  });

  final Future<void> Function(UserPlanOperator plan) save;

  /// After a run that stored at least one plan; also after [dispose].
  final void Function() onSaved;

  /// Not called after [dispose].
  final void Function(Object error, StackTrace stackTrace) onError;
  final Duration delay;

  final _pending = <String, UserPlanOperator>{};
  Timer? _timer;
  Future<void>? _running;
  bool _disposed = false;

  bool get hasPending => _pending.isNotEmpty;

  void put(UserPlanOperator plan) {
    _pending[plan.operatorId] = plan;
    _timer?.cancel();
    _timer = Timer(delay, flush);
  }

  /// Drops the edits of [operatorIds] (all without it) and waits for a save
  /// that is running: an operator removed from the plan would come back with
  /// its save.
  Future<void> discard([Iterable<String>? operatorIds]) async {
    if (operatorIds == null) {
      _pending.clear();
    } else {
      operatorIds.forEach(_pending.remove);
    }
    await _running;
  }

  /// [stored] with the edits that are not in it yet.
  UserPlan overlay(UserPlan stored) {
    if (_pending.isEmpty) {
      return stored;
    }
    return UserPlan(
      selectedOperatorIds: stored.selectedOperatorIds,
      operators: [
        for (final plan in stored.operators)
          if (!_pending.containsKey(plan.operatorId)) plan,
        ..._pending.values,
      ],
    );
  }

  /// Stores what waits; completes when it is stored or has failed.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    return _running ??= _saveAll().whenComplete(() => _running = null);
  }

  Future<void> _saveAll() async {
    var saved = false;
    try {
      while (_pending.isNotEmpty) {
        final plan = _pending.values.first;
        await save(plan);
        saved = true;
        // An edit made during the save stays for the next round.
        if (identical(_pending[plan.operatorId], plan)) {
          _pending.remove(plan.operatorId);
        }
      }
    } catch (error, stackTrace) {
      if (!_disposed) {
        onError(error, stackTrace);
      }
    }
    if (saved) {
      onSaved();
    }
  }

  /// Stores what waits and stops reporting errors.
  void dispose() {
    _disposed = true;
    unawaited(flush());
  }
}
