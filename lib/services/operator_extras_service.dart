import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/errors/app_failure.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/archive.dart';
import '../domain/packs/operator_extras.dart';
import 'normalizers/packs/operator_extras_pack.dart';
import 'pack_service.dart';

/// Reads the records and the Paradox Simulation of an operator (pack
/// `operator_extras`), one shard per call.
class OperatorExtrasService {
  const OperatorExtrasService(this._packs);

  final PackService _packs;

  /// Without records and simulation for an operator that has neither; null
  /// while the pack is not published for [region]. Any other failure to load
  /// it is a `PackUnavailableFailure`.
  Future<OperatorExtras?> extras(RegionCode region, String operatorId) async {
    try {
      final shard = await _packs.load(
        region,
        operatorExtrasPack,
        shard: operatorPackShardOf(operatorId),
      );
      return shard.operators[operatorId] ?? const OperatorExtras();
    } on PackUnavailableFailure catch (failure) {
      if (failure.reason == PackUnavailableReason.notPublished) {
        return null;
      }
      rethrow;
    }
  }
}

final operatorExtrasServiceProvider = Provider<OperatorExtrasService>(
  (ref) => OperatorExtrasService(ref.watch(packServiceProvider)),
);
