import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/platform/app_update.dart';

/// The running build; empty (no checks) outside the published web app.
final appBuildProvider = Provider<String>((ref) => AppUpdate.build);

final appUpdateSourceProvider =
    Provider<AppUpdateSource>((ref) => AppUpdate.createSource());

final appUpdateClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// What is known about a newer deployed version of the web app.
@immutable
class AppUpdateStatus {
  const AppUpdateStatus({
    this.newBuild,
    this.dismissed = false,
    this.reloading = false,
  });

  /// The deployed build when it is not the running one.
  final String? newBuild;

  /// The message about [newBuild] was closed; the settings still show it.
  final bool dismissed;

  /// The reload was asked for and is fetching the new files.
  final bool reloading;

  bool get available => newBuild != null;
}

final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateStatus>(AppUpdateNotifier.new);

/// Compares the running build with the deployed one at start and when the
/// window gets the focus again, at most once per [checkInterval]. Never
/// reloads by itself. Without a build id it does nothing at all.
class AppUpdateNotifier extends Notifier<AppUpdateStatus> {
  static const checkInterval = Duration(minutes: 30);

  DateTime? _checkedAt;
  bool _disposed = false;

  @override
  AppUpdateStatus build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    if (ref.watch(appBuildProvider).isEmpty) {
      return const AppUpdateStatus();
    }
    final listener = AppLifecycleListener(onResume: _check);
    ref.onDispose(listener.dispose);
    scheduleMicrotask(_check);
    return const AppUpdateStatus();
  }

  Future<void> _check() async {
    if (_disposed) {
      return;
    }
    final now = ref.read(appUpdateClockProvider)();
    final since = _checkedAt == null ? null : now.difference(_checkedAt!);
    // A clock set back does not stop the checks.
    if (since != null && !since.isNegative && since < checkInterval) {
      return;
    }
    _checkedAt = now;
    final String? published;
    try {
      published = await ref.read(appUpdateSourceProvider).publishedBuild();
    } catch (error) {
      if (!_disposed) {
        ref.read(appLoggerProvider).info('App update check failed: $error');
      }
      return;
    }
    if (_disposed || published == null || state.reloading) {
      return;
    }
    if (published == ref.read(appBuildProvider)) {
      state = const AppUpdateStatus();
    } else if (published != state.newBuild) {
      state = AppUpdateStatus(newBuild: published);
    }
  }

  void dismiss() {
    state = AppUpdateStatus(
      newBuild: state.newBuild,
      dismissed: true,
      reloading: state.reloading,
    );
  }

  Future<void> reload() async {
    if (!state.available || state.reloading) {
      return;
    }
    final before = state;
    state = AppUpdateStatus(
      newBuild: before.newBuild,
      dismissed: before.dismissed,
      reloading: true,
    );
    try {
      await ref.read(appUpdateSourceProvider).reload();
    } catch (error, stackTrace) {
      if (!_disposed) {
        ref
            .read(appLoggerProvider)
            .warning('App reload failed', error, stackTrace);
        state = before;
      }
    }
  }
}
