import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../services/gacha_planner_service.dart';
import '../shared/tool_state_persister.dart';
import 'gacha_planner_tool.dart';

/// The plans of all regions: each has its own banners and account.
@immutable
class GachaPlannerState {
  const GachaPlannerState({this.loaded = false, this.plans = const {}});

  /// False until the stored plans have been read.
  final bool loaded;

  /// By `RegionCode.value`; a region without anything set is missing.
  final Map<String, GachaPlan> plans;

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
      snapshot: () => {
        'regions': {
          for (final MapEntry(key: region, value: plan) in state.plans.entries)
            region: plan.toJson(),
        },
      },
      onError: (error, stackTrace) => ref
          .read(appLoggerProvider)
          .warning('headhunting plan save failed', error, stackTrace),
    );
    ref.onDispose(persister.dispose);
    // An import of user data replaces what is stored.
    ref.listen(dataRevisionProvider, (_, __) => unawaited(_load()));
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

  /// Saves a waiting change at once; called when the page closes.
  void flush() => unawaited(_persister.flush());

  void change(RegionCode region, GachaPlan Function(GachaPlan plan) edit) {
    final plan = edit(state.of(region));
    state = GachaPlannerState(
      loaded: state.loaded,
      plans: {...state.plans}
        ..remove(region.value)
        ..addAll({if (plan.toJson().isNotEmpty) region.value: plan}),
    );
    _persister.notifyChanged();
  }
}

/// What the plan starts from: the user's own numbers, else those of the
/// account when it is on [region]'s server, else nothing as of [today].
///
/// The account has orundum and Originite Prime; permits are not in it.
GachaHoldings gachaEffectiveHoldings(
  GachaPlan plan, {
  required RegionCode region,
  required AccountProfile? account,
  required int today,
}) =>
    plan.holdings ??
    gachaAccountHoldings(account, region) ??
    GachaHoldings(day: today);

/// Null without an account on [region]'s server.
GachaHoldings? gachaAccountHoldings(
  AccountProfile? account,
  RegionCode region, {
  GachaHoldings? permits,
}) {
  if (account == null || account.region != region.value) {
    return null;
  }
  return GachaHoldings(
    day: gachaDayOf(account.syncedAt.toLocal()),
    orundum: account.orundum,
    prime: account.originium,
    permits: permits?.permits ?? 0,
    kernelPermits: permits?.kernelPermits ?? 0,
  );
}
