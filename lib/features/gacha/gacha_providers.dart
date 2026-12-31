import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../services/operator_service.dart';
import '../shared/operator_obtain.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';

/// The numbers of pulls the page has a button for.
const gachaPullCounts = [1, 10, 100, 300];

/// The time the page compares banner dates with; a test pins it.
final gachaClockProvider = Provider<DateTime Function()>((ref) {
  return DateTime.now;
});

/// Where a session's random numbers come from; a test gives a seeded one.
final gachaRandomProvider = Provider<Random Function()>((ref) {
  return Random.new;
});

/// What the simulator reads: the region's banners and the operators by id.
class GachaView {
  const GachaView({required this.data, required this.operators});

  final GachaData data;

  /// Empty when the operator list could not be read: the pack names
  /// operators by id, and the simulator works with those.
  final Map<String, OperatorSummary> operators;

  String nameOf(String operatorId) => operators[operatorId]?.name ?? operatorId;

  /// Region code of an operator the region has not released.
  String? unreleasedSourceOf(String operatorId) =>
      operators[operatorId]?.unreleasedSource;

  /// Whether [operator] may be a rate-up of [setup].
  bool allows(GachaSetup setup, int rarity, OperatorSummary operator) {
    final id = operator.id;
    if (operator.rarity != rarity) {
      return false;
    }
    final pool = setup.poolId == null ? null : data.pool(setup.poolId!);
    final choices =
        (rarity == 6 ? pool?.choices6 : pool?.choices5) ?? const <String>[];
    if (choices.isNotEmpty) {
      return choices.contains(id);
    }
    if (setup.type == GachaBannerType.collaboration) {
      return data.collaborationIds.contains(id);
    }
    if (setup.type == GachaBannerType.limited &&
        data.festivalIds.contains(id)) {
      return true;
    }
    final regular = data.headhunting[rarity]?.contains(id) ?? false;
    final kernel = data.kernelIds.contains(id);
    if (setup.type == GachaBannerType.kernel) {
      return regular && kernel;
    }
    // A banner of the past may have had someone who is a kernel operator
    // today.
    return data.aheadIds.contains(id) || (regular && (!kernel || pool != null));
  }
}

/// Reloads with the region and after a sync, as the pack does.
final gachaViewOfProvider =
    FutureProvider.family<GachaView, RegionCode>((ref, region) async {
  final service = ref.watch(operatorServiceProvider);
  final data = await ref.watch(gachaDataOfProvider(region).future);
  var operators = const <OperatorSummary>[];
  try {
    operators = await service.listOperators(OperatorQuery(region: region));
  } catch (_) {
    // The names are missing, not the banners.
  }
  return GachaView(
    data: data,
    operators: {for (final operator in operators) operator.id: operator},
  );
});

/// [gachaViewOfProvider] of the selected region.
final gachaViewProvider = ofSelectedRegion(gachaViewOfProvider);

/// The names of the region's items, for the tickets of a banner; empty
/// until the region has data.
final gachaItemNamesOfProvider =
    FutureProvider.family<Map<String, String>, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  if (snapshot == null) {
    return const {};
  }
  return {for (final item in snapshot.items) item.itemId: item.name};
});

/// [gachaItemNamesOfProvider] of the selected region.
final gachaItemNamesProvider = ofSelectedRegion(gachaItemNamesOfProvider);

/// The simulator as it stands: what it is set to and what was pulled.
class GachaPlay {
  const GachaPlay({
    this.setup = const GachaSetup(),
    this.session,
    this.batch = const [],
    this.touched = false,
  });

  final GachaSetup setup;

  /// Null before the first pull.
  final GachaSession? session;

  /// The latest pulls: one press of a button.
  final List<GachaPull> batch;

  /// Whether anything was chosen or pulled since the app started.
  final bool touched;

  List<GachaPull> get pulls => session?.pulls ?? const [];

  int get pullsSinceSix => session?.pullsSinceSix ?? 0;

  double get nextSixChance => gachaSixChance(pullsSinceSix);

  int countOf(int rarity) => pulls.where((p) => p.rarity == rarity).length;

  /// Who came and how often, the first one first; [rarity] alone.
  Map<String, int> collected(int rarity) {
    final counts = <String, int>{};
    for (final pull in pulls) {
      if (pull.rarity == rarity) {
        counts.update(pull.operatorId, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return counts;
  }
}

/// Kept in memory for the session, so the collection is still there after a
/// visit to an operator's page. A region has its own banners: switching
/// starts over.
final gachaPlayProvider =
    NotifierProvider<GachaPlayNotifier, GachaPlay>(GachaPlayNotifier.new);

class GachaPlayNotifier extends Notifier<GachaPlay> {
  @override
  GachaPlay build() {
    ref.watch(regionProvider);
    // An import replaces the settings this session started from.
    ref.watch(userDataRevisionProvider);
    return const GachaPlay();
  }

  /// Another banner: what was pulled belongs to the last one and goes.
  void configure(GachaSetup setup, {bool touched = true}) {
    state = GachaPlay(setup: setup, touched: touched || state.touched);
  }

  void setType(GachaBannerType type) {
    if (type != state.setup.type || state.setup.poolId != null) {
      configure(GachaSetup(type: type));
    }
  }

  void setFeatured(int rarity, List<String> ids) =>
      configure(state.setup.withFeatured(rarity, ids));

  void choosePool(GachaPool pool) => configure(GachaSetup.ofPool(pool));

  /// Keeps the type and the rate-ups, without the banner's own rules.
  void leavePool() => configure(state.setup.withoutPool());

  void pull(GachaData data, int count) {
    final session = state.session ??
        GachaSession(
          GachaBanner.of(data, state.setup),
          random: ref.read(gachaRandomProvider)(),
        );
    final batch = session.pull(count);
    state = GachaPlay(
      setup: state.setup,
      session: session,
      batch: batch,
      touched: true,
    );
  }

  /// Forgets the pulls and keeps the banner.
  void reset() => configure(state.setup);
}

/// The banner the page opens with when nothing was chosen before: of the
/// open ones the newest whose rate-ups are known.
GachaPool? gachaFirstPool(GachaData data, int now) {
  for (final pool in data.pools) {
    if (pool.isOpenAt(now) && pool.featured6.isNotEmpty) {
      return pool;
    }
  }
  return null;
}

/// [setup], from an earlier visit, as far as [view] still knows it: a
/// banner of another region goes, and so do operators nobody can pull here.
GachaSetup gachaKnownSetup(GachaView view, GachaSetup setup) {
  final poolId = setup.poolId;
  final pool = poolId == null ? null : view.data.pool(poolId);
  final kept = pool != null && GachaBannerType.of(pool.kind) == setup.type
      ? setup
      : setup.withoutPool();
  List<String> known(int rarity) => [
        for (final id in setup.featured(rarity))
          if (_isPreset(pool, id) ||
              switch (view.operators[id]) {
                final operator? => view.allows(kept, rarity, operator),
                null => false,
              })
            id,
      ];
  return kept.withFeatured(6, known(6)).withFeatured(5, known(5));
}

bool _isPreset(GachaPool? pool, String id) =>
    pool != null &&
    (pool.featured6.contains(id) || pool.featured5.contains(id));

/// The parts of the banner list.
enum GachaPoolGroup { open, upcoming, ahead, past }

GachaPoolGroup gachaGroupOf(GachaPool pool, int now) {
  if (pool.isUnreleased) {
    return GachaPoolGroup.ahead;
  }
  if (now < pool.openTime) {
    return GachaPoolGroup.upcoming;
  }
  return now <= pool.endTime ? GachaPoolGroup.open : GachaPoolGroup.past;
}

/// The banners of [group]: the next one first where they are still to come,
/// else the newest first.
List<GachaPool> gachaPoolsOf(GachaData data, GachaPoolGroup group, int now) {
  final pools = [
    for (final pool in data.pools)
      if (gachaGroupOf(pool, now) == group) pool,
  ];
  return group == GachaPoolGroup.upcoming || group == GachaPoolGroup.ahead
      ? pools.reversed.toList()
      : pools;
}
