import 'dart:async';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/operators/operator_detail_view_model.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/operator_favorites.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/domain/packs/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import 'operator_forms_fixture.dart';
import 'operators_app_support.dart';

const _i18n = NexusI18n(RegionCode.kr);
const _amiya = 'char_002_amiya';
const _guard = 'char_1001_amiya2';
const _medic = 'char_1037_amiya3';
const _shalem = 'char_512_aprot';
const _makiri = 'char_4199_makiri';
const _shu = 'char_2025_shu';
const _texas = 'char_102_texas';

const _hidden = UserData(prefs: UserPrefs(includeUnreleased: false));

String _t(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('rd.operators.detail2.$key', params);

final _switch = find.byKey(const ValueKey('operator-class-switch'));
final _plan = find.byKey(const Key('operator-detail-add-to-plan'));
final _openPlan = find.byKey(const Key('operator-detail-open-plan'));
final _dps = find.byKey(const Key('operator-detail-dps'));
final _star = find.byTooltip(_i18n.t('rd.operators.detail.favorite'));
final _versions = find.byKey(const ValueKey('operator-versions'));
final _failed = find.byKey(const ValueKey('operator-extras-failed'));

Finder _tab(String id) => find.byKey(ValueKey('detail-tab-$id'));

Finder _inDetail(Finder finder) =>
    find.descendant(of: find.byType(CustomScrollView), matching: finder);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.first);
  await tester.pumpAndSettle();
}

/// The packs of the fixture that can be held back, or fail until a test
/// repairs them.
class _Packs extends FakePackService {
  _Packs() {
    put(RegionCode.kr, operatorFormsPack, formsFixtureData);
  }

  Completer<void>? gate;
  PackUnavailableReason? broken;

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    await gate?.future;
    if (broken case final reason?) {
      throw PackUnavailableFailure('broken', packId: spec.id, reason: reason);
    }
    return super.load(region, spec, shard: shard);
  }
}

void main() {
  test('hidden modules are the ones of a region ahead and the empty ones', () {
    List<String> shown(String id, {required bool includeUnreleased}) => [
          for (final module in withShownModules(
            withAheadModules(formsFixtureOperators[id]!, formsFixtureAhead),
            includeUnreleased: includeUnreleased,
          ).modules)
            module.uniEquipId,
        ];
    expect(shown(_makiri, includeUnreleased: true), ['uniequip_002_makiri']);
    expect(shown(_makiri, includeUnreleased: false), isEmpty);
    // Shu's own standard module is empty too, and stays.
    expect(shown(_shu, includeUnreleased: true), [
      'uniequip_001_shu',
      'uniequip_002_shu',
      'uniequip_003_shu',
    ]);
    expect(shown(_shu, includeUnreleased: false), [
      'uniequip_001_shu',
      'uniequip_002_shu',
    ]);
  });

  for (final (name, size) in [('phone', phoneSize), ('PC', pcSize)]) {
    group(name, () {
      Future<ProviderContainer> open(
        WidgetTester tester,
        String id, {
        FakePackService? packs,
        UserData data = const UserData(),
        bool settle = true,
      }) =>
          pumpOperatorsApp(
            tester,
            size: size,
            location: '/operators/$id',
            packs: packs,
            data: data,
            settle: settle,
          );

      testWidgets('a form has its own page and buttons', (tester) async {
        final container = await open(tester, _guard);

        expect(_inDetail(find.text('아츠 파이터')), findsWidgets);
        expect(_inDetail(find.text('영소·분야')), findsNothing);
        await _tap(tester, _tab('skills'));
        expect(_inDetail(find.text('영소·분야')), findsWidgets);
        expect(_dps, findsNothing);
        expect(_failed, findsNothing);

        // Its own two modules, and the missions of the operator.
        await _tap(tester, _tab('modules'));
        expect(find.text('AFT-X'), findsOneWidget);
        expect(find.text('CCR-Y'), findsNothing);
        expect(find.text('INC-X'), findsNothing);
        await _tap(tester, find.text('AFT-X'));
        await _tap(tester, find.byKey(const ValueKey('module-missions-tool')));
        expect(
          topLocation(container),
          Uri.parse(modulesOperatorPath(_amiya)).path,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('a form is planned under its own id', (tester) async {
        final container = await open(tester, _guard);
        await _tap(tester, _plan);
        expect(
          find.byKey(const Key('operator-detail-in-plan')),
          findsOneWidget,
        );
        await tester.tap(_openPlan);
        // Not settled: the plan loads the material tables.
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(topLocation(container), '/plan/$_guard');
      });

      testWidgets('a star on a form marks the operator', (tester) async {
        final container = await open(tester, _guard);
        await _tap(tester, _star);
        expect(
          await container.read(operatorFavoritesProvider.future),
          {_amiya},
        );
      });

      testWidgets('the switch goes through the three classes', (tester) async {
        final container = await open(tester, _amiya);
        for (final label in ['캐스터', '가드', '메딕']) {
          expect(
            find.descendant(of: _switch, matching: find.text(label)),
            findsOneWidget,
          );
        }
        expect(find.textContaining('JT8-2'), findsNothing);
        expect(_dps, findsOneWidget);
        await _tap(tester, _tab('modules'));
        expect(find.text('CCR-Y'), findsOneWidget);
        expect(find.text('AFT-X'), findsNothing);

        await _tap(
          tester,
          find.descendant(of: _switch, matching: find.text('메딕')),
        );
        expect(topLocation(container), '/operators/$_medic');
        expect(
          find.text(_t('forms.unlock', {'code': '14-22'})),
          findsOneWidget,
        );
        await _tap(
          tester,
          find.descendant(of: _switch, matching: find.text('가드')),
        );
        expect(topLocation(container), '/operators/$_guard');
        expect(
            find.text(_t('forms.unlock', {'code': 'JT8-2'})), findsOneWidget);
        await _tap(
          tester,
          find.descendant(of: _switch, matching: find.text('캐스터')),
        );
        expect(topLocation(container), '/operators/$_amiya');
        expect(tester.takeException(), isNull);
      });

      testWidgets('the stage that unlocks a form opens', (tester) async {
        final container = await open(tester, _guard);
        await _tap(
          tester,
          find.byKey(const ValueKey('operator-form-unlock-main_08-16')),
        );
        expect(topLocation(container), contains('main_08-16'));
      });

      testWidgets('files and voice of a form are the operator\'s',
          (tester) async {
        final packs = formsFixturePacks();
        await open(tester, _guard, packs: packs);
        for (final (tab, pack) in [('files', 'archive'), ('voice', 'voice')]) {
          packs.loads.clear();
          await _tap(tester, _tab(tab));
          expect(
            packs.loads,
            contains('kr|$pack|${operatorPackShardOf(_amiya)}'),
          );
          expect(find.text(_t('forms.shared')), findsOneWidget);
        }
        await _tap(tester, _tab('skins'));
        expect(find.text(_t('forms.shared')), findsOneWidget);
      });

      testWidgets('a reserve operator has no buttons, and says why',
          (tester) async {
        await open(tester, _shalem);
        // Its picture is missing: the name's first letter in its place.
        expect(_inDetail(find.text('샬렘')), findsWidgets);
        expect(
          tester.getSize(find.byKey(const Key('operator-detail-portrait'))),
          size == phoneSize ? const Size(104, 104) : const Size(112, 112),
        );
        expect(find.text(_t('reserve.note')), findsOneWidget);
        expect(_plan, findsNothing);
        expect(_openPlan, findsNothing);
        expect(_star, findsNothing);
        expect(_dps, findsNothing);
        expect(_switch, findsNothing);
        for (final tab in ['stats', 'abilities', 'skills']) {
          expect(_tab(tab), findsOneWidget);
          await _tap(tester, _tab(tab));
          expect(tester.takeException(), isNull);
        }
        for (final tab in ['skins', 'files', 'voice', 'baseSkills']) {
          expect(_tab(tab), findsNothing);
        }
      });

      testWidgets('versions are links, without those nobody has',
          (tester) async {
        // Texas' group and, as the region has no such case, one it has not
        // released and one it does not know.
        const group = [_texas, 'char_103_angel', 'char_4241_renatu', 'char_no'];
        FakePackService packs() => FakePackService()
          ..put(
            RegionCode.kr,
            operatorFormsPack,
            OperatorFormsData(versions: {for (final id in group) id: group}),
          );
        final container = await open(tester, _texas, packs: packs());
        Finder link(String id) => find.byKey(ValueKey('operator-version-$id'));

        expect(link(_texas), findsNothing);
        expect(link('char_no'), findsNothing);
        for (final text in ['엑시아', '★6', '스나이퍼']) {
          expect(
            find.descendant(
              of: link('char_103_angel'),
              matching: find.text(text),
            ),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(
            of: link('char_4241_renatu'),
            matching: find.widgetWithText(UnreleasedBadge, 'CN'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await _tap(tester, link('char_103_angel'));
        expect(topLocation(container), '/operators/char_103_angel');

        await open(tester, _texas, packs: packs(), data: _hidden);
        expect(link('char_103_angel'), findsOneWidget);
        expect(link('char_4241_renatu'), findsNothing);
      });

      testWidgets('an operator without other versions says nothing',
          (tester) async {
        await open(tester, _amiya);
        expect(_versions, findsNothing);
        expect(_failed, findsNothing);
      });

      testWidgets('a module of a region ahead comes last, with its badge',
          (tester) async {
        final container = await open(tester, _shu);
        await _tap(tester, _tab('modules'));
        expect(
          tester.getCenter(find.text('GUA-Y')).dx,
          greaterThan(tester.getCenter(find.text('GUA-X')).dx),
        );
        expect(
          find.byKey(const ValueKey('module-unreleased')),
          findsNothing,
        );
        await _tap(tester, find.text('GUA-Y'));
        final note = find.byKey(const ValueKey('module-unreleased'));
        expect(
          find.descendant(
            of: note,
            matching: find.text(unreleasedLabel(_i18n, 'cn')),
          ),
          findsOneWidget,
        );
        expect(find.text('好时节'), findsOneWidget);
        expect(find.textContaining('离离枯荣'), findsOneWidget);
        // KR has neither the stage of its mission nor its story, and the
        // module missions do not list it.
        expect(find.textContaining('HS-8'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('module-mission-stage-uniequip_003_shu_2')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('module-story-open')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('module-missions-tool')),
          findsNothing,
        );
        expect(topLocation(container), '/operators/$_shu');

        await _tap(tester, _tab('stats'));
        final chip = find.byKey(
          const ValueKey('stats-bonus-module-uniequip_003_shu'),
        );
        expect(
          find.descendant(of: chip, matching: find.text('CN')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('the modules of a region ahead are the only ones',
          (tester) async {
        await open(tester, _makiri);
        await _tap(tester, _tab('modules'));
        // Not the standard module, which has nothing in it.
        expect(find.text('ORIGINAL'), findsNothing);
        expect(find.text('神明的惦念'), findsOneWidget);
        // KR has the stage of this mission.
        expect(
          find.byKey(
            const ValueKey('module-mission-stage-uniequip_002_makiri_2'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('no module of a region ahead when they are hidden',
          (tester) async {
        await open(tester, _makiri, data: _hidden);
        expect(_tab('modules'), findsNothing);
        await open(tester, _shu, data: _hidden);
        await _tap(tester, _tab('modules'));
        expect(find.text('GUA-X'), findsOneWidget);
        expect(find.text('GUA-Y'), findsNothing);
        expect(find.byType(UnreleasedBadge), findsNothing);
        await _tap(tester, _tab('stats'));
        expect(
          find.byKey(const ValueKey('stats-bonus-module-uniequip_003_shu')),
          findsNothing,
        );
      });

      testWidgets('the operator does not wait for the packs', (tester) async {
        final packs = _Packs()..gate = Completer<void>();
        await open(tester, _amiya, packs: packs, settle: false);
        expect(_inDetail(find.text('아미야')), findsWidgets);
        expect(_switch, findsNothing);
        await tester.pump();
        await _tap(tester, _tab('modules'));
        expect(find.text('CCR-Y'), findsOneWidget);
        expect(find.text('AFT-X'), findsNothing);

        packs.gate!.complete();
        await tester.pumpAndSettle();
        expect(_switch, findsOneWidget);
        // The open tab stays open.
        expect(find.text('CCR-Y'), findsOneWidget);
      });

      testWidgets('a failed pack is said, and tried again', (tester) async {
        final packs = _Packs()..broken = PackUnavailableReason.network;
        await open(tester, _amiya, packs: packs);
        expect(_failed, findsOneWidget);
        expect(_switch, findsNothing);
        packs.broken = null;
        await _tap(tester, find.byKey(const ValueKey('operator-extras-retry')));
        expect(_failed, findsNothing);
        expect(_switch, findsOneWidget);
      });

      testWidgets('a form comes back after its pack failed', (tester) async {
        final packs = _Packs()..broken = PackUnavailableReason.network;
        await open(tester, _guard, packs: packs);
        expect(
          find.text(_i18n.t('operatorDetail.states.errorTitle')),
          findsOneWidget,
        );
        packs.broken = null;
        await _tap(tester, find.text(_i18n.t('kit.retry')));
        expect(_inDetail(find.text('아미야')), findsWidgets);
        expect(_switch, findsOneWidget);
      });

      testWidgets('packs that are not published are no failure',
          (tester) async {
        await open(tester, _amiya, packs: FakePackService());
        expect(_inDetail(find.text('아미야')), findsWidgets);
        expect(_failed, findsNothing);
        await open(tester, _guard, packs: FakePackService());
        expect(
          find.text(_i18n.t('operatorDetail.states.notFoundTitle')),
          findsOneWidget,
        );
      });
    });
  }
}
