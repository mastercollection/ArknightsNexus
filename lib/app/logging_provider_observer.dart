import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors/app_failure.dart';
import 'providers.dart';

/// Logs what a provider failed with: the pages show the user a sentence
/// ([AppFailure]s have the address and the status in their message).
class LoggingProviderObserver extends ProviderObserver {
  Object? _last;

  @override
  void providerDidFail(
    ProviderBase<Object?> provider,
    Object error,
    StackTrace stackTrace,
    ProviderContainer container,
  ) {
    // The pack service logs its own failures, and one error goes through
    // every provider that waits for the failed one.
    if (error is PackUnavailableFailure || identical(error, _last)) {
      return;
    }
    _last = error;
    container.read(appLoggerProvider).warning(
          '[provider] ${provider.name ?? provider.runtimeType} failed',
          error,
          stackTrace,
        );
  }
}
