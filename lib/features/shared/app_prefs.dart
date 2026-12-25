import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/penguin_matrix.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';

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

/// The stored preferences. Reloads with [dataRevisionProvider], which a user
/// data import bumps; the setters store the change and then show it, without
/// bumping the revision (nothing else in the user file changed).
class UserPrefsNotifier extends AsyncNotifier<UserPrefs> {
  /// What the latest setter asked to store while its save is still running.
  /// The next setter starts from it: starting from [state], two setters
  /// called back to back would each keep the other's old value.
  UserPrefs? _saving;

  @override
  Future<UserPrefs> build() {
    ref.watch(dataRevisionProvider);
    return ref.watch(userDataServiceProvider).readPrefs();
  }

  Future<void> setIncludeUnreleased(bool value) =>
      _save((prefs) => prefs.copyWith(includeUnreleased: value));

  /// Null follows the region again.
  Future<void> setPenguinServer(PenguinServer? server) => _save(
        (prefs) => server == null
            ? prefs.copyWith(followRegion: true)
            : prefs.copyWith(penguinServer: server),
      );

  Future<void> _save(UserPrefs Function(UserPrefs prefs) change) async {
    final loaded = await future;
    final next = change(_saving ?? loaded);
    _saving = next;
    try {
      final stored = await ref.read(userDataServiceProvider).writePrefs(next);
      state = AsyncData(stored);
    } finally {
      if (identical(_saving, next)) {
        _saving = null;
      }
    }
  }
}

/// True until the preferences are loaded.
final includeUnreleasedProvider = Provider<bool>((ref) {
  return ref.watch(userPrefsProvider).valueOrNull?.includeUnreleased ?? true;
});

/// The chosen server, else the region's.
final penguinServerProvider = Provider<PenguinServer>((ref) {
  return ref.watch(userPrefsProvider).valueOrNull?.penguinServer ??
      defaultPenguinServer(ref.watch(regionProvider));
});
