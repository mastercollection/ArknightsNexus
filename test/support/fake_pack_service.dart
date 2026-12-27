import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/services/pack_service.dart';

/// A [PackService] that serves what a test gave it: no site, no cache.
/// Anything else is not published.
class FakePackService implements PackService {
  /// [data] is keyed like [put] keys it: `'<region>|<packId>|<shard>'`.
  FakePackService([Map<String, Object?> data = const {}]) : _data = {...data};

  final Map<String, Object?> _data;
  final _failures = <String, PackUnavailableReason>{};

  /// Every [load] so far, as `'<region>|<packId>|<shard>'`.
  final loads = <String>[];

  /// Key: `'<region>|<packId>|<shard>'`; the value is the decoded data.
  void put<T>(
    RegionCode region,
    PackSpec<T> spec,
    T value, {
    String shard = '',
  }) {
    _data['${region.value}|${spec.id}|$shard'] = value;
  }

  /// Every load of the pack for [region] then throws with [reason], whatever
  /// was [put].
  void fail(RegionCode region, String packId, PackUnavailableReason reason) {
    _failures['${region.value}|$packId'] = reason;
  }

  /// Takes a [fail] back.
  void recover(RegionCode region, String packId) {
    _failures.remove('${region.value}|$packId');
  }

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    final key = '${region.value}|${spec.id}|$shard';
    loads.add(key);
    final reason = _failures['${region.value}|${spec.id}'];
    if (reason != null || !_data.containsKey(key)) {
      throw PackUnavailableFailure(
        'Fake pack ${spec.id} unavailable for ${region.value}',
        packId: spec.id,
        reason: reason ?? PackUnavailableReason.notPublished,
      );
    }
    return _data[key] as T;
  }

  @override
  Future<List<String>> shards(
    RegionCode region,
    PackSpec<Object?> spec,
  ) async {
    if (_failures.containsKey('${region.value}|${spec.id}')) {
      return const [];
    }
    final prefix = '${region.value}|${spec.id}|';
    return [
      for (final key in _data.keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ]..sort();
  }
}
