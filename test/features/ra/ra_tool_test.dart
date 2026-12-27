import 'package:arknight_nexus/app/page_transitions.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/features/ra/ra_season.dart';
import 'package:arknight_nexus/features/ra/ra_season_switch.dart';
import 'package:arknight_nexus/features/ra/ra_tool.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/tool_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

/// A season page as the owners build theirs: the switch in its header.
class _SeasonPage extends ConsumerWidget {
  const _SeasonPage(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RdToolPage(
        title: 'season:$id',
        backTooltip: 'back',
        backFallback: raTool.path,
        headerBottom: RaSeasonSwitch.maybeOf(ref, current: id),
        child: const SizedBox.shrink(),
      );
}

/// The registered seasons with pages of this test, those in [available]
/// turned on: nothing here depends on how far their owners are.
List<RaSeason> _seasons(Set<String> available) => [
      for (final season in raSeasons)
        RaSeason(
          id: season.id,
          titleKey: season.titleKey,
          available: available.contains(season.id),
          routes: (page) => [
            GoRoute(
              path: raSeasonPath(season.id),
              pageBuilder: (context, state) =>
                  page(state, _SeasonPage(season.id)),
            ),
          ],
        ),
    ];

Future<void> _pump(
  WidgetTester tester, {
  required Set<String> available,
  Size size = _phone,
  String? location,
}) {
  final seasons = _seasons(available);
  return pumpTool(
    tester,
    tool: NexusTool(
      id: raTool.id,
      slug: raTool.slug,
      group: raTool.group,
      icon: raTool.icon,
      available: true,
      routes: (page) => raRoutesOf(seasons, page),
    ),
    location: location,
    size: size,
    overrides: [raSeasonsProvider.overrideWithValue(seasons)],
  );
}

Page<void> _page(
  GoRouterState state,
  Widget child, {
  NexusPageTransition? transition,
}) =>
    MaterialPage<void>(child: child);

List<String> _paths(List<RouteBase> routes) => [
      for (final route in routes)
        if (route is GoRoute) route.path,
    ];

void main() {
  test('the tool has the pages of the seasons that can be shown', () {
    final paths = _paths(raTool.routes(_page));

    expect(paths.first, raTool.path);
    for (final season in raSeasons) {
      expect(_paths(season.routes(_page)).first, raSeasonPath(season.id));
      expect(
        paths.contains(raSeasonPath(season.id)),
        season.available,
        reason: season.id,
      );
      for (final region in RegionCode.values) {
        expect(
          NexusI18n(region).t(season.titleKey),
          isNot(season.titleKey),
          reason: region.value,
        );
      }
    }
    expect(raTool.available, raSeasons.any((season) => season.available));
  });

  test('a season that is not available has no address', () {
    for (final (available, paths) in [
      (<String>{}, [raTool.path]),
      ({'sand'}, [raTool.path, raSeasonPath('sand')]),
      ({'anchor'}, [raTool.path, raSeasonPath('anchor')]),
    ]) {
      expect(_paths(raRoutesOf(_seasons(available), _page)), paths);
    }
  });

  testWidgets('with one season there is only its card and no switch', (
    tester,
  ) async {
    await _pump(tester, available: {'sand'});

    expect(find.byKey(const ValueKey('ra-season-sand')), findsOneWidget);
    expect(find.byKey(const ValueKey('ra-season-anchor')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('ra-season-sand')));
    await tester.pumpAndSettle();
    expect(find.text('season:sand'), findsOneWidget);
    expect(find.byType(RaSeasonSwitch), findsNothing);
  });

  for (final size in [_phone, _desktop]) {
    testWidgets('the seasons take each other\'s place at $size', (
      tester,
    ) async {
      await _pump(tester, available: {'sand', 'anchor'}, size: size);
      expect(find.byKey(const ValueKey('ra-season-anchor')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ra-season-sand')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('ra-switch-anchor')));
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raSeasonPath('anchor'));

      // Back leads out of both.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(toolTopLocation(tester), raTool.path);
    });
  }

  testWidgets('a season opened directly switches as well', (tester) async {
    await _pump(
      tester,
      available: {'sand', 'anchor'},
      location: raSeasonPath('sand'),
    );
    await tester.tap(find.byKey(const ValueKey('ra-switch-anchor')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), raSeasonPath('anchor'));

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(toolLocation(tester), raTool.path);
  });
}
