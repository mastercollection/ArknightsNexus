import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/app/app.dart';
import 'package:arknight_nexus/app/browser_history.dart';
import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/home/home_test_support.dart';
import '../support/fake_pack_service.dart';
import '../support/noop_app_logger.dart';
import '../support/tool_test_support.dart';

/// A browser tab as Flutter's web engine drives it: the routes the app
/// reports become entries, and moving to an entry sends its route back.
class _Tab implements BrowserHistory {
  _Tab(this.tester, {this.numbered = true}) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method == 'routeInformationUpdated') {
        final route = Map<String, Object?>.from(call.arguments as Map);
        // As the browser does: the state is a copy.
        final entry = (
          route['uri']! as String,
          jsonDecode(jsonEncode(route['state'])) as Object?,
        );
        if (route['replace'] == true && entries.isNotEmpty) {
          entries[index] = entry;
        } else {
          entries.removeRange(entries.isEmpty ? 0 : index + 1, entries.length);
          entries.add(entry);
          index = entries.length - 1;
        }
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.navigation, null),
    );
  }

  final WidgetTester tester;
  final bool numbered;
  final entries = <(String, Object?)>[];
  int index = 0;

  String get address => entries[index].$1;

  @override
  int? get position => numbered ? index : null;

  @override
  void go(int delta) {
    unawaited(Future(() => _moveTo(index + delta)));
  }

  Future<void> back() => _move(index - 1);
  Future<void> forward() => _move(index + 1);

  Future<void> _move(int to) async {
    _moveTo(to);
    await tester.pumpAndSettle();
  }

  /// The user enters [address].
  Future<void> enter(String address) async {
    entries.removeRange(index + 1, entries.length);
    entries.add((address, null));
    await _move(index + 1);
  }

  void _moveTo(int to) {
    index = to;
    final (location, state) = entries[to];
    unawaited(
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.navigation.name,
        const JSONMethodCodec().encodeMethodCall(
          MethodCall(
            'pushRouteInformation',
            {'location': location, 'state': state},
          ),
        ),
        (_) {},
      ),
    );
  }
}

class _NoopSync implements RegionSyncService {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future<SyncResult>.error(StateError('no data for ${RegionCode.kr}'));
}

void main() {
  /// The app on `/tools/x`, reached from the hub.
  Future<_Tab> open(WidgetTester tester, {bool numbered = true}) async {
    final tab = _Tab(tester, numbered: numbered);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appLoggerProvider.overrideWithValue(NoopAppLogger()),
          browserHistoryProvider.overrideWithValue(tab),
          operatorServiceProvider.overrideWithValue(HomeFakeOperatorService()),
          itemServiceProvider.overrideWithValue(HomeFakeItemService()),
          regionSyncServiceProvider.overrideWithValue(_NoopSync()),
          packServiceProvider.overrideWithValue(FakePackService()),
          searchEnabledProvider.overrideWithValue(false),
          nexusToolsProvider.overrideWithValue([fakeTool('x'), fakeTool('y')]),
        ],
        child: const ArknightNexusApp(),
      ),
    );
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(
      tester.element(find.byType(ArknightNexusApp)),
    ).read(routerProvider);
    router.go('/tools');
    await tester.pumpAndSettle();
    unawaited(router.push('/tools/x'));
    await tester.pumpAndSettle();
    expect(tab.entries, hasLength(3));
    return tab;
  }

  Future<void> openSheet(
    WidgetTester tester,
    String title, {
    Future<bool> Function()? onCloseRequest,
  }) async {
    unawaited(
      showRdSheet<void>(
        context: rootNavigatorKey.currentContext!,
        builder: (_) => RdSheetFrame(
          title: title,
          onCloseRequest: onCloseRequest,
          child: const Text('content'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final page = find.text('tool:x');

  testWidgets('browser back closes a sheet and keeps its page', (tester) async {
    final tab = await open(tester);
    final address = tab.address;
    await openSheet(tester, 'sheet');

    await tab.back();
    expect(find.text('sheet'), findsNothing);
    expect(page, findsOneWidget);
    expect(tab.address, address);
    expect(tab.entries, hasLength(3));

    // The next one leaves the page.
    await tab.back();
    expect(page, findsNothing);
    expect(tab.address, '/tools');
    expect(tester.takeException(), isNull);
  });

  testWidgets('back closes sheets one at a time', (tester) async {
    final tab = await open(tester);
    await openSheet(tester, 'lower');
    await openSheet(tester, 'upper');

    await tab.back();
    expect(find.text('upper'), findsNothing);
    expect(find.text('lower'), findsOneWidget);
    await tab.back();
    expect(find.text('lower'), findsNothing);
    expect(page, findsOneWidget);
  });

  testWidgets('back asks a sheet that guards its close', (tester) async {
    final tab = await open(tester);
    var may = false;
    await openSheet(tester, 'sheet', onCloseRequest: () async => may);

    await tab.back();
    expect(find.text('sheet'), findsOneWidget);
    expect(page, findsOneWidget);
    may = true;
    await tab.back();
    expect(find.text('sheet'), findsNothing);
    expect(page, findsOneWidget);
  });

  testWidgets('forward closes a sheet too and stays possible', (tester) async {
    final tab = await open(tester);
    await tab.back();
    expect(page, findsNothing);
    await openSheet(tester, 'sheet');

    await tab.forward();
    expect(find.text('sheet'), findsNothing);
    expect(page, findsNothing);
    await tab.forward();
    expect(page, findsOneWidget);
  });

  testWidgets('an entered address closes every sheet', (tester) async {
    final tab = await open(tester);
    await openSheet(tester, 'lower');
    await openSheet(tester, 'upper', onCloseRequest: () async => false);

    await tab.enter('/tools/y');
    expect(find.text('upper'), findsNothing);
    expect(find.text('lower'), findsNothing);
    expect(find.text('tool:y'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without a number of the entry the sheet goes with the page',
      (tester) async {
    final tab = await open(tester, numbered: false);
    await openSheet(tester, 'sheet');

    await tab.back();
    expect(find.text('sheet'), findsNothing);
    expect(page, findsNothing);
    expect(tab.address, '/tools');
  });
}
