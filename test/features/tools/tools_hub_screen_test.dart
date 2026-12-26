import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);
const _tablet = Size(800, 600);

const _kr = NexusI18n(RegionCode.kr);
const _en = NexusI18n(RegionCode.en);

/// Ids of the widgets keyed `<prefix>-<id>`, in tree order.
List<String> _keyed(WidgetTester tester, String prefix) {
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

Offset _at(WidgetTester tester, String key) =>
    tester.getTopLeft(find.byKey(Key(key)));

/// Tools of three groups, registered out of display order, with one hidden.
List<NexusTool> _mixedTools() => [
      fakeTool('calc', group: NexusToolGroup.calculators, order: 10),
      fakeTool('zeta', order: 20),
      fakeTool('hidden', available: false, order: 1),
      fakeTool('alpha', order: 20),
      fakeTool('mode', group: NexusToolGroup.modes),
      fakeTool('first', order: 5),
    ];

Future<void> _pumpHub(
  WidgetTester tester, {
  required List<NexusTool> tools,
  required Size size,
  RegionCode? region,
}) {
  return pumpTool(
    tester,
    tool: tools.first,
    otherTools: tools.skip(1).toList(),
    location: '/tools',
    size: size,
    overrides: [
      if (region != null) regionProvider.overrideWith((ref) => region),
    ],
  );
}

void main() {
  for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
    group('tools hub, $name', () {
      testWidgets('groups the available tools and orders them', (tester) async {
        await _pumpHub(tester, tools: _mixedTools(), size: size);

        expect(tester.takeException(), isNull);
        expect(find.text(_kr.t('tools.title')), findsOneWidget);
        // By group, then by order, then by id.
        expect(
          _keyed(tester, 'tool'),
          ['first', 'alpha', 'zeta', 'calc', 'mode'],
        );
        expect(find.byKey(const Key('tool-hidden')), findsNothing);

        final reference = find.text(_kr.t('tools.group.reference'));
        final calculators = find.text(_kr.t('tools.group.calculators'));
        final modes = find.text(_kr.t('tools.group.modes'));
        expect(reference, findsOneWidget);
        expect(calculators, findsOneWidget);
        expect(modes, findsOneWidget);
        // A group without an available tool has no block.
        expect(find.text(_kr.t('tools.group.planners')), findsNothing);

        final referenceTop = tester.getTopLeft(reference).dy;
        final calculatorsTop = tester.getTopLeft(calculators).dy;
        final modesTop = tester.getTopLeft(modes).dy;
        expect(referenceTop, lessThan(_at(tester, 'tool-first').dy));
        expect(_at(tester, 'tool-zeta').dy, lessThan(calculatorsTop));
        expect(calculatorsTop, lessThan(_at(tester, 'tool-calc').dy));
        expect(_at(tester, 'tool-calc').dy, lessThan(modesTop));
        expect(modesTop, lessThan(_at(tester, 'tool-mode').dy));
        expect(find.text(_kr.t('tools.empty')), findsNothing);
      });

      testWidgets('lays a group out as a grid that fits the window', (
        tester,
      ) async {
        await _pumpHub(tester, tools: _mixedTools(), size: size);

        final first = _at(tester, 'tool-first');
        final alpha = _at(tester, 'tool-alpha');
        final zeta = _at(tester, 'tool-zeta');
        if (size == _phone) {
          // One column.
          expect(alpha.dx, first.dx);
          expect(alpha.dy, greaterThan(first.dy));
          expect(zeta.dy, greaterThan(alpha.dy));
        } else {
          // Three tiles of equal size side by side.
          expect(alpha.dy, first.dy);
          expect(zeta.dy, first.dy);
          expect(alpha.dx, greaterThan(first.dx));
          expect(zeta.dx, greaterThan(alpha.dx));
          expect(
            tester.getSize(find.byKey(const Key('tool-alpha'))),
            tester.getSize(find.byKey(const Key('tool-first'))),
          );
        }
      });

      testWidgets('a tile shows the title and summary and opens the tool', (
        tester,
      ) async {
        // `enemies` has real strings; the fake tool borrows them by id.
        await _pumpHub(tester, tools: [fakeTool('enemies')], size: size);

        final tile = find.byKey(const Key('tool-enemies'));
        expect(
          find.descendant(
            of: tile,
            matching: find.text(_kr.t('enemies.tool.title')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.text(_kr.t('enemies.tool.summary')),
          ),
          findsOneWidget,
        );

        await tester.tap(tile);
        await tester.pumpAndSettle();

        expect(toolLocation(tester), '/tools/enemies');
        expect(find.text('tool:enemies'), findsOneWidget);
        // Opened with `go`: the tool replaces the hub instead of covering it.
        expect(toolRouter(tester).canPop(), isFalse);
      });

      testWidgets('follows the language of the region', (tester) async {
        await _pumpHub(
          tester,
          tools: [fakeTool('enemies')],
          size: size,
          region: RegionCode.en,
        );

        expect(find.text('Tools'), findsOneWidget);
        expect(find.text('Reference'), findsOneWidget);
        // The tool's own strings may be reworded by its owner.
        expect(find.text(_en.t('enemies.tool.title')), findsOneWidget);
        expect(find.text(_en.t('enemies.tool.summary')), findsOneWidget);
        expect(find.text(_kr.t('tools.group.reference')), findsNothing);
      });

      testWidgets('long texts wrap without overflowing', (tester) async {
        await _pumpHub(
          tester,
          tools: [
            // The keys themselves are shown: long strings without spaces.
            fakeTool('a_tool_with_a_very_long_identifier_for_its_title_key'),
            fakeTool('another_tool_with_a_very_long_identifier_for_its_key'),
          ],
          size: size,
        );

        expect(tester.takeException(), isNull);
      });

      testWidgets('the header opens the search', (tester) async {
        var opened = 0;
        await pumpTool(
          tester,
          tool: fakeTool('x'),
          location: '/tools',
          size: size,
          overrides: [
            searchEnabledProvider.overrideWithValue(true),
            searchOpenerProvider.overrideWithValue(
              (context, {query = ''}) async => opened++,
            ),
          ],
        );

        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const Key('hub-search')));
        expect(opened, 1);
      });

      testWidgets('without an available tool shows the empty state', (
        tester,
      ) async {
        await _pumpHub(
          tester,
          tools: [fakeTool('x', available: false)],
          size: size,
        );

        expect(tester.takeException(), isNull);
        expect(find.text(_kr.t('tools.title')), findsOneWidget);
        expect(find.text(_kr.t('tools.empty')), findsOneWidget);
        expect(_keyed(tester, 'tool'), isEmpty);
        // The seven tabs are still there, so no page needs a link here.
        expect(find.text(_kr.t('tools.pages')), findsNothing);
        expect(_keyed(tester, 'hub-section'), isEmpty);
        for (final group in NexusToolGroup.values) {
          expect(find.text(_kr.t('tools.group.${group.name}')), findsNothing);
        }
      });
    });
  }

  group('tools hub, pages block', () {
    testWidgets('phones list the sections without a tab above the tools', (
      tester,
    ) async {
      await _pumpHub(tester, tools: [fakeTool('x')], size: _phone);

      expect(find.text(_kr.t('tools.pages')), findsOneWidget);
      expect(
        _keyed(tester, 'hub-section'),
        ['stages', 'account', 'settings'],
      );
      for (final labelKey in [
        'shell.nav.stages',
        'shell.nav.account',
        'shell.nav.settings',
      ]) {
        expect(
          find.descendant(
            of: find.byKey(
              Key('hub-section-${labelKey.split('.').last}'),
            ),
            matching: find.text(_kr.t(labelKey)),
          ),
          findsOneWidget,
        );
      }
      expect(
        _at(tester, 'hub-section-settings').dy,
        lessThan(_at(tester, 'tool-x').dy),
      );
      // A comfortable touch target.
      expect(
        tester.getSize(find.byKey(const Key('hub-section-stages'))).height,
        greaterThanOrEqualTo(48),
      );
    });

    for (final section in ['stages', 'account', 'settings']) {
      testWidgets('a row opens /$section and back returns to the hub', (
        tester,
      ) async {
        await _pumpHub(tester, tools: [fakeTool('x')], size: _phone);

        // The page behind the row is another owner's and may still be
        // loading: only the route counts.
        await tester.tap(find.byKey(Key('hub-section-$section')));
        await pumpToolFrames(tester);
        expect(toolLocation(tester), '/$section');
        // Opened with `go`: section roots never stack.
        expect(toolRouter(tester).canPop(), isFalse);

        await tester.binding.handlePopRoute();
        await pumpToolFrames(tester);
        expect(toolLocation(tester), '/tools');
        expect(find.byKey(const Key('tool-x')), findsOneWidget);
      });
    }

    testWidgets('wide windows keep clear of the system insets', (tester) async {
      // A tablet with a status bar and a navigation bar on the right edge.
      tester.view.padding = const FakeViewPadding(top: 48, right: 40);
      await _pumpHub(tester, tools: [fakeTool('x')], size: _tablet);

      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text(_kr.t('tools.title'))).dy,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getRect(find.byKey(const Key('tool-x'))).right,
        lessThanOrEqualTo(_tablet.width - 40),
      );
    });

    testWidgets('wide windows have the rail instead', (tester) async {
      await _pumpHub(tester, tools: [fakeTool('x')], size: _desktop);

      expect(find.text(_kr.t('tools.pages')), findsNothing);
      expect(_keyed(tester, 'hub-section'), isEmpty);
      expect(find.byKey(const Key('rail-stages')), findsOneWidget);
    });
  });
}
