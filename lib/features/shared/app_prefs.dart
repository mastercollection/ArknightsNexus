import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/penguin_matrix.dart';
import '../../domain/user_data.dart';

/// The Penguin Statistics server whose drop data matches [region]. Taiwan
/// has no server of its own and shares the CN data.
PenguinServer defaultPenguinServer(RegionCode region) => switch (region) {
      RegionCode.kr => PenguinServer.kr,
      RegionCode.jp => PenguinServer.jp,
      RegionCode.en => PenguinServer.us,
      RegionCode.cn || RegionCode.tw => PenguinServer.cn,
    };

final userPrefsProvider =
    AsyncNotifierProvider<UserPrefsNotifier, UserPrefs>(UserPrefsNotifier.new);

class UserPrefsNotifier extends AsyncNotifier<UserPrefs> {
  @override
  Future<UserPrefs> build() => throw UnimplementedError();

  Future<void> setIncludeUnreleased(bool value) => throw UnimplementedError();

  /// Null follows the region again.
  Future<void> setPenguinServer(PenguinServer? server) =>
      throw UnimplementedError();
}

/// True until the preferences are loaded.
final includeUnreleasedProvider = Provider<bool>(
  (ref) => throw UnimplementedError(),
);

/// The chosen server, else the region's.
final penguinServerProvider = Provider<PenguinServer>(
  (ref) => throw UnimplementedError(),
);
