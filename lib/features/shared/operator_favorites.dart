import 'package:flutter_riverpod/flutter_riverpod.dart';

final operatorFavoritesProvider =
    AsyncNotifierProvider<OperatorFavoritesNotifier, Set<String>>(
  OperatorFavoritesNotifier.new,
);

class OperatorFavoritesNotifier extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() => throw UnimplementedError();

  /// Whether [operatorId] is a favourite after the call.
  Future<bool> toggle(String operatorId) => throw UnimplementedError();
}
