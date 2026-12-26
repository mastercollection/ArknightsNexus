import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/skins.dart';
import 'normalizers/packs/skins_pack.dart';
import 'pack_service.dart';

/// The outfits of a region, from its published `skins` pack, and their texts
/// from `skins_text`.
///
/// Every method throws `PackUnavailableFailure` when the pack cannot be
/// loaded; `ToolFailureView` shows it. `PackService` keeps the decoded pack,
/// so calling these again costs nothing.
class SkinService {
  const SkinService(this._packs);

  final PackService _packs;

  /// Every outfit, the unreleased ones included, the operators' own art and
  /// the series.
  Future<SkinsData> load(RegionCode region) => _packs.load(region, skinsPack);

  /// The texts of every outfit; only a page that shows one needs them.
  Future<SkinTextsData> loadTexts(RegionCode region) =>
      _packs.load(region, skinsTextPack);

  /// The outfits of an operator, newest first.
  Future<List<Outfit>> outfitsOf(RegionCode region, String operatorId) async =>
      (await load(region)).outfitsOf(operatorId);

  /// Null for an id no table has.
  Future<Outfit?> outfit(RegionCode region, String outfitId) async =>
      (await load(region)).outfit(outfitId);

  /// The outfits on sale at [now] (the device's time when null), the sale
  /// ending first first. An unreleased outfit is on sale elsewhere, so it is
  /// not listed.
  Future<List<Outfit>> onSale(RegionCode region, {DateTime? now}) async {
    final seconds = skinSecondsOf(now ?? DateTime.now());
    final running = [
      for (final outfit in (await load(region)).outfits)
        if (!outfit.isUnreleased)
          if (outfit.saleAt(seconds) case final sale?) (outfit, sale),
    ];
    // The pack's order (newest first) breaks ties: List.sort is not stable.
    final order = {
      for (final (index, (outfit, _)) in running.indexed) outfit.id: index,
    };
    running.sort((a, b) {
      final byEnd = a.$2.end.compareTo(b.$2.end);
      return byEnd != 0 ? byEnd : order[a.$1.id]!.compareTo(order[b.$1.id]!);
    });
    return [for (final (outfit, _) in running) outfit];
  }
}

/// The pack's times are seconds since 1970.
int skinSecondsOf(DateTime time) =>
    time.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;

DateTime skinTimeOf(int seconds) => DateTime.fromMillisecondsSinceEpoch(
      seconds * Duration.millisecondsPerSecond,
    );

final skinServiceProvider = Provider<SkinService>((ref) {
  return SkinService(ref.watch(packServiceProvider));
});
