import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/operator_picker.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

const _operators = [
  // An unreleased one comes first in the snapshot and last in the picker.
  OperatorSummary(
    id: 'char_9',
    name: '初旬',
    rarity: 6,
    profession: 'Medic',
    branch: '행의',
    thumbnailHue: 0,
    unreleasedSource: 'cn',
  ),
  OperatorSummary(
    id: 'char_1',
    name: '위셔델',
    rarity: 6,
    profession: 'Sniper',
    branch: '투척수',
    thumbnailHue: 0,
    codename: "Wis'adel",
  ),
  OperatorSummary(
    id: 'char_2',
    name: '켈시',
    rarity: 6,
    profession: 'Medic',
    branch: '군의관',
    thumbnailHue: 0,
    codename: "Kal'tsit",
  ),
  OperatorSummary(
    id: 'char_3',
    name: '텍사스',
    rarity: 5,
    profession: 'Vanguard',
    branch: '선봉장',
    thumbnailHue: 0,
    codename: 'Texas',
  ),
  OperatorSummary(
    id: 'char_4',
    name: '샤프',
    rarity: 1,
    profession: 'Sniper',
    branch: '명사수',
    thumbnailHue: 0,
  ),
];

class _FakeOperatorService implements OperatorService {
  _FakeOperatorService(this.load);

  Future<List<OperatorSummary>> Function() load;
  int calls = 0;

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) {
    calls++;
    return load();
  }

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

/// What the picker completed with.
class _Result {
  bool closed = false;
  Object? value;
}

/// Opens a picker over a page of [size]; [multi] picks several.
Future<_Result> _open(
  WidgetTester tester, {
  required Size size,
  bool multi = false,
  List<String> selected = const [],
  int? max,
  Set<String> disabled = const {},
  bool Function(OperatorSummary operator)? where,
  List<OperatorSummary> operators = _operators,
  OperatorService? service,
  Set<String>? owned,
  bool includeUnreleased = true,
  Map<String, OperatorSearchNames> names = const {},
  RegionCode region = RegionCode.kr,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final result = _Result();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        regionProvider.overrideWith((ref) => region),
        operatorServiceProvider.overrideWithValue(
          service ?? _FakeOperatorService(() async => operators),
        ),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        includeUnreleasedProvider.overrideWithValue(includeUnreleased),
        operatorSearchNamesOfProvider.overrideWith((ref, _) async => names),
        accountProfileProvider.overrideWith(
          (ref) async => owned == null
              ? null
              : AccountProfile(
                  region: 'kr',
                  uid: '1',
                  nickName: 'Doctor',
                  nickNumber: '0001',
                  level: 120,
                  syncedAt: DateTime(2026),
                  operators: [
                    for (final id in owned)
                      AccountOperator(operatorId: id, elite: 2, level: 60),
                  ],
                ),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result.value = multi
                    ? await showOperatorMultiPicker(
                        context,
                        title: 'Pick some',
                        selected: selected,
                        max: max,
                        where: where,
                      )
                    : await showOperatorPicker(
                        context,
                        title: 'Pick one',
                        disabled: disabled,
                        where: where,
                      );
                result.closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return result;
}

Finder _key(String name) => find.byKey(ValueKey('operator-picker-$name'));

/// The operators listed, from top to bottom.
List<String> _listed(WidgetTester tester) {
  final rows = [
    for (final operator in _operators)
      if (_key(operator.id).evaluate().isNotEmpty)
        (tester.getTopLeft(_key(operator.id)).dy, operator.id),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, id) in rows) id];
}

/// The picked operators in the strip, from left to right.
List<String> _strip(WidgetTester tester) {
  final picked = [
    for (final operator in _operators)
      if (_key('picked-${operator.id}').evaluate().isNotEmpty)
        (tester.getTopLeft(_key('picked-${operator.id}')).dx, operator.id),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, id) in picked) id];
}

Future<void> _tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(_key(name));
  await tester.pumpAndSettle();
  await tester.tap(_key(name));
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(of: _key('search'), matching: find.byType(EditableText)),
    text,
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('phone', _phone), ('PC', _desktop)]) {
    group('on a $name', () {
      testWidgets('picks one operator', (tester) async {
        final result = await _open(tester, size: size);

        expect(find.text('Pick one'), findsOneWidget);
        // The region's own first, as the list has them.
        expect(
          _listed(tester),
          ['char_1', 'char_2', 'char_3', 'char_4', 'char_9'],
        );
        expect(_key('confirm'), findsNothing);
        final frame = tester.getRect(find.byType(RdSheetFrame));
        if (size == _phone) {
          expect(frame, const Rect.fromLTRB(0, 24, 390, 844));
        } else {
          expect(frame.width, 680);
          expect(frame.center.dx, 720);
        }

        await _tap(tester, 'char_3');
        expect(result.closed, isTrue);
        expect(result.value, 'char_3');
        expect(find.text('Pick one'), findsNothing);
      });

      testWidgets('completes with null when it is closed', (tester) async {
        final result = await _open(tester, size: size);
        await _tap(tester, 'close');
        expect(result.closed, isTrue);
        expect(result.value, isNull);
      });

      testWidgets('returns several in the order they were picked',
          (tester) async {
        final result = await _open(
          tester,
          size: size,
          multi: true,
          selected: ['char_4'],
        );
        expect(find.text('1명 선택'), findsOneWidget);
        await _tap(tester, 'char_3');
        await _tap(tester, 'char_1');
        expect(_strip(tester), ['char_4', 'char_3', 'char_1']);
        expect(
          find.descendant(of: _key('char_1'), matching: find.text('3')),
          findsOneWidget,
        );

        // A second tap takes one out, and so does its portrait.
        await _tap(tester, 'char_3');
        expect(_strip(tester), ['char_4', 'char_1']);
        await _tap(tester, 'picked-char_4');
        expect(_strip(tester), ['char_1']);
        await _tap(tester, 'char_2');

        await _tap(tester, 'confirm');
        expect(result.value, ['char_1', 'char_2']);
      });

      testWidgets('the filters narrow the list down', (tester) async {
        await _open(tester, size: size, owned: {'char_2', 'char_4'});

        await _tap(tester, 'class-Sniper');
        expect(_listed(tester), ['char_1', 'char_4']);
        // Two of a kind widen, two kinds narrow.
        await _tap(tester, 'class-Medic');
        expect(_listed(tester), ['char_1', 'char_2', 'char_4', 'char_9']);
        await _tap(tester, 'rarity-6');
        expect(_listed(tester), ['char_1', 'char_2', 'char_9']);
        await _tap(tester, 'owned');
        expect(_listed(tester), ['char_2']);

        await _tap(tester, 'class-Medic');
        expect(_listed(tester), isEmpty);
        expect(find.text('조건에 맞는 오퍼레이터가 없습니다.'), findsOneWidget);
        await _tap(tester, 'class-Sniper');
        await _tap(tester, 'rarity-6');
        await _tap(tester, 'owned');
        expect(_listed(tester), hasLength(5));
      });

      testWidgets('has no overflow with long names and many picks',
          (tester) async {
        final many = [
          for (var i = 0; i < 40; i++)
            OperatorSummary(
              id: 'char_x$i',
              name: 'A very long operator name that never ends, number $i',
              rarity: 6,
              profession: 'Specialist',
              branch: 'Dollkeeper of the long branch name',
              thumbnailHue: 0,
              unreleasedSource: 'cn',
            ),
        ];
        await _open(
          tester,
          size: size,
          multi: true,
          max: 100,
          operators: many,
          region: RegionCode.en,
          selected: [for (final operator in many) operator.id],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('40 / 100 selected'), findsOneWidget);
        // Rows are built as they scroll into view.
        expect(_key('char_x0'), findsOneWidget);
        expect(_key('char_x39'), findsNothing);
      });

      testWidgets('has room for its list and buttons at large text',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final result = await _open(
          tester,
          size: size,
          multi: true,
          max: 100,
          selected: ['char_1'],
        );
        expect(_key('char_1').hitTestable(), findsOneWidget);
        await _tap(tester, 'confirm');
        expect(result.value, ['char_1']);
        expect(tester.takeException(), isNull);
      });

      testWidgets('keeps its list above the keyboard', (tester) async {
        await _open(tester, size: size, multi: true);
        tester.view.viewInsets = const FakeViewPadding(bottom: 336);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getRect(_key('confirm')).bottom,
          lessThanOrEqualTo(size.height - 336),
        );
        expect(
          tester.getRect(_key('list')).height,
          greaterThan(100),
        );
      });
    });
  }

  testWidgets('fits a phone on its side, with and without a keyboard',
      (tester) async {
    final result = await _open(
      tester,
      size: const Size(844, 390),
      multi: true,
      selected: ['char_1', 'char_2'],
    );
    expect(tester.takeException(), isNull);
    // The chips scroll with the list.
    await tester.drag(_key('list'), const Offset(0, -150));
    await tester.pumpAndSettle();
    await _tap(tester, 'char_3');

    for (final keyboard in [120.0, 200.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$keyboard');
      expect(
        tester.getRect(_key('search')).bottom,
        lessThan(390 - keyboard),
      );
    }
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await _tap(tester, 'confirm');
    expect(result.value, ['char_1', 'char_2', 'char_3']);
  });

  testWidgets('disabled operators are listed but not picked', (tester) async {
    final result = await _open(tester, size: _phone, disabled: {'char_1'});
    expect(_listed(tester), contains('char_1'));
    await _tap(tester, 'char_1');
    expect(result.closed, isFalse);
    await _tap(tester, 'char_2');
    expect(result.value, 'char_2');
  });

  testWidgets('operators the caller refuses are not listed', (tester) async {
    await _open(
      tester,
      size: _phone,
      where: (operator) => operator.rarity == 6,
    );
    expect(_listed(tester), ['char_1', 'char_2', 'char_9']);
  });

  testWidgets('takes no more than the maximum', (tester) async {
    final result = await _open(tester, size: _phone, multi: true, max: 2);
    expect(find.text('0 / 2명 선택'), findsOneWidget);
    await _tap(tester, 'char_1');
    await _tap(tester, 'char_2');
    await _tap(tester, 'char_3');
    expect(_strip(tester), ['char_1', 'char_2']);
    expect(find.text('2 / 2명 선택'), findsOneWidget);
    // One out makes room for another.
    await _tap(tester, 'char_1');
    await _tap(tester, 'char_3');
    await _tap(tester, 'confirm');
    expect(result.value, ['char_2', 'char_3']);
  });

  testWidgets('everything can be taken out and confirmed', (tester) async {
    final result = await _open(
      tester,
      size: _phone,
      multi: true,
      selected: ['char_1', 'char_1', 'char_2'],
    );
    expect(_strip(tester), ['char_1', 'char_2']);
    await _tap(tester, 'clear');
    expect(_strip(tester), isEmpty);
    await _tap(tester, 'confirm');
    expect(result.value, <String>[]);
  });

  testWidgets('closing forgets the picks and leaves the caller\'s list',
      (tester) async {
    final selected = ['char_1'];
    final result = await _open(
      tester,
      size: _phone,
      multi: true,
      selected: selected,
    );
    await _tap(tester, 'char_2');
    await _tap(tester, 'close');
    expect(result.closed, isTrue);
    expect(result.value, isNull);
    expect(selected, ['char_1']);
  });

  testWidgets('keeps a picked operator the list does not have', (tester) async {
    final result = await _open(
      tester,
      size: _phone,
      multi: true,
      selected: ['char_gone', 'char_9'],
      includeUnreleased: false,
    );
    expect(_key('picked-char_gone'), findsOneWidget);
    await _tap(tester, 'confirm');
    expect(result.value, ['char_gone', 'char_9']);
  });

  testWidgets('marks unreleased operators, and hides them on request',
      (tester) async {
    await _open(tester, size: _desktop);
    expect(
      find.descendant(
        of: _key('char_9'),
        matching: find.byType(UnreleasedBadge),
      ),
      findsOneWidget,
    );
    expect(find.byType(UnreleasedBadge), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, size: _desktop, includeUnreleased: false);
    expect(_listed(tester), ['char_1', 'char_2', 'char_3', 'char_4']);
  });

  testWidgets('offers "owned only" with an account only', (tester) async {
    await _open(tester, size: _desktop);
    expect(_key('owned'), findsNothing);
  });

  testWidgets('searches names, code names and skills, names first',
      (tester) async {
    await _open(
      tester,
      size: _desktop,
      names: const {
        'char_1': OperatorSearchNames(skills: ['텍사스 사격']),
      },
    );
    await _search(tester, ' TEXAS ');
    expect(_listed(tester), ['char_3']);
    // char_1 is newer, but only a skill of its own has the word.
    await _search(tester, '텍사스');
    expect(_listed(tester), ['char_3', 'char_1']);
    await _search(tester, '명사수');
    expect(_listed(tester), ['char_4']);
    await _search(tester, 'zzz');
    expect(_listed(tester), isEmpty);
    await _search(tester, '');
    expect(_listed(tester), hasLength(5));
  });

  testWidgets('the search has the focus on a PC, not on a phone',
      (tester) async {
    bool focused() => tester
        .widget<EditableText>(
          find.descendant(
            of: _key('search'),
            matching: find.byType(EditableText),
          ),
        )
        .focusNode
        .hasFocus;
    await _open(tester, size: _desktop);
    expect(focused(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Pick one'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, size: _phone);
    expect(focused(), isFalse);
  });

  testWidgets('shows that it is loading', (tester) async {
    final gate = Completer<List<OperatorSummary>>();
    await _open(
      tester,
      size: _phone,
      multi: true,
      selected: ['char_1'],
      service: _FakeOperatorService(() => gate.future),
      settle: false,
    );
    expect(find.byType(RdToolLoading), findsOneWidget);
    expect(_key('picked-char_1'), findsOneWidget);
    gate.complete(_operators);
    await tester.pumpAndSettle();
    expect(_listed(tester), hasLength(5));
  });

  testWidgets('a failure can be tried again', (tester) async {
    final service = _FakeOperatorService(
      () async => throw StateError('no data'),
    );
    await _open(tester, size: _phone, service: service);
    expect(find.byType(ToolFailureView), findsOneWidget);

    service.load = () async => _operators;
    await tester.tap(
      find.descendant(
        of: find.byType(ToolFailureView),
        matching: find.byType(RdButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(service.calls, 2);
    expect(_listed(tester), hasLength(5));
  });
}
