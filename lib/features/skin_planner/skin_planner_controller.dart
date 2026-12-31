import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/pack_spec.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/account/account_sync_parser.dart' show originiumItemId;
import '../../services/skin_planner_service.dart';
import '../account/account_providers.dart' show storedItemCountsProvider;
import '../shared/tool_state_persister.dart';
import '../skins/skins_providers.dart';
import 'skin_planner_tool.dart';

/// What the user set in the planner. No amount and no price has a value of
/// ours: a field nobody filled is null.
@immutable
class SkinPlannerState {
  const SkinPlannerState({
    this.owned,
    this.income = 0,
    this.price,
    this.reruns = true,
    this.wanted = const {},
    this.prices = const {},
  });

  /// The largest amount a field takes.
  static const maxAmount = 99999;

  /// Prime the user typed in; null goes by the depot.
  final int? owned;

  /// Prime a month.
  final int income;

  /// The price of every outfit without one of its own.
  final int? price;

  /// Whether the catalogue lists reruns.
  final bool reruns;

  /// The buy list, by outfit id.
  final Set<String> wanted;

  /// Prices of single outfits, on the buy list or not.
  final Map<String, int> prices;

  int? priceOf(String outfitId) => prices[outfitId] ?? price;

  SkinPlannerState copyWith({
    int? Function()? owned,
    int? income,
    int? Function()? price,
    bool? reruns,
    Set<String>? wanted,
    Map<String, int>? prices,
  }) =>
      SkinPlannerState(
        owned: owned == null ? this.owned : owned(),
        income: income ?? this.income,
        price: price == null ? this.price : price(),
        reruns: reruns ?? this.reruns,
        wanted: wanted ?? this.wanted,
        prices: prices ?? this.prices,
      );

  /// Each outfit is in one of the two maps only, which keeps the document
  /// under the size limit with every outfit chosen and priced.
  Map<String, Object?> toJson() => {
        'v': 1,
        if (owned != null) 'owned': owned,
        if (income != 0) 'income': income,
        if (price != null) 'price': price,
        if (!reruns) 'reruns': false,
        if (wanted.isNotEmpty)
          'wanted': {for (final id in wanted) id: prices[id]},
        if (prices.keys.any((id) => !wanted.contains(id)))
          'prices': {
            for (final MapEntry(key: id, value: price) in prices.entries)
              if (!wanted.contains(id)) id: price,
          },
      };

  /// Tolerant: an imported file may hold anything.
  factory SkinPlannerState.fromJson(Map<String, Object?>? json) {
    if (json == null) {
      return const SkinPlannerState();
    }
    Map<String, int?> entries(Object? map) => {
          if (map is Map)
            for (final MapEntry(:key, :value) in map.entries)
              if (key is String && key.isNotEmpty) key: _amount(value),
        };
    final wanted = entries(json['wanted']);
    return SkinPlannerState(
      owned: _amount(json['owned']),
      income: _amount(json['income']) ?? 0,
      price: _amount(json['price']),
      reruns: json['reruns'] != false,
      wanted: wanted.keys.toSet(),
      prices: {
        for (final MapEntry(key: id, value: price)
            in {...entries(json['prices']), ...wanted}.entries)
          if (price != null) id: price,
      },
    );
  }

  static int? _amount(Object? value) =>
      value is num && value.isFinite && value >= 0
          ? value.toInt().clamp(0, maxAmount)
          : null;
}

/// The planner's settings and buy list, saved in `toolState['skin_planner']`.
///
/// One list for all regions, like the operator plan: an outfit has the same
/// id everywhere.
class SkinPlannerController extends ChangeNotifier {
  SkinPlannerController(this._ref) {
    _persister = ToolStatePersister(
      service: _ref.read(userDataServiceProvider),
      toolId: skinPlannerTool.id,
      snapshot: () => _state.toJson(),
      onReplaced: () => unawaited(load()),
      onError: (error, stackTrace) => _ref
          .read(appLoggerProvider)
          .warning('skin planner: saving failed', error, stackTrace),
    );
    _ref.listen(userDataRevisionProvider, (_, __) => unawaited(load()));
    unawaited(load());
  }

  final Ref _ref;
  late final ToolStatePersister _persister;
  bool _disposed = false;

  SkinPlannerState _state = const SkinPlannerState();
  SkinPlannerState get state => _state;

  bool _loaded = false;

  /// False until the saved list was read; changes wait for it.
  bool get isLoaded => _loaded;

  /// Reads the saved state, at first and after a user data import.
  Future<void> load() async {
    var state = const SkinPlannerState();
    try {
      state = SkinPlannerState.fromJson(await _persister.load());
    } catch (error, stackTrace) {
      if (_disposed) {
        return;
      }
      _ref
          .read(appLoggerProvider)
          .warning('skin planner: reading failed', error, stackTrace);
    }
    if (_disposed) {
      return;
    }
    _state = state;
    _loaded = true;
    notifyListeners();
  }

  void setOwned(int? value) => _change(_state.copyWith(owned: () => value));

  void setIncome(int? value) => _change(_state.copyWith(income: value ?? 0));

  void setPrice(int? value) => _change(_state.copyWith(price: () => value));

  void setReruns(bool value) => _change(_state.copyWith(reruns: value));

  /// A null [price] goes back to the one for all.
  void setOutfitPrice(String outfitId, int? price) {
    final prices = {..._state.prices}..remove(outfitId);
    if (price != null) {
      prices[outfitId] = price;
    }
    _change(_state.copyWith(prices: prices));
  }

  /// Puts [outfitId] on the buy list or takes it off; its price stays.
  void toggle(String outfitId) {
    final wanted = {..._state.wanted};
    if (!wanted.remove(outfitId)) {
      wanted.add(outfitId);
    }
    _change(_state.copyWith(wanted: wanted));
  }

  void _change(SkinPlannerState next) {
    if (!_loaded) {
      return;
    }
    _state = next;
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

final skinPlannerControllerProvider =
    ChangeNotifierProvider.autoDispose<SkinPlannerController>(
  SkinPlannerController.new,
);

/// The outfits of the regions ahead of one, by region code, for the
/// estimates, and the regions whose outfits could not be loaded.
typedef SkinPlannerAhead = ({
  Map<String, SkinsData> data,
  List<RegionCode> failed,
});

final skinPlannerAheadOfProvider = FutureProvider.autoDispose
    .family<SkinPlannerAhead, RegionCode>((ref, region) async {
  final regions = aheadRegionsOf(region);
  final own = await ref.watch(skinsDataOfProvider(region).future);
  final sources = {
    // Its reruns come here too, whether or not it has other outfits.
    if (regions.isNotEmpty) RegionCode.cn,
    for (final region in regions)
      if (own.outfits.any((e) => e.unreleasedSource == region.value)) region,
  };
  final data = <String, SkinsData>{};
  final failed = <RegionCode>[];
  for (final source in sources) {
    try {
      data[source.value] = await ref.watch(skinsDataOfProvider(source).future);
    } catch (_) {
      // The page works without these estimates and says that they are missing.
      failed.add(source);
    }
  }
  return (data: data, failed: failed);
});

/// The selected region's outfits with their next sales. Waits for the
/// estimates, so that no outfit moves to another month after the page has
/// appeared.
final skinPlannerCalendarProvider =
    Provider.autoDispose<AsyncValue<SkinPlannerCalendar>>((ref) {
  final ahead =
      ref.watch(skinPlannerAheadOfProvider(ref.watch(regionProvider)));
  final clock = ref.watch(skinsClockProvider);
  final data = ref.watch(skinsDataProvider);
  if (data.hasValue && !ahead.hasValue && !ahead.hasError) {
    return const AsyncValue.loading();
  }
  return data.whenData(
    (data) => SkinPlannerCalendar(
      data: data,
      ahead: ahead.valueOrNull?.data ?? const {},
      now: clock(),
    ),
  );
});

/// Originite Prime in the depot, from the account or typed in on the item's
/// page; null when it has none. The planner reads it anew when it is back on
/// top ([storedItemCountsProvider] does not hear of an item page's change).
final skinPlannerDepotProvider = Provider.autoDispose<int?>((ref) {
  final counts = ref.watch(storedItemCountsProvider).valueOrNull;
  final count = counts?[originiumItemId] ?? 0;
  return count > 0 ? count : null;
});
