import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/tower.dart';
import 'normalizers/packs/tower_pack.dart';
import 'pack_service.dart';

/// Stationary Security Service of a region, from its published `tower` pack.
///
/// Every method throws `PackUnavailableFailure` when the pack cannot be
/// loaded; `ToolFailureView` shows it. `PackService` keeps the decoded pack,
/// so calling these again costs nothing.
class SssService {
  const SssService(this._packs);

  final PackService _packs;

  Future<TowerData> load(RegionCode region) => _packs.load(region, towerPack);

  /// The season running at [now] (the device's time when null); null between
  /// seasons and when the pack is older than the running one.
  Future<TowerSeason?> runningSeason(RegionCode region, {DateTime? now}) async {
    return (await load(region)).runningSeason(
      epochSecondsOf(now ?? DateTime.now()),
    );
  }

  /// The pack's times are epoch seconds.
  static int epochSecondsOf(DateTime time) =>
      time.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;

  static DateTime dateTimeOf(int epochSeconds) =>
      DateTime.fromMillisecondsSinceEpoch(
        epochSeconds * Duration.millisecondsPerSecond,
      );
}

final sssServiceProvider = Provider<SssService>((ref) {
  return SssService(ref.watch(packServiceProvider));
});
