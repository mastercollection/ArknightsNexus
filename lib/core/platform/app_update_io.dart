import 'app_update.dart';

AppUpdateSource createAppUpdateSource() => const _NoAppUpdateSource();

/// Installed apps are updated by their store or installer.
class _NoAppUpdateSource implements AppUpdateSource {
  const _NoAppUpdateSource();

  @override
  Future<String?> publishedBuild() async => null;

  @override
  Future<void> reload() async {}
}
