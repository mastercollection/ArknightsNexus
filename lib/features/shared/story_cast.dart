import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/packs/story_cast.dart';
import '../../services/normalizers/packs/story_cast_pack.dart';
import 'region_async.dart';

/// Who speaks in the region's stories; null while its `story_cast` pack is
/// not published. Any other failure to load it is an error.
final storyCastOfProvider =
    FutureProvider.family<StoryCastData?, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(ref, region, () async {
    try {
      return await service.load<StoryCastData?>(region, storyCastPack);
    } on PackUnavailableFailure catch (failure) {
      if (failure.reason == PackUnavailableReason.notPublished) {
        return null;
      }
      rethrow;
    }
  });
});

/// [storyCastOfProvider] of the selected region.
final storyCastProvider = ofSelectedRegion(storyCastOfProvider);
