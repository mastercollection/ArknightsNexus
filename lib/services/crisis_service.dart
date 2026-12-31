import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/crisis.dart';
import 'normalizers/packs/crisis_pack.dart';
import 'pack_service.dart';

/// The Holographic Combat Matrix of a region, from its published `crisis`
/// pack. Throws `PackUnavailableFailure` when it cannot be loaded.
class CrisisService {
  const CrisisService(this._packs);

  final PackService _packs;

  Future<CrisisData> load(RegionCode region) => _packs.load(region, crisisPack);
}

final crisisServiceProvider = Provider<CrisisService>(
  (ref) => CrisisService(ref.watch(packServiceProvider)),
);
