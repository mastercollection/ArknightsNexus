import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/logging_provider_observer.dart';
import 'app/providers.dart';
import 'features/shared/app_prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer(observers: [LoggingProviderObserver()]);
  final logger = container.read(appLoggerProvider);

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    logger.severe(
      '[flutter-error] ${details.exceptionAsString()}',
      details.exception,
      details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    logger.severe('[platform-error] $error', error, stack);
    return false;
  };

  logger.info('[app] started');

  await restoreRegion(container);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const ArknightNexusApp(),
    ),
  );
}
