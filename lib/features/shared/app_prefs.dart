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
///
/// A setter changes its own preference in what is stored, not in what this
/// session loaded: another browser tab may have changed the others since.
/// Those then show here too, all but the region, which each tab has for
/// itself once it runs ([regionProvider]).
class UserPrefsNotifier extends AsyncNotifier<UserPrefs> {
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

  Future<void> setRegion(RegionCode region) =>
      _save((prefs) => prefs.copyWith(region: region));

  Future<void> _save(UserPrefs Function(UserPrefs prefs) change) async {
    // A load that ends after the save would show the old value again.
    await future;
    state = AsyncData(
      await ref.read(userDataServiceProvider).updatePrefs(change),
    );
  }
}

/// Shows [region] at once and keeps it for the next start. A failed save is
/// only logged: the app shows the region all the same.
Future<void> selectRegion(WidgetRef ref, RegionCode region) async {
  final logger = ref.read(appLoggerProvider);
  final prefs = ref.read(userPrefsProvider.notifier);
  ref.read(regionProvider.notifier).state = region;
  try {
    await prefs.setRegion(region);
  } on Object catch (error, stack) {
    logger.warning('[prefs] region not saved', error, stack);
  }
}

/// Sets the region chosen last, before the first frame: the app would load
/// the default region's data otherwise. Without a readable choice within
/// [timeout] the default stays.
Future<void> restoreRegion(
  ProviderContainer container, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    final prefs =
        await container.read(userPrefsProvider.future).timeout(timeout);
    if (prefs.region case final region?) {
      container.read(regionProvider.notifier).state = region;
    }
  } on Object catch (error, stack) {
    container
        .read(appLoggerProvider)
        .warning('[prefs] region not restored', error, stack);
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
