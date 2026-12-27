import 'dart:async';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/image_source.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_tool.dart';
import 'package:arknight_nexus/features/skin_planner/skin_planner_widgets.dart';
import 'package:arknight_nexus/features/skins/skins_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/skins_pack.dart';
import 'package:arknight_nexus/features/skins/skins_filter.dart';
import 'package:arknight_nexus/services/skin_planner_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';
import '../home/home_test_support.dart';
import '../skins/skins_test_support.dart' show RecordingImages;
import 'skin_planner_fixture.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);
const _i18n = NexusI18n(RegionCode.kr);

/// Originite Prime in the depot.
const _prime = '4002';

const _operators = {
  'char_219_meteo': SkinOperator(name: '메테오라이트', codename: 'Meteorite'),
  'char_002_amiya': SkinOperator(name: '아미야', codename: 'Amiya'),
  'char_350_surtr': SkinOperator(name: '수르트', codename: 'Surtr'),
};

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('skin_planner.$key', params);

late HomeMemoryUserDataRepository _repository;

FakePackService _twPacks() => FakePackService()
  ..put(RegionCode.tw, skinsPack, plannerFixture('tw'))
  ..put(RegionCode.en, skinsPack, plannerFixture('en'))
  ..put(RegionCode.cn, skinsPack, plannerFixture('cn'));

FakePackService _packs() => FakePackService()
  ..put(RegionCode.kr, skinsPack, plannerFixture('kr'))
  ..put(RegionCode.cn, skinsPack, plannerFixture('cn'));

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  Map<String, Object?>? saved,
  int? depot,
  String? location,
  FakePackService? packs,
  RecordingImages? images,
  bool includeUnreleased = true,
  DateTime? now,
  RegionCode region = RegionCode.kr,
}) {
  _repository = HomeMemoryUserDataRepository(
    UserData(
      itemCounts: {if (depot != null) _prime: depot},
      toolState: {if (saved != null) skinPlannerTool.id: saved},
    ),
  );
  return pumpTool(
    tester,
    tool: skinPlannerTool,
    size: size,
    location: location,
    overrides: [
      regionProvider.overrideWith((ref) => region),
      packServiceProvider.overrideWithValue(packs ?? _packs()),
      userDataRepositoryProvider.overrideWithValue(_repository),
      userDataServiceProvider.overrideWithValue(UserDataService(_repository)),
      skinOperatorsProvider.overrideWithValue(const AsyncData(_operators)),
      skinsClockProvider.overrideWithValue(() => now ?? plannerNow),
      if (images != null) imageCacheServiceProvider.overrideWithValue(images),
      if (!includeUnreleased)
        includeUnreleasedProvider.overrideWithValue(false),
    ],
  );
}

Map<String, Object?>? get _saved => _repository.data.toolState['skin_planner'];

Finder _key(String key) => find.byKey(ValueKey(key));
Finder _card(String id) => _key('planner-card-$id');
Finder _step(String id) => _key('planner-step-$id');

final _catalog = find.byKey(const PageStorageKey('planner-catalog'));
final _list = find.byKey(const PageStorageKey('planner-list'));

Future<void> _scrollTo(WidgetTester tester, Finder target, Finder view) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable:
        find.descendant(of: view, matching: find.byType(Scrollable)).first,
    maxScrolls: 100,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
}

/// The buy list, which is a view of its own on a phone.
Future<void> _showList(WidgetTester tester, Size size, int count) async {
  if (size == _phone) {
    await tester.tap(
      find.text(
        count == 0 ? _t('view.list') : _t('view.listCount', {'count': count}),
      ),
    );
    await tester.pumpAndSettle();
  }
}

String _sum(WidgetTester tester, String id) =>
    tester.widget<Text>(_key('planner-sum-$id')).data!;

Finder _field(String key) =>
    find.descendant(of: _key(key), matching: find.byType(EditableText));

/// The saving waits for a pause in the changes.
Future<void> _saveNow(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('phone', _phone), ('PC', _pc)]) {
    group(name, () {
      testWidgets('what is on sale comes first, then month by month',
          (tester) async {
        await _pump(tester, size);
        expect(find.text(_t('section.onSale')), findsOneWidget);
        expect(_card(onSaleId), findsOneWidget);
        await _scrollTo(tester, _card(announcedRerunId), _catalog);
        expect(
          find.descendant(
            of: _card(announcedRerunId),
            matching: find.text(_t('rerun')),
          ),
          findsOneWidget,
        );
        await _scrollTo(tester, _card(aheadId), _catalog);
        // A month and never a day, and it says what it is.
        final estimate = tester.widget<PlannerCard>(_card(aheadId)).entry;
        final text = plannerWhen(_i18n, estimate);
        expect(text, contains('추정'));
        expect(text, contains('2027년 1월'));
        expect(text, isNot(contains('일')));
        expect(
          find.descendant(of: _card(aheadId), matching: find.text(text)),
          findsOneWidget,
        );
        // The card of such an outfit says the same words as the heading.
        await _scrollTo(
          tester,
          find.widgetWithText(PlannerSectionHeader, _t('section.undated')),
          _catalog,
        );
        await _scrollTo(tester, _card(neverId), _catalog);
        await _scrollTo(tester, find.text(_t('section.past')), _catalog);
      });

      testWidgets('an outfit goes on the list with the price the user typed',
          (tester) async {
        await _pump(tester, size, depot: 30);
        await tester.tap(_key('planner-toggle-$onSaleId'));
        await tester.pumpAndSettle();
        await _showList(tester, size, 1);
        expect(_step(onSaleId), findsOneWidget);
        // Nothing is counted for an outfit without a price.
        expect(_sum(tester, 'count'), '1');
        expect(_sum(tester, 'needed'), '0');
        expect(_sum(tester, 'left'), '30');
        expect(find.text(_t('sum.unpriced', {'count': 1})), findsOneWidget);

        await tester.enterText(_field('planner-price'), '20');
        await tester.pumpAndSettle();
        expect(_sum(tester, 'needed'), '20');
        expect(_sum(tester, 'left'), '10');
        expect(find.text(_t('sum.unpriced', {'count': 1})), findsNothing);

        await _scrollTo(tester, _step(onSaleId), _list);
        await tester.enterText(_field('planner-step-price-$onSaleId'), '37');
        await tester.pumpAndSettle();
        expect(find.text(_t('list.after', {'left': '-7'})), findsOneWidget);
        await _saveNow(tester);
        expect(_saved, {
          'v': 1,
          'price': 20,
          'wanted': {onSaleId: 37},
        });

        await tester.tap(_key('planner-remove-$onSaleId'));
        await tester.pumpAndSettle();
        expect(find.text(_t('list.empty')), findsOneWidget);
        expect(_sum(tester, 'count'), '0');
      });

      testWidgets('income counts up to the sale and the page names the gap',
          (tester) async {
        await _pump(
          tester,
          size,
          // One whole month before the estimated January.
          now: DateTime(2026, 11, 20, 12),
          saved: {
            'owned': 10,
            'income': 5,
            'price': 12,
            'wanted': {onSaleId: null, aheadId: null},
          },
        );
        if (size == _phone) {
          expect(
            find.text(
              _t('sum.estimate', {
                'label': _t('sum.barLeft', {'left': '-9'}),
              }),
            ),
            findsOneWidget,
          );
        }
        await _showList(tester, size, 2);
        expect(_sum(tester, 'needed'), '24');
        expect(_sum(tester, 'income'), '5');
        expect(_sum(tester, 'left'), '-9');
        // Both rest on a month the app estimated.
        for (final id in ['income', 'left']) {
          expect(
            find.text(_t('sum.estimate', {'label': _t('sum.$id')})),
            findsOneWidget,
          );
        }
        // The outfit on sale is short now; that is no estimate.
        expect(
          find.text(
            _t('sum.short', {
              'name': plannerFixture('kr').outfit(onSaleId)!.name,
              'count': '2',
            }),
          ),
          findsOneWidget,
        );
      });

      testWidgets('an estimate less than a month away is labelled everywhere',
          (tester) async {
        await _pump(
          tester,
          size,
          saved: {
            'owned': 10,
            'income': 6,
            'price': 15,
            'wanted': {aheadId: null},
          },
        );
        String estimate(String key, [Map<String, Object?> params = const {}]) =>
            _t('sum.estimate', {'label': _t(key, params)});
        if (size == _phone) {
          expect(
            find.text(estimate('sum.barLeft', {'left': '-5'})),
            findsOneWidget,
          );
        }
        await _showList(tester, size, 1);
        expect((_sum(tester, 'income'), _sum(tester, 'left')), ('0', '-5'));
        expect(find.text(estimate('sum.income')), findsOneWidget);
        expect(find.text(estimate('sum.left')), findsOneWidget);
        expect(
          find.text(
            _t('sum.shortEstimate', {
              'name': plannerFixture('kr').outfit(aheadId)!.name,
              'count': '5',
            }),
          ),
          findsOneWidget,
        );
        await _scrollTo(tester, _step(aheadId), _list);
        expect(
          find.text(
            '${_t('list.after', {'left': '-5'})}\n${_t('list.estimate')}',
          ),
          findsOneWidget,
        );
      });

      testWidgets('large text overflows nothing', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(
          tester,
          size,
          depot: 70,
          saved: {
            'owned': 99999,
            'income': 99999,
            'wanted': {onSaleId: 99999, aheadId: null, neverId: 1},
          },
        );
        expect(tester.takeException(), isNull);
        await _showList(tester, size, 3);
        await tester.drag(_list, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('the help names what the app worked out itself',
          (tester) async {
        await _pump(tester, size);
        await tester.tap(_key('planner-help'));
        await tester.pumpAndSettle();
        expect(find.text(_t('help.dates.estimate')), findsOneWidget);
        expect(find.textContaining('CN보다 약'), findsOneWidget);
        expect(find.textContaining('EN보다 약'), findsNothing);
        expect(find.text(_t('help.price.text')), findsOneWidget);
      });
    });
  }

  testWidgets('no price is suggested anywhere', (tester) async {
    await _pump(tester, _pc);
    for (final field in tester.widgetList<PlannerAmountField>(
      find.byType(PlannerAmountField),
    )) {
      expect(field.value, isNull);
      if (field.key != const Key('planner-owned') &&
          field.key != const Key('planner-income')) {
        expect(field.fallback, _t('price'));
      }
    }
  });

  testWidgets('the depot fills in what is owned until the user types',
      (tester) async {
    await _pump(tester, _pc, depot: 42);
    expect(_sum(tester, 'left'), '42');
    expect(_key('planner-use-depot'), findsNothing);
    await tester.enterText(_field('planner-owned'), '7');
    await tester.pumpAndSettle();
    expect(_sum(tester, 'left'), '7');
    await tester.tap(_key('planner-use-depot'));
    await tester.pumpAndSettle();
    expect(_sum(tester, 'left'), '42');
    await _saveNow(tester);
    expect(_saved?['owned'], isNull);
  });

  testWidgets('an amount changed on the item page counts after the return',
      (tester) async {
    await _pump(tester, _pc, depot: 10);
    expect(_sum(tester, 'left'), '10');
    final router = toolRouter(tester);
    unawaited(router.push<void>('/items/$_prime'));
    await tester.pumpAndSettle();
    expect(toolTopLocation(tester), '/items/$_prime');
    // The call the item page makes.
    await UserDataService(_repository).saveUserItemCount(_prime, 99);
    router.pop();
    await tester.pumpAndSettle();
    expect(_sum(tester, 'left'), '99');
  });

  testWidgets('the rerun switch leaves out what was sold before',
      (tester) async {
    await _pump(tester, _pc);
    await tester.tap(_key('planner-reruns'));
    await tester.pumpAndSettle();
    expect(_card(onSaleId), findsOneWidget);
    await tester.drag(_catalog, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(find.text(_t('section.past')), findsNothing);
    expect(_card(rerunAheadId), findsNothing);
    await _saveNow(tester);
    expect(_saved, {'v': 1, 'reruns': false});
  });

  testWidgets('the search finds an operator and says when nothing fits',
      (tester) async {
    await _pump(tester, _pc);
    final field = find.descendant(
      of: find.byType(RdSearchField),
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, '메테오라이트');
    await tester.pumpAndSettle();
    expect(_card(onSaleId), findsOneWidget);
    expect(find.byType(PlannerCard), findsOneWidget);
    await tester.enterText(field, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text(_t('empty')), findsOneWidget);
  });

  testWidgets('hidden unreleased outfits stay on the list', (tester) async {
    await _pump(
      tester,
      _pc,
      includeUnreleased: false,
      saved: {
        'wanted': {aheadId: 9},
      },
    );
    await tester.drag(_catalog, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(_card(aheadId), findsNothing);
    expect(_card(neverId), findsNothing);
    expect(_step(aheadId), findsOneWidget);
    expect(_sum(tester, 'needed'), '9');
  });

  testWidgets('an outfit this region does not know is kept and not counted',
      (tester) async {
    await _pump(
      tester,
      _pc,
      saved: {
        'price': 4,
        'wanted': {onSaleId: null, 'char_0_none@x#1': 50},
      },
    );
    expect(_sum(tester, 'needed'), '4');
    expect(find.text(_t('sum.unknown', {'count': 1})), findsOneWidget);
    await tester.enterText(_field('planner-income'), '1');
    await _saveNow(tester);
    expect((_saved!['wanted']! as Map)['char_0_none@x#1'], 50);
  });

  testWidgets('the cards grow with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, _phone);
    expect(tester.takeException(), isNull);
    final card = find.byType(PlannerCard).first;
    expect(tester.getSize(card).height, greaterThan(124));
    final name = tester.widget<PlannerCard>(card).entry.outfit.name;
    final text = find.descendant(
      of: find.descendant(of: card, matching: find.text(name)),
      matching: find.byType(RichText),
    );
    expect(tester.widget<RichText>(text).textScaler.scale(10), 20);
  });

  testWidgets('an import replaces what is shown', (tester) async {
    await _pump(tester, _pc);
    _repository.data = const UserData(
      toolState: {
        'skin_planner': {
          'owned': 3,
          'wanted': {onSaleId: 2},
        },
      },
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    );
    container.read(userDataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    expect(_step(onSaleId), findsOneWidget);
    expect(_sum(tester, 'left'), '1');
  });

  testWidgets('a link puts its outfit on top until it is closed',
      (tester) async {
    await _pump(
      tester,
      _phone,
      location: skinPlannerOutfitPath(pastId),
    );
    expect(find.text(_t('section.linked')), findsOneWidget);
    expect(_card(pastId), findsOneWidget);
    await tester.tap(_key('planner-linked-close'));
    await tester.pumpAndSettle();
    expect(find.text(_t('section.linked')), findsNothing);
    expect(_card(pastId), findsNothing);
  });

  testWidgets('a link to an unknown outfit says so', (tester) async {
    await _pump(tester, _phone, location: skinPlannerOutfitPath('nope'));
    expect(find.text(_t('unknown')), findsOneWidget);
    expect(find.text(_t('section.linked')), findsNothing);
  });

  testWidgets('the bar under the calendar opens the list', (tester) async {
    await _pump(
      tester,
      _phone,
      saved: {
        'wanted': {onSaleId: 9},
      },
    );
    await tester.tap(_key('planner-summary-bar'));
    await tester.pumpAndSettle();
    expect(_step(onSaleId), findsOneWidget);
  });

  testWidgets('the large art loads only after a tap', (tester) async {
    final images = RecordingImages();
    await _pump(tester, _phone, images: images);
    expect(images.ids(CachedImageKind.fullArt), isEmpty);
    expect(images.ids(CachedImageKind.portrait), isNotEmpty);
    await tester.tap(
      find.byTooltip(
        _t('openArt', {'name': plannerFixture('kr').outfit(onSaleId)!.name}),
      ),
    );
    await tester.pumpAndSettle();
    expect(images.ids(CachedImageKind.fullArt), isNotEmpty);
  });

  testWidgets('the details of an outfit do not link back here', (tester) async {
    await _pump(tester, _pc);
    await tester.tap(
      find.descendant(
        of: _card(onSaleId),
        matching: find.text(plannerFixture('kr').outfit(onSaleId)!.name),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RdSheetFrame), findsOneWidget);
    expect(_key('outfit-planner'), findsNothing);
  });

  testWidgets('without the CN data the page works and says what is missing',
      (tester) async {
    final packs = _packs()
      ..fail(RegionCode.cn, 'skins', PackUnavailableReason.network);
    await _pump(tester, _phone, packs: packs);
    expect(find.text(_t('noEstimates', {'regions': 'CN'})), findsOneWidget);
    expect(find.text(_t('section.onSale')), findsOneWidget);
    final before = packs.loads.length;
    await tester.tap(find.text(_i18n.t('kit.retry')));
    await tester.pumpAndSettle();
    expect(packs.loads.length, greaterThan(before));
  });

  testWidgets('the help names every region an estimate comes from',
      (tester) async {
    await _pump(tester, _phone, packs: _twPacks(), region: RegionCode.tw);
    await tester.tap(_key('planner-help'));
    await tester.pumpAndSettle();
    const i18n = NexusI18n(RegionCode.tw);
    for (final (region, days) in [('CN', 190), ('EN', 29)]) {
      expect(
        find.text(
          i18n.t(
            'skin_planner.help.dates.delay',
            {'region': region, 'days': days},
          ),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('without the EN data only the estimates from there are missing',
      (tester) async {
    final packs = _twPacks()
      ..fail(RegionCode.en, 'skins', PackUnavailableReason.network);
    await _pump(tester, _pc, packs: packs, region: RegionCode.tw);
    const i18n = NexusI18n(RegionCode.tw);
    expect(
      find.text(i18n.t('skin_planner.noEstimates', {'regions': 'EN'})),
      findsOneWidget,
    );
    OutfitTiming timingOf(String id) =>
        tester.widget<PlannerCard>(_card(id)).entry.timing;
    expect(timingOf(aheadId), OutfitTiming.estimated);
    expect(timingOf(onSaleId), OutfitTiming.undated);
  });

  testWidgets('without the outfit data the page shows the failure',
      (tester) async {
    final packs = _packs()
      ..fail(RegionCode.kr, 'skins', PackUnavailableReason.network);
    await _pump(tester, _phone, packs: packs);
    expect(find.byType(PlannerCard), findsNothing);
    expect(find.text(_i18n.t('kit.retry')), findsOneWidget);
  });
}
