import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/enemies/enemies_tool.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/search/search_palette.dart';
import 'package:arknight_nexus/features/search/search_rows.dart';
import 'package:arknight_nexus/features/search/sources/search_source.dart';
import 'package:arknight_nexus/features/search/sources/search_sources.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import 'search_test_support.dart';

const _kr = NexusI18n(RegionCode.kr);
const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

final _field = find.byKey(const Key('search-field'));

/// Pumps a page with the fixture's data and opens the palette over it.
Future<HomeMemoryUserDataRepository> _open(
  WidgetTester tester, {
  Size size = _desktop,
  String query = '',
  UserData userData = const UserData(),
  List<Override> overrides = const [],
  RegionSnapshot? snapshot,
  bool settle = true,
}) async {
  final repository = HomeMemoryUserDataRepository(userData);
  await pumpTool(
    tester,
    tool: fakeTool(enemiesTool.id),
    otherTools: [fakeTool('x')],
    location: '/tools/x',
    size: size,
    overrides: [
      userDataServiceProvider.overrideWithValue(UserDataService(repository)),
      ...searchOverrides(snapshot: snapshot),
      ...overrides,
    ],
  );
  unawaited(openSearch(tester.element(find.text('tool:x')), query: query));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await pumpToolFrames(tester);
  }
  return repository;
}

/// Types [text] and lets the search run.
Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(of: _field, matching: find.byType(EditableText)),
    text,
  );
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

/// The headings on screen.
List<String> _groups(WidgetTester tester) => [
      for (final header in tester.widgetList<SearchGroupHeader>(
        find.byType(SearchGroupHeader),
      ))
        header.title,
    ];

/// The key of the marked row; null without a mark.
String? _marked(WidgetTester tester) {
  for (final element in find
      .byWidgetPredicate(
        (widget) =>
            widget is SearchHitRow && widget.marked ||
            widget is SearchMoreRow && widget.marked,
      )
      .evaluate()) {
    return (element.widget.key! as ValueKey<String>).value;
  }
  return null;
}

/// Expects a marked row that lies fully inside the list.
void _expectMarkInView(WidgetTester tester, String key, {String? reason}) {
  expect(_marked(tester), 'search-$key', reason: reason);
  final list = tester.getRect(find.byKey(const Key('search-list')));
  final row = tester.getRect(find.byKey(Key('search-$key')));
  expect(row.top, greaterThanOrEqualTo(list.top - 0.01), reason: reason);
  expect(row.bottom, lessThanOrEqualTo(list.bottom + 0.01), reason: reason);
}

void main() {
  testWidgets('a long group title gives way only when it has to',
      (tester) async {
    const title = '홀로그램 매트릭스 · 위기 협약';
    Future<void> pump(double width) => tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: width,
                child: const Material(
                  child: SearchGroupHeader(
                    title: title,
                    count: 12,
                    action: SizedBox(width: 60, height: 20),
                  ),
                ),
              ),
            ),
          ),
        );
    await pump(600);
    final whole = tester.getSize(find.text(title)).width;
    // The padding, the count with its gap and the action.
    final room = 16 + 6 + tester.getSize(find.text('12')).width + 60;
    await pump(whole + room);
    expect(tester.getSize(find.text(title)).width, whole);
    await pump(whole + room - 40);
    expect(tester.getSize(find.text(title)).width, closeTo(whole - 40, 0.01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('closes when the location changes under it', (tester) async {
    await _open(tester);
    expect(_field, findsOneWidget);

    toolRouter(tester).go('/tools/${enemiesTool.id}');
    await tester.pumpAndSettle();

    expect(_field, findsNothing);
    expect(toolLocation(tester), '/tools/${enemiesTool.id}');
  });

  for (final (name, size) in searchTestSizes) {
    group(name, () {
      testWidgets('opens on the tools and pages, without the region data', (
        tester,
      ) async {
        var reads = 0;
        await _open(
          tester,
          size: size,
          overrides: [
            regionSnapshotOfProvider.overrideWith((ref, _) async {
              reads++;
              return null;
            }),
          ],
        );

        expect(tester.takeException(), isNull);
        expect(_field, findsOneWidget);
        expect(find.text(_kr.t('search.hint')), findsOneWidget);
        expect(_groups(tester), [
          _kr.t('search.group.tools'),
          _kr.t('search.group.actions'),
        ]);
        expect(shownHits(tester).take(3), [
          'tools-enemies',
          'tools-x',
          'actions-sync',
        ]);
        expect(_marked(tester), isNull);
        expect(reads, 0);
      });

      testWidgets('groups the hits by type', (tester) async {
        await _open(tester, size: size);
        await _type(tester, '실버애쉬');

        expect(tester.takeException(), isNull);
        expect(shownHits(tester), [
          'operators-char_172_svrash',
          'operators-char_1045_svash2',
          'items-p_char_172_svrash',
        ]);
        expect(_groups(tester), [
          _kr.t('search.group.operators'),
          _kr.t('search.group.items'),
        ]);
      });

      testWidgets('a hit opens over the current page', (tester) async {
        await _open(tester, size: size);
        await _type(tester, '텍사스');
        await tester.tap(
          find.byKey(const Key('search-hit-operators-char_102_texas')),
        );
        await pumpToolFrames(tester);

        expect(_field, findsNothing);
        expect(toolTopLocation(tester), '/operators/char_102_texas');
        await tester.binding.handlePopRoute();
        await pumpToolFrames(tester);
        expect(toolTopLocation(tester), '/tools/x');
      });

      testWidgets('says when nothing matches', (tester) async {
        await _open(tester, size: size);
        await _type(tester, 'zzzz');

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('search-none')), findsOneWidget);
        expect(find.textContaining('zzzz'), findsWidgets);
        expect(shownHits(tester), isEmpty);
      });

      testWidgets('long names and badges do not overflow', (tester) async {
        await _open(
          tester,
          size: size,
          overrides: [
            searchSourcesProvider.overrideWithValue(
              const [
                _FixedSource([
                  SearchHit(
                    sourceId: 'fixed',
                    id: 'long',
                    code: 'VEC-SP01',
                    title: 'A name that is much too long for the row it is in',
                    subtitle: 'And a second line that is not any shorter than '
                        'the first one, whatever the window is',
                    label: '긴급 보급',
                    unreleasedSource: 'cn',
                  ),
                ]),
              ],
            ),
          ],
        );
        await _type(tester, 'name');
        expect(tester.takeException(), isNull);
        expect(shownHits(tester), ['fixed-long']);
      });
    });
  }

  group('typing', () {
    testWidgets('searches once it pauses', (tester) async {
      await _open(tester);
      final text =
          find.descendant(of: _field, matching: find.byType(EditableText));
      await tester.enterText(text, '텍');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(text, '텍사스');
      await tester.pump(const Duration(milliseconds: 100));
      expect(shownHits(tester), isNot(contains('operators-char_102_texas')));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(shownHits(tester).first, 'operators-char_102_texas');
    });

    testWidgets('a query given to openSearch is searched at once', (
      tester,
    ) async {
      await _open(tester, query: ' 텍사스 ');
      expect(shownHits(tester).first, 'operators-char_102_texas');
    });

    testWidgets('a whole code puts its group first', (tester) async {
      await _open(tester);
      // The enemy's name is the needle; the operator only contains it.
      await _type(tester, 'w');
      expect(shownHits(tester).first, 'enemies-enemy_1504_cqbw');
      await _type(tester, 'TN-1');
      expect(shownHits(tester).first, 'stages-act6bossrush_01');
    });

    testWidgets('clearing the field brings the start back', (tester) async {
      await _open(tester);
      await _type(tester, '텍사스');
      await _type(tester, '');
      expect(shownHits(tester).first, 'tools-enemies');
    });
  });

  group('show more', () {
    final many = [
      for (var n = 0; n < 30; n++)
        SearchHit(sourceId: 'fixed', id: '$n', title: 'Hit $n'),
    ];

    testWidgets('a group shows eight hits, then all of them', (tester) async {
      await _open(
        tester,
        overrides: [
          searchSourcesProvider.overrideWithValue([_FixedSource(many)]),
        ],
      );
      await _type(tester, 'hit');
      expect(shownHits(tester), hasLength(8));
      expect(find.text(_kr.t('search.more', {'count': 22})), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('search-more-fixed')),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-more-fixed')), findsNothing);
      expect(shownHits(tester).length, greaterThan(8));
      // The click does not take the focus from the field.
      expect(
        tester
            .state<EditableTextState>(
              find.descendant(of: _field, matching: find.byType(EditableText)),
            )
            .widget
            .focusNode
            .hasFocus,
        isTrue,
      );

      // Another search folds the group again.
      await _type(tester, 'hit 1');
      expect(shownHits(tester), hasLength(8));
    });

    testWidgets('Enter on it marks the first new hit and arrows go on', (
      tester,
    ) async {
      await _open(
        tester,
        overrides: [
          searchSourcesProvider.overrideWithValue([_FixedSource(many)]),
        ],
      );
      await _type(tester, 'hit');
      for (var n = 0; n < 8; n++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(_marked(tester), 'search-more-fixed');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-fixed-8');
      // The mark stays in view all the way down.
      for (var n = 0; n < 40; n++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(_marked(tester), 'search-hit-fixed-29');
      final list = tester.getRect(find.byKey(const Key('search-list')));
      final last = tester.getRect(
        find.byKey(const Key('search-hit-fixed-29')),
      );
      expect(last.bottom, lessThanOrEqualTo(list.bottom));
      expect(last.top, greaterThanOrEqualTo(list.top));
      await tester.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-fixed-21');
    });
  });

  group('the mark stays in view', () {
    List<SearchHit> many(String source, int count) => [
          for (var n = 0; n < count; n++)
            SearchHit(sourceId: source, id: '$n', title: 'Hit $n'),
        ];
    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    for (final (name, size, textScale) in [
      ('390x844', _phone, 1.0),
      ('1440x900', _desktop, 1.0),
      ('1280x640', const Size(1280, 640), 1.0),
      ('1440x900 with large text', _desktop, 2.0),
    ]) {
      testWidgets('Page Down and Page Up over several groups, $name', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(
          tester,
          size: size,
          overrides: [
            searchSourcesProvider.overrideWithValue([
              for (final id in ['a', 'b', 'c', 'd'])
                _FixedSource(many(id, 30), id: id),
            ]),
          ],
        );
        await _type(tester, 'hit');
        // On phones nothing is marked before the first key.
        await press(tester, LogicalKeyboardKey.arrowDown);
        await press(tester, LogicalKeyboardKey.arrowUp);

        final keys = [
          for (final id in ['a', 'b', 'c', 'd']) ...[
            for (var n = 0; n < searchGroupLimit; n++) 'hit-$id-$n',
            'more-$id',
          ],
        ];
        var at = 0;
        _expectMarkInView(tester, keys[at]);
        for (var n = 0; n < 6; n++) {
          await press(tester, LogicalKeyboardKey.pageDown);
          at = (at + searchGroupLimit).clamp(0, keys.length - 1);
          _expectMarkInView(tester, keys[at], reason: 'down $n');
        }
        expect(at, keys.length - 1);
        for (var n = 0; n < 6; n++) {
          await press(tester, LogicalKeyboardKey.pageUp);
          at = (at - searchGroupLimit).clamp(0, keys.length - 1);
          _expectMarkInView(tester, keys[at], reason: 'up $n');
        }
        // Back at the top the first heading shows as well.
        expect(at, 0);
        expect(find.text('fixed.title').hitTestable(), findsWidgets);
      });
    }

    testWidgets('an arrow key after scrolling by hand', (tester) async {
      await _open(
        tester,
        overrides: [
          searchSourcesProvider.overrideWithValue([
            _FixedSource(many('fixed', 200)),
          ]),
        ],
      );
      await _type(tester, 'hit');
      await tester.tap(find.byKey(const Key('search-more-fixed')));
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const Key('search-list')),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      for (final offset in [880.0, 6000.0]) {
        position.jumpTo(offset);
        await tester.pumpAndSettle();
        expect(_marked(tester), isNull);
        await press(tester, LogicalKeyboardKey.arrowDown);
        _expectMarkInView(
          tester,
          offset == 880 ? 'hit-fixed-1' : 'hit-fixed-2',
        );
      }

      // And down again to a mark far below.
      for (var n = 0; n < 15; n++) {
        await press(tester, LogicalKeyboardKey.pageDown);
        _expectMarkInView(tester, 'hit-fixed-${2 + 8 * (n + 1)}');
      }
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(_marked(tester), isNull);
      await press(tester, LogicalKeyboardKey.arrowUp);
      _expectMarkInView(tester, 'hit-fixed-121');
    });
  });

  group('keyboard', () {
    testWidgets('Enter opens the best hit, arrows pick another', (
      tester,
    ) async {
      await _open(tester);
      await _type(tester, '실버애쉬');
      expect(_marked(tester), 'search-hit-operators-char_172_svrash');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-operators-char_1045_svash2');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpToolFrames(tester);

      expect(_field, findsNothing);
      expect(toolTopLocation(tester), '/operators/char_1045_svash2');
      expect(toolLocation(tester), '/tools/x');
    });

    testWidgets('Enter before the pause opens what was typed', (
      tester,
    ) async {
      await _open(tester);
      await _type(tester, '텍사스');
      await tester.enterText(
        find.descendant(of: _field, matching: find.byType(EditableText)),
        '첸',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpToolFrames(tester);
      expect(toolTopLocation(tester), '/operators/char_010_chen');
    });

    testWidgets('with nothing typed Enter does nothing until a row is marked', (
      tester,
    ) async {
      await _open(tester);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(_field, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-tools-enemies');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-tools-enemies');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpToolFrames(tester);
      expect(toolLocation(tester), '/tools/enemies');
    });

    testWidgets('on phones the search key leaves the hits on screen', (
      tester,
    ) async {
      await _open(tester, size: _phone);
      await _type(tester, '텍사스');
      expect(_marked(tester), isNull);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(shownHits(tester), hasLength(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(_marked(tester), 'search-hit-operators-char_102_texas');
    });
  });

  group('opening', () {
    testWidgets('tools and pages replace the page like the rail', (
      tester,
    ) async {
      await _open(tester);
      await _type(tester, '아이템');
      await tester.tap(find.byKey(const Key('search-hit-actions-items')));
      await pumpToolFrames(tester);
      expect(toolLocation(tester), '/items');
      expect(toolRouter(tester).canPop(), isFalse);
    });

    testWidgets('the ids of Challenge Mode stages survive the address', (
      tester,
    ) async {
      await _open(tester);
      await _type(tester, '폭군');
      await tester.tap(
        find.byKey(const Key('search-hit-stages-main_01-07#f#')),
      );
      await pumpToolFrames(tester);
      expect(
        Uri.decodeComponent(toolTopLocation(tester)),
        '/stages/main_01-07#f#',
      );
    });

    testWidgets('the sync runs and says so', (tester) async {
      final sync = HomeFakeRegionSyncService();
      await _open(
        tester,
        overrides: [regionSyncServiceProvider.overrideWithValue(sync)],
      );
      await tester.tap(find.byKey(const Key('search-hit-actions-sync')));
      await pumpToolFrames(tester);
      expect(sync.syncCalls, 1);
      expect(find.text(_kr.t('home.messages.syncCompleted')), findsOneWidget);
      expect(toolLocation(tester), '/tools/x');
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('a failed sync shows its error', (tester) async {
      final sync = HomeFakeRegionSyncService()..failSync = true;
      await _open(
        tester,
        overrides: [regionSyncServiceProvider.overrideWithValue(sync)],
      );
      await tester.tap(find.byKey(const Key('search-hit-actions-sync')));
      await pumpToolFrames(tester);
      expect(find.textContaining('sync exploded'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('a second call while it is open does nothing', (tester) async {
      await _open(tester);
      unawaited(openSearch(tester.element(find.text('tool:x'))));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPalette), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPalette), findsNothing);
      unawaited(openSearch(tester.element(find.text('tool:x'))));
      await tester.pumpAndSettle();
      expect(find.byType(SearchPalette), findsOneWidget);
    });
  });

  group('recent searches', () {
    testWidgets('an opened hit is stored and offered next time', (
      tester,
    ) async {
      final repository = await _open(tester);
      await _type(tester, '텍사스');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpToolFrames(tester);
      final stored = repository.data.toolState['search']!['recent']! as List;
      expect((stored.single as Map)['id'], 'char_102_texas');

      unawaited(openSearch(tester.element(find.byType(Navigator).first)));
      await pumpToolFrames(tester);
      expect(find.text(_kr.t('search.recent')), findsOneWidget);
      expect(
        shownHits(tester, group: 'recent'),
        ['operators-char_102_texas'],
      );

      await tester.tap(find.byKey(const Key('search-clear-recent')));
      await pumpToolFrames(tester);
      expect(find.text(_kr.t('search.recent')), findsNothing);
      expect(repository.data.toolState, isEmpty);
    });

    testWidgets('typing alone stores nothing', (tester) async {
      final repository = await _open(tester);
      await _type(tester, '텍사스');
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(_field, findsNothing);
      expect(repository.data.toolState, isEmpty);
    });
  });

  group('region data', () {
    testWidgets('says that it loads, then shows the hits', (tester) async {
      final gate = Completer<RegionSnapshot?>();
      await _open(
        tester,
        overrides: [
          regionSnapshotOfProvider.overrideWith((ref, _) => gate.future),
        ],
      );
      await tester.enterText(
        find.descendant(of: _field, matching: find.byType(EditableText)),
        '실버애쉬',
      );
      await pumpToolFrames(tester);
      // Operators do not wait for the snapshot.
      expect(shownHits(tester), [
        'operators-char_172_svrash',
        'operators-char_1045_svash2',
      ]);
      expect(find.byKey(const Key('search-loading')), findsOneWidget);

      gate.complete(searchFixture());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-loading')), findsNothing);
      expect(shownHits(tester), contains('items-p_char_172_svrash'));
    });

    testWidgets('without data offers the sync; tools are still found', (
      tester,
    ) async {
      final sync = HomeFakeRegionSyncService();
      await _open(
        tester,
        overrides: [
          regionSnapshotOfProvider.overrideWith((ref, _) async => null),
          operatorServiceProvider.overrideWithValue(HomeFakeOperatorService()),
          regionSyncServiceProvider.overrideWithValue(sync),
        ],
      );
      await _type(tester, '설정');
      expect(shownHits(tester), ['actions-settings']);
      expect(find.byKey(const Key('search-no-data')), findsOneWidget);
      await tester.tap(find.byKey(const Key('search-no-data-sync')));
      await tester.pumpAndSettle();
      expect(sync.syncCalls, 1);
    });

    testWidgets('a source that fails leaves the others usable', (tester) async {
      await _open(
        tester,
        overrides: [
          searchSourcesProvider.overrideWithValue(const [
            _FailingSource(),
            _FixedSource([
              SearchHit(sourceId: 'fixed', id: 'a', title: 'Hit a'),
            ]),
          ]),
        ],
      );
      await _type(tester, 'hit');
      expect(shownHits(tester), ['fixed-a']);
      expect(find.byKey(const Key('search-failed')), findsOneWidget);
    });

    testWidgets('what failed to load can be loaded again', (tester) async {
      var loads = 0;
      final names = FutureProvider<List<String>>((ref) async {
        if (++loads == 1) {
          throw const NetworkFailure('offline');
        }
        return ['Hit b'];
      });
      await _open(
        tester,
        overrides: [
          searchSourcesProvider.overrideWithValue([_LoadingSource(names)]),
        ],
      );
      expect(loads, 0);
      await _type(tester, 'hit');
      expect(shownHits(tester), isEmpty);
      // Another word asks nothing anew.
      await _type(tester, 'hit b');
      expect(loads, 1);
      await tester.tap(find.byKey(const Key('search-retry')));
      await tester.pumpAndSettle();
      expect(loads, 2);
      expect(shownHits(tester), ['loading-Hit b']);
      expect(find.byKey(const Key('search-failed')), findsNothing);
    });
  });
}

/// Finds [hits] for every word.
class _FixedSource extends SearchSource {
  const _FixedSource(this.hits, {this.id = 'fixed'});

  final List<SearchHit> hits;

  @override
  final String id;

  @override
  String get titleKey => 'fixed.title';

  @override
  IconData get icon => Icons.circle_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async =>
      needle.isEmpty ? const [] : hits;

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async => null;

  @override
  String locationOf(String hitId) => '/tools';
}

class _FailingSource extends SearchSource {
  const _FailingSource();

  @override
  String get id => 'failing';

  @override
  String get titleKey => 'failing.title';

  @override
  IconData get icon => Icons.circle_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async =>
      throw const InvalidInputFailure('test');

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async => null;

  @override
  String locationOf(String hitId) => '/tools';
}

/// Finds the names a provider loads.
class _LoadingSource extends SearchSource {
  const _LoadingSource(this.names);

  final FutureProvider<List<String>> names;

  @override
  String get id => 'loading';

  @override
  String get titleKey => 'loading.title';

  @override
  IconData get icon => Icons.circle_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [names];

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async => [
        if (needle.isNotEmpty)
          for (final name in await ref.watch(names.future))
            SearchHit(sourceId: id, id: name, title: name),
      ];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async => null;

  @override
  String locationOf(String hitId) => '/tools';
}
