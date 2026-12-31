import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/features/tools/tools_hub_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/noop_app_logger.dart';
import '../support/tool_test_support.dart';

bool _resolves(GoRouter router, String location) =>
    !router.configuration.findMatch(Uri.parse(location)).isError;

void main() {
  for (final (address, target) in [
    ('/tools/x/nope', '/tools/x'),
    ('/tools/x/child/nope?a=b', '/tools/x'),
    ('/tools/nope', '/tools'),
    ('/nope', '/tools'),
  ]) {
    testWidgets('$address says there is no page and leads to $target',
        (tester) async {
      Future<void> open() async {
        await tester.pumpWidget(const SizedBox());
        await pumpTool(
          tester,
          tool: fakeTool('x'),
          location: address,
          size: const Size(390, 844),
        );
        expect(find.text('이 주소에는 페이지가 없습니다'), findsOneWidget);
        // Inside the app's frame.
        expect(find.byKey(const Key('tab-home')), findsOneWidget);
      }

      await open();
      await tester.tap(find.textContaining(' 열기'));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), target);

      await open();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(toolLocation(tester), target);
    });
  }

  testWidgets('back closes a dialog over the missing page first',
      (tester) async {
    await pumpTool(tester, tool: fakeTool('x'), location: '/nope');
    final missing = find.text('이 주소에는 페이지가 없습니다');
    unawaited(
      showDialog<void>(
        context: tester.element(missing),
        builder: (_) => const Text('dialog'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(missing, findsOneWidget);
  });

  group('createRouter', () {
    test('mounts the routes of an available tool', () {
      final router = createRouter(tools: [fakeTool('x')]);
      addTearDown(router.dispose);

      expect(_resolves(router, '/tools/x'), isTrue);
      expect(_resolves(router, '/tools/x/child'), isTrue);
      expect(_resolves(router, '/tools/x?item=30012'), isTrue);
    });

    test('leaves the routes of an unavailable tool out', () {
      final router = createRouter(
        tools: [fakeTool('x', available: false), fakeTool('y')],
      );
      addTearDown(router.dispose);

      expect(_resolves(router, '/tools/x'), isFalse);
      expect(_resolves(router, '/tools/x/child'), isFalse);
      expect(_resolves(router, '/tools/y'), isTrue);
    });

    test('always has the hub, by path and by name', () {
      for (final tools in [
        const <NexusTool>[],
        [fakeTool('x', available: false)],
        [fakeTool('x')],
      ]) {
        final router = createRouter(tools: tools);
        addTearDown(router.dispose);

        expect(_resolves(router, '/tools'), isTrue);
        expect(router.namedLocation(ToolsHubScreen.routeName), '/tools');
      }
    });

    test('keeps the routes the app already had', () {
      final router = createRouter(tools: [fakeTool('x')]);
      addTearDown(router.dispose);

      for (final location in [
        '/',
        '/operators',
        '/operators/char_002_amiya',
        '/operators/char_002_amiya/paradox',
        '/items',
        '/items/30012',
        '/plan',
        '/plan/char_002_amiya',
        '/stages',
        '/stages/main_01-07',
        '/account',
        '/settings',
      ]) {
        expect(_resolves(router, location), isTrue, reason: location);
      }
      expect(_resolves(router, '/nowhere'), isFalse);
    });

    test('asks each available tool for its routes once', () {
      final calls = <String, int>{};
      NexusTool counting(String id, {required bool available}) => NexusTool(
            id: id,
            slug: id,
            group: NexusToolGroup.reference,
            icon: Icons.build_outlined,
            available: available,
            routes: (page) {
              calls[id] = (calls[id] ?? 0) + 1;
              return const [];
            },
          );

      final router = createRouter(
        tools: [
          counting('on', available: true),
          counting('off', available: false),
        ],
      );
      addTearDown(router.dispose);

      expect(calls, {'on': 1});
    });

    test('with the registered tools resolves the hub', () {
      final router = createRouter();
      addTearDown(router.dispose);

      expect(_resolves(router, '/tools'), isTrue);
      for (final tool in nexusTools) {
        expect(_resolves(router, tool.path), tool.available, reason: tool.id);
      }
    });
  });

  test('routerProvider mounts the tools of nexusToolsProvider', () {
    final container = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        nexusToolsProvider.overrideWithValue([fakeTool('x')]),
      ],
    );
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    addTearDown(router.dispose);

    expect(_resolves(router, '/tools/x'), isTrue);
  });

  group('in the app', () {
    testWidgets('an available tool shows its page', (tester) async {
      await pumpTool(tester, tool: fakeTool('x'));

      expect(tester.takeException(), isNull);
      expect(toolLocation(tester), '/tools/x');
      expect(find.text('tool:x'), findsOneWidget);
    });

    testWidgets('a query in the location reaches the route builder', (
      tester,
    ) async {
      // What a tool with a link function like `farmItemPath` relies on.
      final tool = NexusTool(
        id: 'q',
        slug: 'q',
        group: NexusToolGroup.calculators,
        icon: Icons.build_outlined,
        available: true,
        routes: (page) => [
          GoRoute(
            path: '/tools/q',
            pageBuilder: (context, state) => page(
              state,
              Material(
                child: Text('item=${state.uri.queryParameters['item']}'),
              ),
            ),
          ),
        ],
      );

      await pumpTool(tester, tool: tool, location: '/tools/q?item=30012');

      expect(tester.takeException(), isNull);
      expect(toolLocation(tester), '/tools/q?item=30012');
      expect(find.text('item=30012'), findsOneWidget);

      // Without the query the same route gets nothing.
      toolRouter(tester).go(tool.path);
      await tester.pumpAndSettle();
      expect(find.text('item=null'), findsOneWidget);
    });

    testWidgets('the hub opens without any available tool', (tester) async {
      await pumpTool(tester, tool: fakeTool('x', available: false));

      expect(tester.takeException(), isNull);
      expect(toolLocation(tester), '/tools');
      expect(find.byType(ToolsHubScreen), findsOneWidget);
    });
  });
}
