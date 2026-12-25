import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../services/user_data_service.dart';

final operatorFavoritesProvider =
    AsyncNotifierProvider<OperatorFavoritesNotifier, Set<String>>(
  OperatorFavoritesNotifier.new,
);

/// The favourite operators' ids, shared by every screen that marks them.
/// Reloads with [dataRevisionProvider], which a user data import bumps.
class OperatorFavoritesNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() {
    ref.watch(dataRevisionProvider);
    return _read(ref.watch(userDataServiceProvider));
  }

  /// Whether [operatorId] is a favourite after the call.
  Future<bool> toggle(String operatorId) async {
    final service = ref.read(userDataServiceProvider);
    final isFavorite = await service.toggleOperatorFavorite(operatorId);
    // Read back instead of patching the set: the service owns the id rules,
    // and its queue makes this read see every save made before it.
    state = AsyncData(await _read(service));
    return isFavorite;
  }

  Future<Set<String>> _read(UserDataService service) async {
    return Set.unmodifiable(await service.getFavorites());
  }
}
