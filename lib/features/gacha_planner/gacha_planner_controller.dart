import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../services/gacha_planner_service.dart';
import '../../services/user_data_service.dart';
import '../shared/tool_state_persister.dart';
import 'gacha_planner_tool.dart';

/// The plans of all regions: each has its own banners and account.
@immutable
class GachaPlannerState {
  const GachaPlannerState({
    this.loaded = false,
    this.plans = const {},
    this.full = false,
  });

  /// False until the stored plans have been read.
  final bool loaded;

  /// By `RegionCode.value`; a region without anything set is missing.
  final Map<String, GachaPlan> plans;

  /// Whether the last change was refused: the plans would not have fitted
  /// the document they are stored in.
  final bool full;

  GachaPlan of(RegionCode region) => plans[region.value] ?? const GachaPlan();
}

final gachaPlannerProvider =
    NotifierProvider<GachaPlannerController, GachaPlannerState>(
  GachaPlannerController.new,
);

class GachaPlannerController extends Notifier<GachaPlannerState> {
  late ToolStatePersister _persister;
  int _loadToken = 0;

  @override
  GachaPlannerState build() {
    final persister = _persister = ToolStatePersister(
      service: ref.read(userDataServiceProvider),
      toolId: gachaPlannerTool.id,
      snapshot: () => _document(state.plans),
      onReplaced: () => unawaited(_load()),
      onError: (error, stackTrace) => ref
          .read(appLoggerProvider)
          .warning('headhunting plan save failed', error, stackTrace),
    );
    ref.onDispose(persister.dispose);
    // An import of user data replaces what is stored.
    ref.listen(userDataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
    return const GachaPlannerState();
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    Map<String, Object?>? stored;
    try {
      stored = await _persister.load();
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('headhunting plan load failed', error, stackTrace);
    }
    if (token != _loadToken) {
      return;
    }
    final regions = stored?['regions'];
    state = GachaPlannerState(
      loaded: true,
      plans: {
        if (regions is Map)
          for (final region in RegionCode.values)
            if (regions[region.value] case final Object json)
              region.value: GachaPlan.fromJson(json),
      },
    );
  }

  static Map<String, Object?> _document(Map<String, GachaPlan> plans) => {
        'regions': {
          for (final MapEntry(key: region, value: plan) in plans.entries)
            region: plan.toJson(),
        },
      };

  /// As `UserDataService.writeToolState` measures them: indented.
  static int _bytes(Map<String, GachaPlan> plans) => utf8
      .encode(const JsonEncoder.withIndent('  ').convert(_document(plans)))
      .length;

  /// Saves a waiting change at once; called when the page closes.
  void flush() => unawaited(_persister.flush());

  /// A change that makes the document too large to be stored is refused.
  void change(RegionCode region, GachaPlan Function(GachaPlan plan) edit) {
    final plan = edit(state.of(region));
    final plans = {...state.plans}
      ..remove(region.value)
      ..addAll({if (plan.toJson().isNotEmpty) region.value: plan});
    final bytes = _bytes(plans);
    if (bytes > UserDataService.maxToolStateBytes &&
        bytes >= _bytes(state.plans)) {
      state = GachaPlannerState(
        loaded: state.loaded,
        plans: state.plans,
        full: true,
      );
      return;
    }
    state = GachaPlannerState(loaded: state.loaded, plans: plans);
    _persister.notifyChanged();
  }
}

/// What the plan starts from: the account's numbers when it is on [region]'s
/// server, else nothing, with what the user entered in their place.
///
/// The account has orundum and Originite Prime; permits are not in it. What
/// nobody entered counts as nothing since the first number was, or [today].
GachaHoldings gachaEffectiveHoldings(
  GachaPlan plan, {
  required RegionCode region,
  required AccountProfile? account,
  required int today,
}) =>
    (gachaAccountHoldings(account, region) ??
            GachaHoldings(
              day: [for (final entry in plan.entered.values) entry.day]
                  .fold(today, math.min),
            ))
        .withEntries(plan.entered);

/// Null without an account on [region]'s server.
GachaHoldings? gachaAccountHoldings(
  AccountProfile? account,
  RegionCode region,
) {
  if (account == null || account.region != region.value) {
    return null;
  }
  return GachaHoldings(
    day: gachaDayOf(account.syncedAt.toLocal()),
    orundum: account.orundum,
    prime: account.originium,
  );
}
