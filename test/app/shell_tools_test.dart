import 'package:arknight_nexus/features/operators/paradox/paradox_map_screen.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/tool_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);
const _tablet = Size(800, 600);

/// Section names of the widgets keyed `<prefix>-<section>`, in tree order.
List<String> _sections(WidgetTester tester, String prefix) {
  final keyed = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> && key.value.startsWith('$prefix-');
  });
  return [
    for (final element in keyed.evaluate())
      (element.widget.key! as ValueKey<String>)
          .value
          .substring(prefix.length + 1),
  ];
}

/// Whether the bar entry keyed [key] is marked as the current one.
bool _selected(WidgetTester tester, String key) {
  return find
      .descendant(
        of: find.byKey(Key(key)),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      )
      .evaluate()
      .isNotEmpty;
}

/// The icon rail: the area its entries are laid out in.
Finder _rail() => find
    .ancestor(
      of: find.byKey(const Key('rail-home')),
      matching: find.byType(SafeArea),
    )
    .first;

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// [_back] across pages of other owners: see [pumpToolFrames].
Future<void> _backUnsettled(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await pumpToolFrames(tester);
}

const _todaysSections = [
  'home',
  'operators',
  'plan',
  'items',
  'stages',
  'account',
  'settings',
];

void main() {
  group('phone tab bar', () {
    testWidgets('without an available tool keeps the seven tabs', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x', available: false),
        location: '/',
        size: _phone,
      );

      expect(tester.takeException(), isNull);
      expect(_sections(tester, 'tab'), _todaysSections);
      expect(find.byKey(const Key('tab-tools')), findsNothing);
      expect(_selected(tester, 'tab-home'), isTrue);
    });

    testWidgets('without an available tool each section lights its own tab', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x', available: false),
        location: '/settings',
        size: _phone,
      );

      expect(_selected(tester, 'tab-settings'), isTrue);
      expect(
        [
          for (final section in _todaysSections)
            if (_selected(tester, 'tab-$section')) section,
        ],
        ['settings'],
      );
    });

    for (final location in [
      '/stages',
      '/account',
      '/settings',
      '/tools',
      '/tools/x',
      '/tools/x/child',
    ]) {
      testWidgets('with a tool has five tabs and More is lit on $location', (
        tester,
      ) async {
        // Only the bar is under test: the stage, account and settings pages
        // are other owners' and need not come to rest here.
        await pumpTool(
          tester,
          tool: fakeTool('x'),
          location: location,
          size: _phone,
          settle: false,
        );
        await pumpToolFrames(tester);

        expect(toolLocation(tester), location);
        const tabs = ['home', 'operators', 'plan', 'items', 'tools'];
        expect(_sections(tester, 'tab'), tabs);
        expect(
          [
            for (final tab in tabs)
              if (_selected(tester, 'tab-$tab')) tab,
          ],
          ['tools'],
        );
      });
    }

    testWidgets('with a tool the other tabs light for their own section', (
      tester,
    ) async {
      await pumpTool(tester, tool: fakeTool('x'), location: '/', size: _phone);
      expect(_selected(tester, 'tab-home'), isTrue);
      expect(_selected(tester, 'tab-tools'), isFalse);

      await tester.tap(find.byKey(const Key('tab-items')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), '/items');
      expect(_selected(tester, 'tab-items'), isTrue);
      expect(_selected(tester, 'tab-home'), isFalse);
    });

    testWidgets('More opens the hub, also from a section it stands for', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/settings',
        size: _phone,
      );

      await tester.tap(find.byKey(const Key('tab-tools')));
      await tester.pumpAndSettle();

      expect(toolLocation(tester), '/tools');
      expect(find.byKey(const Key('tool-x')), findsOneWidget);
    });
  });

  group('back on phones', () {
    testWidgets('with a tool: settings, the hub, home', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/settings',
        size: _phone,
      );

      await _back(tester);
      expect(toolLocation(tester), '/tools');
      await _back(tester);
      expect(toolLocation(tester), '/');
    });

    testWidgets('a tool page opened directly: the tool, then the hub', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/tools/x/child',
        size: _phone,
      );
      expect(find.text('tool:x/child'), findsOneWidget);

      await _back(tester);
      expect(toolLocation(tester), '/tools/x');
      expect(find.text('tool:x'), findsOneWidget);
      await _back(tester);
      expect(toolLocation(tester), '/tools');
      await _back(tester);
      expect(toolLocation(tester), '/');
    });

    testWidgets('a query does not make a tool page a deeper one', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/tools/x?item=30012',
        size: _phone,
      );

      await _back(tester);
      expect(toolLocation(tester), '/tools');
    });

    testWidgets('a stage opened directly: the list, the hub, home', (
      tester,
    ) async {
      // The stage pages may still be loading: only the locations count.
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/stages/main_01-07',
        size: _phone,
        settle: false,
      );
      await pumpToolFrames(tester);
      expect(toolLocation(tester), '/stages/main_01-07');

      await _backUnsettled(tester);
      expect(toolLocation(tester), '/stages');
      await _backUnsettled(tester);
      expect(toolLocation(tester), '/tools');
      await _back(tester);
      expect(toolLocation(tester), '/');
    });

    testWidgets('without an available tool settings returns home', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x', available: false),
        location: '/settings',
        size: _phone,
      );

      await _back(tester);
      expect(toolLocation(tester), '/');
    });
  });

  group('back on wide windows', () {
    testWidgets('settings returns home even with a tool', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/settings',
        size: _tablet,
      );

      await _back(tester);
      expect(toolLocation(tester), '/');
    });

    testWidgets('a tool page climbs to the tool, the hub, home', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/tools/x/child',
        size: _desktop,
      );

      await _back(tester);
      expect(toolLocation(tester), '/tools/x');
      await _back(tester);
      expect(toolLocation(tester), '/tools');
      await _back(tester);
      expect(toolLocation(tester), '/');
    });
  });

  testWidgets('the map of an operator climbs to the operator, then the list',
      (tester) async {
    await pumpTool(
      tester,
      tool: fakeTool('x', available: false),
      location: paradoxMapPath('char_002_amiya'),
      size: _desktop,
    );
    expect(find.byType(ParadoxMapScreen), findsOneWidget);

    await _backUnsettled(tester);
    expect(toolLocation(tester), '/operators/char_002_amiya');
    await _backUnsettled(tester);
    expect(toolLocation(tester), '/operators');
  });

  // An episode of a story set, a page of a season, an operation of a theme.
  for (final location in ['/tools/x/one/two', '/tools/x/one/op/two'])
    testWidgets('$location climbs to its theme first', (tester) async {
      Widget body(String label) => Material(child: Text(label));
      final guide = NexusTool(
        id: 'x',
        slug: 'x',
        group: NexusToolGroup.modes,
        icon: Icons.build_outlined,
        available: true,
        routes: (page) => [
          GoRoute(
            path: '/tools/x',
            pageBuilder: (context, state) => page(state, body('x')),
          ),
          GoRoute(
            path: '/tools/x/:theme',
            pageBuilder: (context, state) => page(state, body('theme')),
          ),
          GoRoute(
            path: '/tools/x/:theme/:page',
            pageBuilder: (context, state) => page(state, body('page')),
          ),
          GoRoute(
            path: '/tools/x/:theme/op/:id',
            pageBuilder: (context, state) => page(state, body('op')),
          ),
        ],
      );
      await pumpTool(
        tester,
        tool: guide,
        location: location,
        size: _desktop,
      );

      await _back(tester);
      expect(toolLocation(tester), '/tools/x/one');
      await _back(tester);
      expect(toolLocation(tester), '/tools/x');
    });

  testWidgets('a map of a past season climbs to the season, then its list',
      (tester) async {
    Widget body(String label) => Material(child: Text(label));
    final crisis = NexusTool(
      id: 'x',
      slug: 'x',
      group: NexusToolGroup.modes,
      icon: Icons.build_outlined,
      available: true,
      routes: (page) => [
        for (final path in const [
          '/tools/x',
          '/tools/x/history',
          '/tools/x/history/:season',
          '/tools/x/history/:season/:map',
        ])
          GoRoute(
            path: path,
            pageBuilder: (context, state) => page(state, body(path)),
          ),
      ],
    );
    // The address opened directly: nothing is left to pop.
    await pumpTool(
      tester,
      tool: crisis,
      location: '/tools/x/history/rune_season_1_1/level_rune_03-01',
      size: _desktop,
    );

    for (final below in [
      '/tools/x/history/rune_season_1_1',
      '/tools/x/history',
      '/tools/x',
      '/tools',
    ]) {
      await _back(tester);
      expect(toolLocation(tester), below);
    }
  });

  group('icon rail', () {
    for (final size in [_desktop, _tablet]) {
      final name = '${size.width.toInt()}x${size.height.toInt()}';

      testWidgets('$name with a tool lists Tools and keeps Settings last', (
        tester,
      ) async {
        await pumpTool(tester, tool: fakeTool('x'), size: size);

        expect(tester.takeException(), isNull);
        expect(_sections(tester, 'rail'), [
          'home',
          'operators',
          'plan',
          'items',
          'stages',
          'tools',
          'account',
          'settings',
        ]);
        expect(_selected(tester, 'rail-tools'), isTrue);
        // Settings sits at the bottom of the rail, below the spacer.
        final rail = tester.getRect(_rail());
        final settings = tester.getRect(find.byKey(const Key('rail-settings')));
        expect(settings.bottom, rail.bottom);
        expect(
          settings.top,
          greaterThan(
            tester.getRect(find.byKey(const Key('rail-account'))).bottom,
          ),
        );
        // The page's scroll view must stay the first one in the shell.
        expect(
          find.descendant(of: _rail(), matching: find.byType(Scrollable)),
          findsNothing,
        );
      });

      testWidgets('$name without an available tool is the rail of today', (
        tester,
      ) async {
        await pumpTool(
          tester,
          tool: fakeTool('x', available: false),
          location: '/settings',
          size: size,
        );

        expect(tester.takeException(), isNull);
        expect(_sections(tester, 'rail'), _todaysSections);
        expect(find.byKey(const Key('rail-tools')), findsNothing);
        expect(_selected(tester, 'rail-settings'), isTrue);
        expect(
          tester.getRect(find.byKey(const Key('rail-settings'))).bottom,
          tester.getRect(_rail()).bottom,
        );
        expect(
          find.descendant(of: _rail(), matching: find.byType(Scrollable)),
          findsNothing,
        );
      });
    }

    testWidgets('the Tools entry opens the hub', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/settings',
        size: _tablet,
      );

      await tester.tap(find.byKey(const Key('rail-tools')));
      await tester.pumpAndSettle();

      expect(toolLocation(tester), '/tools');
      expect(find.byKey(const Key('tool-x')), findsOneWidget);
      expect(_selected(tester, 'rail-tools'), isTrue);
    });

    testWidgets('scrolls in a window too low for eight entries', (
      tester,
    ) async {
      // Eight entries need 440px inside the rail's 20px padding.
      await pumpTool(tester, tool: fakeTool('x'), size: const Size(800, 400));

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: _rail(), matching: find.byType(Scrollable)),
        findsOneWidget,
      );

      final settings = find.byKey(const Key('rail-settings'));
      await tester.ensureVisible(settings);
      await tester.pumpAndSettle();
      await tester.tap(settings);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(toolLocation(tester), '/settings');
    });

    testWidgets('does not scroll when the eight entries just fit', (
      tester,
    ) async {
      await pumpTool(tester, tool: fakeTool('x'), size: const Size(800, 480));

      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: _rail(), matching: find.byType(Scrollable)),
        findsNothing,
      );
    });
  });

  group('home sidebar', () {
    testWidgets('lists Tools once a tool is available', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/',
        size: _desktop,
      );

      expect(tester.takeException(), isNull);
      expect(_sections(tester, 'sidebar'), [
        'home',
        'operators',
        'plan',
        'items',
        'stages',
        'tools',
        'account',
      ]);

      await tester.tap(find.byKey(const Key('sidebar-tools')));
      await tester.pumpAndSettle();
      expect(toolLocation(tester), '/tools');
    });

    testWidgets('without an available tool is the sidebar of today', (
      tester,
    ) async {
      await pumpTool(
        tester,
        tool: fakeTool('x', available: false),
        location: '/',
        size: _desktop,
      );

      expect(_sections(tester, 'sidebar'), [
        'home',
        'operators',
        'plan',
        'items',
        'stages',
        'account',
      ]);
    });
  });

  group('search buttons', () {
    // The palette has tests of its own: here a recorder stands in for it.
    late int opened;
    setUp(() => opened = 0);
    List<Override> withSearch() => [
          searchEnabledProvider.overrideWithValue(true),
          searchOpenerProvider.overrideWithValue(
            (context, {query = ''}) async => opened++,
          ),
        ];

    testWidgets('the rail starts with one', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        size: _desktop,
        overrides: withSearch(),
      );

      expect(tester.takeException(), isNull);
      final rail = _sections(tester, 'rail');
      expect(rail.take(2), ['search', 'home']);
      expect(rail.last, 'settings');
      expect(_selected(tester, 'rail-search'), isFalse);
      await tester.tap(find.byKey(const Key('rail-search')));
      expect(opened, 1);
      expect(toolLocation(tester), '/tools/x');
    });

    testWidgets('the rail counts it when it decides to scroll', (tester) async {
      // Nine entries need 496px inside the rail's 20px padding.
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        size: const Size(800, 536),
        overrides: withSearch(),
      );
      expect(tester.takeException(), isNull);
      final scrollable =
          find.descendant(of: _rail(), matching: find.byType(Scrollable));
      expect(scrollable, findsNothing);

      tester.view.physicalSize = const Size(800, 535);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(scrollable, findsOneWidget);
    });

    testWidgets('the sidebar of the home page starts with one', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/',
        size: _desktop,
        overrides: withSearch(),
      );

      expect(tester.takeException(), isNull);
      final search = find.byKey(const Key('sidebar-search'));
      expect(
        tester.getRect(search).bottom,
        lessThan(tester.getRect(find.byKey(const Key('sidebar-home'))).top),
      );
      await tester.tap(search);
      expect(opened, 1);
    });

    testWidgets('the phone tab bar stays as it is', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/',
        size: _phone,
        overrides: withSearch(),
      );
      expect(
        _sections(tester, 'tab'),
        ['home', 'operators', 'plan', 'items', 'tools'],
      );
    });

    testWidgets('without a palette there is none', (tester) async {
      await pumpTool(
        tester,
        tool: fakeTool('x'),
        location: '/',
        size: _desktop,
        overrides: [searchEnabledProvider.overrideWithValue(false)],
      );
      expect(find.byKey(const Key('sidebar-search')), findsNothing);
      await tester.tap(find.byKey(const Key('sidebar-tools')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rail-search')), findsNothing);
      expect(find.byKey(const Key('hub-search')), findsNothing);
    });
  });
}
