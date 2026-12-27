import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/logging/app_logger.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/region_select.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements UserDataRepository {
  final _inner = KeyValueUserDataRepository(MemoryKeyValueStore());

  Completer<void>? readGate;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<UserData> read() async {
    await readGate?.future;
    if (failReads) {
      throw const CacheFailure('unreadable');
    }
    return _inner.read();
  }

  @override
  Future<void> write(UserData data) async {
    if (failWrites) {
      throw const CacheFailure('disk full');
    }
    await _inner.write(data);
  }

  @override
  Future<void> backup() => _inner.backup();
}

class _Logger implements AppLogger {
  final warnings = <String>[];

  @override
  void info(String message) {}

  @override
  void warning(String message, [Object? error, StackTrace? stackTrace]) =>
      warnings.add(message);

  @override
  void severe(String message, [Object? error, StackTrace? stackTrace]) {}
}

ProviderContainer _container(_Repository repository, _Logger logger) {
  final container = ProviderContainer(
    overrides: [
      userDataRepositoryProvider.overrideWithValue(repository),
      appLoggerProvider.overrideWithValue(logger),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _pickJapan(
    WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(body: RdRegionSelect(semanticLabel: 'Region')),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('region-select')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('JP · 日本語').last);
  await tester.pumpAndSettle();
}

void main() {
  late _Repository repository;
  late _Logger logger;

  setUp(() {
    repository = _Repository();
    logger = _Logger();
  });

  testWidgets('the region chosen in the select returns at the next start',
      (tester) async {
    final container = _container(repository, logger);
    await _pickJapan(tester, container);
    expect(container.read(regionProvider), RegionCode.jp);

    final next = _container(repository, logger);
    await restoreRegion(next);
    expect(next.read(regionProvider), RegionCode.jp);
    expect(logger.warnings, isEmpty);
  });

  testWidgets('a failed save still shows the region', (tester) async {
    repository.failWrites = true;
    final container = _container(repository, logger);
    await _pickJapan(tester, container);

    expect(container.read(regionProvider), RegionCode.jp);
    expect(logger.warnings, hasLength(1));
  });

  test('without a stored region the app starts with the default', () async {
    final container = _container(repository, logger);
    await restoreRegion(container);

    expect(container.read(regionProvider), RegionCode.kr);
    expect(logger.warnings, isEmpty);
  });

  test('unreadable preferences do not stop the start', () async {
    repository.failReads = true;
    final container = _container(repository, logger);
    await restoreRegion(container);

    expect(container.read(regionProvider), RegionCode.kr);
    expect(logger.warnings, hasLength(1));
  });

  test('preferences that do not answer hold the start only for a moment',
      () async {
    repository.readGate = Completer<void>();
    final container = _container(repository, logger);
    await restoreRegion(container, timeout: const Duration(milliseconds: 20));

    expect(container.read(regionProvider), RegionCode.kr);
    expect(logger.warnings, hasLength(1));
    repository.readGate!.complete();
  });
}
