import 'package:arknight_nexus/app/logging_provider_observer.dart';
import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/noop_app_logger.dart';

class _Logger extends NoopAppLogger {
  final errors = <Object?>[];

  @override
  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      errors.add(error);
}

void main() {
  test('logs a failed download once, and leaves packs to their service',
      () async {
    final logger = _Logger();
    final container = ProviderContainer(
      observers: [LoggingProviderObserver()],
      overrides: [appLoggerProvider.overrideWithValue(logger)],
    );
    addTearDown(container.dispose);
    const failure = NetworkFailure('GET https://x failed');
    final source = FutureProvider<int>((ref) => throw failure);
    final page = FutureProvider<int>((ref) => ref.watch(source.future));
    final pack = FutureProvider<int>(
      (ref) => throw const PackUnavailableFailure(
        'no pack',
        packId: 'x',
        reason: PackUnavailableReason.network,
      ),
    );

    await expectLater(container.read(page.future), throwsA(failure));
    await expectLater(container.read(pack.future), throwsA(anything));
    expect(logger.errors, [failure]);
  });
}
