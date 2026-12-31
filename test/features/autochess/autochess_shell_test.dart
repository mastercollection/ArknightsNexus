import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/autochess.dart';
import 'package:arknight_nexus/features/autochess/autochess_page.dart';
import 'package:arknight_nexus/features/autochess/autochess_shell.dart';
import 'package:arknight_nexus/features/autochess/autochess_tool.dart';
import 'package:arknight_nexus/features/events/events_providers.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:arknight_nexus/i18n/extra/autochess.dart';
import 'package:arknight_nexus/services/normalizers/packs/autochess_pack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/autochess_sample.dart';
import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';

/// The tool switched on, whatever its pages say by now.
const _tool = NexusTool(
  id: 'autochess',
  slug: 'autochess',
  group: NexusToolGroup.modes,
  icon: Icons.grid_view_outlined,
  routes: autochessRoutes,
  available: true,
);

AutochessPage _page(String id, {bool available = true}) => AutochessPage(
      id: id,
      titleKey: 'autochess.page.$id',
      available: available,
      builder: (seasonId, state) => Text(
        '$id of $seasonId ${state.uri.queryParameters}',
      ),
    );

/// While the sample season runs.
final _during = DateTime.utc(2026, 9);

String _string(String key) => autochessExtraMessages['kr']![key]!;

void main() {
  late FakePackService packs;
  setUp(() {
    packs = FakePackService();
    putAutochessSample(packs);
  });

  Future<void> open(
    WidgetTester tester,
    String location, {
    Size size = const Size(1440, 900),
    List<AutochessPage>? pages,
    bool unreleased = true,
    DateTime? now,
  }) =>
      pumpTool(
        tester,
        tool: _tool,
        location: location,
        size: size,
        overrides: [
          packServiceProvider.overrideWithValue(packs),
          eventsClockProvider.overrideWithValue(() => now ?? _during),
          includeUnreleasedProvider.overrideWithValue(unreleased),
          autochessPagesProvider.overrideWithValue(
            pages ?? [_page('info'), _page('items'), _page('deck')],
          ),
        ],
      );

  test('the season to start with', () {
    String? of(List<AutochessSeasonInfo> seasons, int now) =>
        defaultAutochessSeason(seasons, now)?.id;
    const ahead = AutochessSeasonInfo(
      id: 'ahead',
      name: '',
      startTime: 300,
      unreleasedSource: 'cn',
    );
    const second =
        AutochessSeasonInfo(id: 'b', name: '', startTime: 200, endTime: 250);
    const first =
        AutochessSeasonInfo(id: 'a', name: '', startTime: 100, endTime: 150);
    // The one that runs, though a newer one is known already.
    expect(of([ahead, second, first], 120), 'a');
    // Between two and after them: the newest of the region.
    expect(of([ahead, second, first], 160), 'b');
    expect(of([ahead, second, first], 400), 'b');
    expect(of([ahead], 400), 'ahead');
    expect(of([], 400), isNull);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the tool opens the season that runs at ${size.width}',
        (tester) async {
      await open(tester, autochessTool.path, size: size);
      expect(find.text('info of act2autochess {}'), findsOneWidget);
      // Never the name alone: another season has the same.
      expect(find.text('위수 협의: 맹약 · 2026.08'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('another season and another page keep the rest of the address',
      (tester) async {
    await open(tester, autochessSeasonPath('act2autochess', page: 'items'));
    expect(find.text('items of act2autochess {}'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('autochess-season')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('위수 협의: 맹약 · 2026.04').last);
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/tools/autochess/act1autochess/items');
    expect(find.text('items of act1autochess {}'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('autochess-page-deck')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), '/tools/autochess/act1autochess/deck');
  });

  testWidgets('the query reaches the page', (tester) async {
    await open(tester, autochessDeckPath('act2autochess', code: 'a+b'));
    expect(find.text('deck of act2autochess {code: a+b}'), findsOneWidget);
  });

  testWidgets('a page that is not there or not ready opens the first',
      (tester) async {
    final pages = [_page('info'), _page('deck', available: false)];
    for (final page in ['nope', 'deck']) {
      await open(
        tester,
        autochessSeasonPath('act2autochess', page: page),
        pages: pages,
      );
      expect(find.text('info of act2autochess {}'), findsOneWidget);
      // One page alone needs no strip.
      expect(
        find.byKey(const ValueKey('autochess-page-info')),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a season of a region ahead says so, and follows the setting',
      (tester) async {
    final ahead = autochessSeasonPath('act3autochess');
    await open(tester, ahead);
    expect(find.text('info of act3autochess {}'), findsOneWidget);
    expect(find.textContaining('CN'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await open(tester, ahead, unreleased: false);
    expect(find.textContaining('info of'), findsNothing);
    expect(find.text(_string('autochess.season.missing')), findsOneWidget);
    await tester.tap(find.text(_string('autochess.season.toTool')));
    await tester.pumpAndSettle();
    expect(toolLocation(tester), autochessTool.path);
    expect(find.text('info of act2autochess {}'), findsOneWidget);
  });

  testWidgets('without a pack it says so', (tester) async {
    packs = FakePackService();
    await open(tester, autochessTool.path);
    expect(find.text('이 서버의 데이터는 아직 제공되지 않습니다.'), findsOneWidget);
  });

  testWidgets('a pack that fails can be tried again', (tester) async {
    packs.fail(
      RegionCode.kr,
      autochessPack.id,
      PackUnavailableReason.network,
    );
    await open(tester, autochessTool.path);
    expect(find.textContaining('info of'), findsNothing);
    final asked = packs.loads.length;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(packs.loads.length, greaterThan(asked));
  });
}
