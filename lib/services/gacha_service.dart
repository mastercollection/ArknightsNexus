import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/gacha.dart';
import 'normalizers/packs/gacha_pack.dart';
import 'pack_service.dart';

/// The banners of a region and who headhunting gives, from its published
/// `gacha` pack.
///
/// Throws `PackUnavailableFailure` when the pack cannot be loaded;
/// `ToolFailureView` shows it. `PackService` keeps the decoded pack, so
/// calling this again costs nothing.
class GachaService {
  const GachaService(this._packs);

  final PackService _packs;

  Future<GachaData> load(RegionCode region) => _packs.load(region, gachaPack);
}

final gachaServiceProvider = Provider<GachaService>((ref) {
  return GachaService(ref.watch(packServiceProvider));
});
