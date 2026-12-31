import 'dart:async';

import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operators_filters.dart';
import 'package:arknight_nexus/features/operators/operators_list_controller.dart';
import 'package:arknight_nexus/features/operators/operators_list_view.dart';
import 'package:arknight_nexus/features/operators/operators_screen.dart';
import 'package:arknight_nexus/features/shared/operator_favorites.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/text_fit.dart';
import 'operators_app_support.dart';

const _amiya = 'char_002_amiya';
const _guard = 'char_1001_amiya2';
const _medic = 'char_1037_amiya3';
const _shalem = 'char_512_aprot';

Finder get _field => find.descendant(
      of: find.byType(OperatorsSearchField),
      matching: find.byType(TextField),
    );

final _marked = find.byKey(const Key('operators-suggestion-marked'));

String _markedText(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: _marked, matching: find.byType(Text)))
    .map((text) => text.data)
    .join(' | ');

/// Waits for the pack until the test lets it go.
class _SlowPacks extends FakePackService {
  final gate = Completer<void>();

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    await gate.future;
    return super.load(region, spec, shard: shard);
  }
}

void main() {
  for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
    group(name, () {
      testWidgets('the operator says that there are other classes',
          (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpOperatorsApp(tester, size: size);
        await tester.ensureVisible(operatorTile(_amiya));
        final tile = operatorTile(_amiya);
        expect(
          find.descendant(of: tile, matching: find.text('캐스터 외 2')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.byKey(const Key('operator-tile-forms')),
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('아미야, ★★★★★, 캐스터, 다른 직군: 가드, 메딕')),
          findsOneWidget,
        );
        expect(operatorTile(_guard), findsNothing);
        expectTextsWhole(tester, tile);
        semantics.dispose();
      });

      testWidgets('a search lists the forms, a star marks the operator',
          (tester) async {
        final container = await pumpOperatorsApp(tester, size: size);
        await tester.enterText(_field, '아미야');
        await tester.pumpAndSettle();
        for (final (id, label) in [(_guard, '가드'), (_medic, '메딕')]) {
          expect(operatorTile(id), findsOneWidget);
          // In the corner and on the last line.
          expect(
            find.descendant(of: operatorTile(id), matching: find.text(label)),
            findsNWidgets(2),
          );
        }
        final count = tester.widget<Text>(
          find.byKey(const Key('operators-count')).first,
        );
        expect(count.data, startsWith('1명'));

        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pumpAndSettle();
        await tester
            .tap(find.byKey(const ValueKey('operator-favorite-$_guard')));
        await tester.pumpAndSettle();
        expect(
          container.read(operatorFavoritesProvider).value,
          {_amiya},
        );
        expect(
          tester
              .widgetList<OperatorTile>(find.byType(OperatorTile))
              .map((tile) => tile.favorite),
          [true, true, true],
        );
        await tester.tap(operatorTile(_guard));
        await tester.pumpAndSettle();
        expect(topLocation(container), '/operators/$_guard');
        expect(tester.takeException(), isNull);
      });

      testWidgets('the switch lists the operators nobody can obtain',
          (tester) async {
        final container = await pumpOperatorsApp(tester, size: size);
        expect(find.byType(ReserveStrip), findsNothing);
        final toggle = find.byKey(const Key('operators-filter-reserve'));
        await tester.scrollUntilVisible(
          toggle,
          200,
          scrollable: size == pcSize
              ? find
                  .descendant(
                    of: find.byType(OperatorsFilterSidebar),
                    matching: find.byType(Scrollable),
                  )
                  .first
              : find
                  .descendant(
                    of: find.byType(OperatorsFilterChipRow),
                    matching: find.byType(Scrollable),
                  )
                  .first,
        );
        await tester.tap(toggle);
        await tester.pumpAndSettle();

        final strip = find.byType(ReserveStrip);
        expect(strip, findsOneWidget);
        expect(
          find.descendant(of: strip, matching: find.text('획득 불가 3명')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: operatorTile(_shalem),
            matching: find.text('★5 · 디펜더'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: strip,
            matching: find.byType(OperatorFavoriteStar),
          ),
          findsNothing,
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('operators-count')).first)
              .data,
          startsWith('14명'),
        );
        expectTextsWhole(tester, operatorTile(_shalem));
        await tester.tap(operatorTile(_shalem));
        await tester.pumpAndSettle();
        expect(topLocation(container), '/operators/$_shalem');
        expect(tester.takeException(), isNull);
      });

      for (final scale in [1.4, 2.0]) {
        testWidgets('the tiles grow with the text size $scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          // Other tiles of the list have one size for every text size.
          final onError = FlutterError.onError;
          FlutterError.onError = (_) {};
          await pumpOperatorsApp(
            tester,
            size: size,
            location: '/operators?reserve=1',
          );
          FlutterError.onError = onError;
          final tile = operatorTile(_shalem);
          final column = tester.renderObject<RenderBox>(
            find.descendant(of: tile, matching: find.byType(Column)),
          );
          final detail =
              find.descendant(of: tile, matching: find.textContaining('★'));
          final bottom =
              tester.getBottomLeft(detail).dy - tester.getTopLeft(tile).dy;
          expect(bottom, lessThanOrEqualTo(column.size.height));
          expect(column.toStringShallow(), isNot(contains('OVERFLOWING')));
          expect(tester.getSize(detail).height, greaterThan(16));
        });
      }

      testWidgets('a pack on its way or missing is said in the group',
          (tester) async {
        final packs = _SlowPacks();
        await pumpOperatorsApp(
          tester,
          size: size,
          location: '/operators?reserve=1',
          settle: false,
          packs: packs
            ..fail(
              RegionCode.kr,
              operatorFormsPack.id,
              PackUnavailableReason.network,
            ),
        );
        expect(find.byType(ReserveStrip), findsOneWidget);
        expect(find.byKey(const Key('operators-reserve-retry')), findsNothing);
        packs.gate.complete();
        await tester.pumpAndSettle();
        expect(find.text('획득 불가 오퍼레이터를 불러오지 못했습니다.'), findsOneWidget);
        expect(find.byType(OperatorTile), findsWidgets);
        await tester.tap(find.byKey(const Key('operators-reserve-retry')));
        await tester.pumpAndSettle();
        expect(
          packs.loads.where((load) => load.contains('operator_forms')).length,
          2,
        );
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a match among them alone still says that no operator matches',
      (tester) async {
    await pumpOperatorsApp(
      tester,
      size: phoneSize,
      location: '/operators?reserve=1&q=${Uri.encodeQueryComponent('샬렘')}',
    );
    expect(operatorTile(_shalem), findsOneWidget);
    expect(find.text('조건에 맞는 오퍼레이터가 없습니다.'), findsOneWidget);
  });

  group('keys in the suggestions', () {
    Future<void> key(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    testWidgets('mark a line, Enter opens it', (tester) async {
      final container = await pumpOperatorsApp(tester, size: pcSize);
      await tester.enterText(_field, '아미야');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operators-suggestions')), findsOneWidget);
      expect(_marked, findsNothing);
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(_markedText(tester), contains('캐스터'));
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(_markedText(tester), contains('가드'));
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(_markedText(tester), contains('캐스터'));
      await key(tester, LogicalKeyboardKey.arrowUp);
      expect(_marked, findsNothing);
      await key(tester, LogicalKeyboardKey.pageDown);
      expect(_marked, findsOneWidget);
      await key(tester, LogicalKeyboardKey.pageUp);
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.enter);
      expect(topLocation(container), '/operators/$_guard');
      expect(find.byKey(const Key('operators-suggestions')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Enter without a mark keeps the text as the search',
        (tester) async {
      final container = await pumpOperatorsApp(tester, size: pcSize);
      await tester.enterText(_field, '아미야');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.enter);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(topLocation(container), '/operators');
      expect(find.byKey(const Key('operators-suggestions')), findsNothing);
      expect(
        container.read(operatorsListControllerProvider).filters.query,
        '아미야',
      );
    });

    testWidgets('a marked filter line becomes the filter', (tester) async {
      final container = await pumpOperatorsApp(tester, size: pcSize);
      await tester.enterText(_field, '스나이퍼');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.enter);
      final filters = container.read(operatorsListControllerProvider).filters;
      expect(filters.of(OperatorFilterDimension.profession), {'Sniper'});
      expect(filters.query, isEmpty);
    });

    testWidgets('Escape closes the lines, an arrow opens them again',
        (tester) async {
      await pumpOperatorsApp(tester, size: pcSize);
      await tester.enterText(_field, '아미야');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.arrowDown);
      await key(tester, LogicalKeyboardKey.escape);
      expect(find.byKey(const Key('operators-suggestions')), findsNothing);
      expect(tester.widget<TextField>(_field).controller!.text, '아미야');
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(find.byKey(const Key('operators-suggestions')), findsOneWidget);
      expect(_markedText(tester), contains('캐스터'));
      await key(tester, LogicalKeyboardKey.escape);
      await key(tester, LogicalKeyboardKey.escape);
      expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('typing on takes the mark away; composing keeps the keys',
        (tester) async {
      await pumpOperatorsApp(tester, size: pcSize);
      await tester.enterText(_field, '아미');
      await tester.pumpAndSettle();
      await key(tester, LogicalKeyboardKey.arrowDown);
      expect(_marked, findsOneWidget);
      await tester.enterText(_field, '아미야');
      await tester.pumpAndSettle();
      expect(_marked, findsNothing);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '아미',
          selection: TextSelection.collapsed(offset: 2),
          composing: TextRange(start: 1, end: 2),
        ),
      );
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(_field);
      final result = field.focusNode!.onKeyEvent!(
        field.focusNode!,
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.arrowDown,
          logicalKey: LogicalKeyboardKey.arrowDown,
          timeStamp: Duration.zero,
        ),
      );
      expect(result, KeyEventResult.ignored);
    });
  });

  group('address on the web', () {
    final web = [operatorsAddressFollowsProvider.overrideWithValue(true)];
    Future<void> settle(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
    }

    for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
      testWidgets('$name: follows the list and reads back', (tester) async {
        final container = await pumpOperatorsApp(
          tester,
          size: size,
          overrides: web,
        );
        final list = container.read(operatorsListControllerProvider);
        await tester.enterText(_field, '기절');
        await tester.pump(const Duration(milliseconds: 100));
        expect('${shownAddress(container)}', '/operators');
        await settle(tester);
        expect(shownAddress(container).queryParameters, {'q': '기절'});

        list
          ..toggleFilterValue(OperatorFilterDimension.profession, 'Sniper')
          ..toggleReserve()
          ..setSort(OperatorSort.maxAtk)
          ..toggleSortDirection();
        await settle(tester);
        expect(shownAddress(container).queryParameters, {
          'q': '기절',
          'class': 'Sniper',
          'reserve': '1',
          'sort': 'maxAtk',
          'dir': 'asc',
        });
        // Nothing to go back to: each address took the place of the last.
        expect(container.read(routerProvider).canPop(), isFalse);

        final again = await pumpOperatorsApp(
          tester,
          size: size,
          location: '${shownAddress(container)}',
          overrides: web,
        );
        final read = again.read(operatorsListControllerProvider);
        expect(read.link.location, list.link.location);
        expect(read.filters.query, '기절');

        read
          ..clearFilters()
          ..setQuery('')
          ..setSort(OperatorSort.release);
        await settle(tester);
        expect('${shownAddress(again)}', '/operators');
        expect(read.filters.query, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('an unknown value goes from the address too', (tester) async {
      final container = await pumpOperatorsApp(
        tester,
        size: pcSize,
        location: '/operators?class=Wizard&class=medic&planet=x',
        overrides: web,
      );
      await settle(tester);
      expect('${shownAddress(container)}', '/operators?class=Medic');
    });

    testWidgets('phone: an operator opened meanwhile stays open',
        (tester) async {
      final container = await pumpOperatorsApp(
        tester,
        size: phoneSize,
        overrides: web,
      );
      container
          .read(operatorsListControllerProvider)
          .toggleFilterValue(OperatorFilterDimension.rarity, '5');
      await tester.pump();
      await tester.tap(operatorTile(_amiya));
      await settle(tester);
      expect(topLocation(container), '/operators/$_amiya');
      container.read(routerProvider).pop();
      await settle(tester);
      expect('${shownAddress(container)}', '/operators?rarity=5');
      expect(operatorTile(_amiya), findsOneWidget);
    });

    testWidgets('PC: closing the pane leads back to the filtered list',
        (tester) async {
      final container = await pumpOperatorsApp(
        tester,
        size: pcSize,
        location: '/operators?class=Caster',
        overrides: web,
      );
      await tester.tap(operatorTile(_amiya));
      await settle(tester);
      expect(shownAddress(container).path, '/operators/$_amiya');
      await tester.tap(find.byTooltip('닫기').last);
      await settle(tester);
      expect('${shownAddress(container)}', '/operators?class=Caster');
    });

    testWidgets('elsewhere the address stays', (tester) async {
      final container = await pumpOperatorsApp(
        tester,
        size: pcSize,
        data: const UserData(),
      );
      container.read(operatorsListControllerProvider).toggleFavoritesOnly();
      await settle(tester);
      expect('${shownAddress(container)}', '/operators');
    });
  });
}
