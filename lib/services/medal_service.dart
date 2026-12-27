import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/medals.dart';
import 'normalizers/packs/medals_pack.dart';
import 'pack_service.dart';

/// The medal book of a region, from its published `medals` pack. Throws
/// `PackUnavailableFailure` when it cannot be loaded.
class MedalService {
  const MedalService(this._packs);

  final PackService _packs;

  Future<MedalsData> load(RegionCode region) => _packs.load(region, medalsPack);
}

final medalServiceProvider = Provider<MedalService>(
  (ref) => MedalService(ref.watch(packServiceProvider)),
);

/// Whether a medal can be earned at a moment, as far as the table says.
enum MedalStatus {
  /// The table sets no limit, or none that is still to come.
  unlimited,

  /// Within a period that ends.
  running,

  /// Between two periods, or before the first.
  waiting,

  /// After the last one the table knows.
  over,
}

/// What the table says about earning a medal at a moment.
typedef MedalTiming = ({
  MedalStatus status,

  /// The end of the period that runs, the start of the one to come, or the
  /// end of the last one; null when there is no such date.
  int? date,
});

/// The state of [medal] at [now] (seconds since 1970).
///
/// The dates are those the game stops and starts counting the medal at, for
/// an event the end of its rewards. An item that hands out a missed medal is
/// not in the table, so `over` never says that a medal is lost.
MedalTiming medalTimingAt(Medal medal, int now) {
  final periods = medal.periods;
  if (periods == null) {
    return (status: MedalStatus.unlimited, date: null);
  }
  for (final period in periods) {
    if (period.contains(now)) {
      return period.end == null
          ? (status: MedalStatus.unlimited, date: null)
          : (status: MedalStatus.running, date: period.end);
    }
    if (period.start case final start? when now < start) {
      return (status: MedalStatus.waiting, date: start);
    }
  }
  return (
    status: MedalStatus.over,
    date: periods.isEmpty ? null : periods.last.end,
  );
}
