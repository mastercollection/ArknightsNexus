import 'dart:async';

import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/enemies/enemy_detail_screen.dart';
import 'package:arknight_nexus/features/enemies/enemy_filters.dart';
import 'package:arknight_nexus/features/enemies/enemy_widgets.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/services/enemy_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import 'enemy_test_support.dart';

void main() {
  final fixture = EnemyFixture.load();
  final codex = fixture.codex;
  final total = codex.entries.length;

  Finder count() => find.byKey(const Key('enemy-count'));
  String countText(WidgetTester tester) => tester.widget<Text>(count()).data!;

  String searchText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  /// The ids of the cards the grid has built, top first.
  List<String> cards(WidgetTester tester) => [
        for (final card in tester.widgetList<EnemyCard>(find.byType(EnemyCard)))
          card.enemy.enemyId,
      ];

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    // The list follows at once; the URL after a pause in the typing.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  for (final (name, size) in enemyTestSizes) {
    final wide = size.width >= 1000;

    group(name, () {
      testWidgets('lists the archive in its order, with the number of enemies',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        expect(countText(tester), '적 $total종');
        final shown = cards(tester);
        expect(shown, enemyIds(codex.entries).take(shown.length));
        expect(shown, isNot(contains('enemy_10082_mpweak')));

        // Name, code, rank, race and the four base stats of the first one.
        final first = find.byKey(const ValueKey('enemy_1007_slime'));
        for (final text in ['원석충', '일반', '감염 생물', '550', '130']) {
          expect(
            find.descendant(of: first, matching: find.text(text)),
            findsOneWidget,
            reason: text,
          );
        }
        // The portrait's stand-in and the badge.
        expect(
          find.descendant(of: first, matching: find.text('B1')),
          findsNWidgets(2),
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('searches names, codes and ability text and keeps it in ?q=',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        await search(tester, '침식 손상');
        expect(countText(tester), '$total종 중 3종');
        expect(cards(tester), [
          'enemy_1164_bmbmot_3',
          'enemy_1522_captan',
          'enemy_9018_actrpa',
        ]);
        expect(
          Uri.parse(toolLocation(tester)).queryParameters['q'],
          '침식 손상',
        );

        await search(tester, 'du29');
        expect(cards(tester), ['enemy_1289_dubmb']);

        await search(tester, '');
        expect(countText(tester), '적 $total종');
        expect(toolLocation(tester), '/tools/enemies');
      });

      testWidgets('starts with the search of a link', (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          location: '/tools/enemies?q=${Uri.encodeQueryComponent('패트리어트')}',
          overrides: enemyOverrides(fixture),
        );

        expect(searchText(tester), '패트리어트');
        expect(cards(tester), ['enemy_1506_patrt']);
        expect(countText(tester), '$total종 중 1종');
      });

      testWidgets('filters by facets and by reinforced levels', (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        final button = find.byKey(const Key('enemy-filter-button'));
        if (wide) {
          // The side column is always there.
          expect(button, findsNothing);
        } else {
          await tester.tap(button);
          await tester.pumpAndSettle();
        }
        final panel = find.byType(EnemyFilterPanel);
        expect(panel, findsOneWidget);
        Finder chip(String label) =>
            find.descendant(of: panel, matching: find.text(label));
        Future<void> pick(String label) async {
          await tester.ensureVisible(chip(label));
          await tester.pumpAndSettle();
          await tester.tap(chip(label));
          await tester.pumpAndSettle();
        }

        int found(EnemyFilters filters) => codex.search(filters).length;
        const bosses = EnemyFilters(
          facets: {
            EnemyFacet.rank: {'BOSS'},
          },
        );
        const bossesAndElites = EnemyFilters(
          facets: {
            EnemyFacet.rank: {'BOSS', 'ELITE'},
          },
        );
        const sarkazAmongThem = EnemyFilters(
          facets: {
            EnemyFacet.rank: {'BOSS', 'ELITE'},
            EnemyFacet.race: {'sarkaz'},
          },
        );

        await pick('보스');
        expect(countText(tester), '$total종 중 ${found(bosses)}종');
        // Another value of the same facet widens, another facet narrows.
        await pick('정예');
        expect(countText(tester), '$total종 중 ${found(bossesAndElites)}종');
        await pick('살카즈');
        expect(countText(tester), '$total종 중 ${found(sarkazAmongThem)}종');
        expect(found(sarkazAmongThem), 2);

        // The reset clears the facets.
        await tester.ensureVisible(chip('초기화'));
        await tester.pumpAndSettle();
        await tester.tap(chip('초기화'));
        await tester.pumpAndSettle();
        expect(countText(tester), '적 $total종');

        final reinforced = find.byKey(const Key('enemy-reinforced-only'));
        await tester.ensureVisible(reinforced);
        await tester.pumpAndSettle();
        await tester.tap(reinforced);
        await tester.pumpAndSettle();
        final withLevels = found(const EnemyFilters(reinforcedOnly: true));
        expect(withLevels, greaterThan(0));
        expect(countText(tester), '$total종 중 $withLevels종');
        expect(tester.takeException(), isNull);
      });

      testWidgets('orders by a stat, either way', (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        await tester.tap(find.byKey(const Key('enemy-sort')));
        await tester.pumpAndSettle();
        // The cards label their HP with the same word; the menu is on top.
        await tester.tap(find.text('체력').last);
        await tester.pumpAndSettle();
        final byHp = enemyIds(
          codex.search(
            const EnemyFilters(),
            sort: EnemySort.hp,
            descending: true,
          ),
        );
        expect(byHp.first, 'enemy_9018_actrpa');
        var shown = cards(tester);
        expect(shown, byHp.take(shown.length));

        await tester.tap(find.byKey(const Key('enemy-sort-direction')));
        await tester.pumpAndSettle();
        // Not the same list backwards: equal values keep the archive's
        // order both ways.
        final byHpAscending = enemyIds(
          codex.search(const EnemyFilters(), sort: EnemySort.hp),
        );
        shown = cards(tester);
        expect(shown, byHpAscending.take(shown.length));
        expect(shown.first, 'enemy_1196_msfyin');
      });

      testWidgets('shows an HP of a million whole and apart from the ATK',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          location: '/tools/enemies?q=sp13',
          overrides: enemyOverrides(fixture),
        );

        final card = find.byKey(const ValueKey('enemy_9018_actrpa'));
        Finder inCard(String text) =>
            find.descendant(of: card, matching: find.text(text));
        final hp = find.descendant(
          of: card,
          matching: find.textContaining(RegExp(r'^2,500,000$')),
        );
        // Nothing of it is cut: the number has the width it asks for, and
        // what is drawn ends before the next one starts.
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: hp, matching: find.byType(RichText)),
        );
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - 0.01,
          ),
        );
        expect(
          tester.getRect(hp).right,
          lessThan(tester.getRect(inCard('600')).left),
        );
        expect(tester.getRect(hp).height, greaterThan(9));
        expect(inCard('오리지늄 피조물'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an enemy opened right after the last letter stays open',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        await tester.enterText(find.byType(TextField), '패트리어트');
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tap(find.byKey(const ValueKey('enemy_1506_patrt')));
        // Past the pause after which the search is written to the URL.
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.byType(EnemyDetailView), findsOneWidget);
        expect(
          tester.widget<EnemyDetailView>(find.byType(EnemyDetailView)).enemyId,
          'enemy_1506_patrt',
        );

        // Back on the list the URL has the search.
        await tester.tap(
          wide ? find.byTooltip('적 정보 닫기') : find.byTooltip('뒤로').last,
        );
        await tester.pumpAndSettle();
        expect(find.byType(EnemyDetailView), findsNothing);
        expect(cards(tester), ['enemy_1506_patrt']);
        expect(
          Uri.parse(toolLocation(tester)).queryParameters['q'],
          '패트리어트',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('says so when nothing matches and offers to start over',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );

        await search(tester, '없는 적 이름');
        expect(find.text('조건에 맞는 적이 없습니다'), findsOneWidget);
        expect(find.byType(EnemyCard), findsNothing);
        expect(countText(tester), '$total종 중 0종');

        await tester.tap(find.text('검색과 필터 지우기'));
        await tester.pumpAndSettle();
        expect(countText(tester), '적 $total종');
        expect(find.byType(EnemyCard), findsWidgets);
        // Let the URL writer of the search finish.
        await tester.pump(const Duration(milliseconds: 500));
      });

      testWidgets('opens an enemy: next to the list when wide, as a page else',
          (tester) async {
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );
        expect(find.byType(EnemyDetailView), findsNothing);

        await tester.tap(find.byKey(const ValueKey('enemy_1000_gopro')));
        await tester.pumpAndSettle();

        final detail = find.byType(EnemyDetailView);
        expect(detail, findsOneWidget);
        expect(
          find.descendant(of: detail, matching: find.text('사냥개')),
          findsWidgets,
        );
        if (wide) {
          // The selection is the route and the list stays.
          expect(toolLocation(tester), enemyPath('enemy_1000_gopro'));
          expect(
            find.descendant(
              of: find.byKey(const Key('enemy-pane')),
              matching: detail,
            ),
            findsOneWidget,
          );
          final card = tester.widget<EnemyCard>(
            find.byKey(const ValueKey('enemy_1000_gopro')),
          );
          expect(card.selected, isTrue);

          await tester.tap(find.byTooltip('적 정보 닫기'));
          await tester.pumpAndSettle();
          expect(toolLocation(tester), '/tools/enemies');
          expect(find.byType(EnemyDetailView), findsNothing);

          // Opened over another page (a stage's enemy), it closes to it.
          final router = toolRouter(tester)..go('/plan');
          await tester.pumpAndSettle();
          unawaited(router.push(enemyPath('enemy_1000_gopro')));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('적 정보 닫기'));
          await tester.pumpAndSettle();
          expect(toolTopLocation(tester), '/plan');
        } else {
          // A page on top of the list: back returns to it.
          expect(find.byKey(const Key('enemy-pane')), findsNothing);
          await tester.tap(find.byTooltip('뒤로').last);
          await tester.pumpAndSettle();
          expect(find.byType(EnemyDetailView), findsNothing);
          expect(find.byType(EnemyCard), findsWidgets);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('large text keeps the cards whole', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: enemyOverrides(fixture),
        );
        final card = tester.getSize(find.byType(EnemyCard).first);
        expect(card.height, greaterThan(190));
        expect(tester.takeException(), isNull);
      });

      testWidgets('a region without data says so and offers a retry',
          (tester) async {
        var reads = 0;
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: [
            ...enemyOverrides(fixture),
            regionSnapshotOfProvider.overrideWith((ref, _) async {
              reads++;
              return reads == 1 ? null : fixture.snapshot();
            }),
          ],
        );

        expect(find.text('이 서버의 적 데이터가 없습니다'), findsOneWidget);
        expect(find.byType(EnemyCard), findsNothing);

        await tester.tap(find.byKey(const Key('enemy-no-data-retry')));
        await tester.pumpAndSettle();
        expect(reads, 2);
        expect(find.byType(EnemyCard), findsWidgets);
      });

      testWidgets('a failed load shows the failure with a retry',
          (tester) async {
        var reads = 0;
        await pumpTool(
          tester,
          tool: enemiesTool,
          size: size,
          overrides: [
            ...enemyOverrides(fixture),
            regionSnapshotOfProvider.overrideWith((ref, _) async {
              reads++;
              if (reads == 1) {
                throw StateError('broken snapshot');
              }
              return fixture.snapshot();
            }),
          ],
        );

        expect(find.text('불러오지 못했습니다'), findsOneWidget);
        await tester.tap(find.text('다시 시도'));
        await tester.pumpAndSettle();
        expect(find.byType(EnemyCard), findsWidgets);
      });
    });
  }

  testWidgets('the filter column shows that it goes on below the window',
      (tester) async {
    await pumpTool(
      tester,
      tool: enemiesTool,
      overrides: enemyOverrides(fixture),
    );

    final bar = tester.widget<Scrollbar>(
      find.byKey(const Key('enemy-filter-scrollbar')),
    );
    expect(bar.thumbVisibility, isTrue);
    expect(bar.controller!.position.maxScrollExtent, greaterThan(0));
    // The desktop's own scrollbar is not drawn on top of it.
    expect(
      find.descendant(
        of: find.byKey(const Key('enemy-filter-scrollbar')),
        matching: find.byType(Scrollbar),
      ),
      findsNothing,
    );
  });

  testWidgets('the list comes back as it was left', (tester) async {
    await pumpTool(
      tester,
      tool: enemiesTool,
      size: const Size(390, 844),
      overrides: enemyOverrides(fixture),
    );
    await search(tester, '원석충');
    expect(cards(tester), ['enemy_1007_slime']);

    await tester.tap(find.byKey(const ValueKey('enemy_1007_slime')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('뒤로').last);
    await tester.pumpAndSettle();

    expect(searchText(tester), '원석충');
    expect(cards(tester), ['enemy_1007_slime']);
  });
}
