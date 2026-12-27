import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import '../home/home_test_support.dart';

const _amiya = 'char_002_amiya';
const _medic = 'char_1037_amiya3';
const _reserve = 'char_504_rguard';
const _chen = 'char_010_chen';
const _chenAlter = 'char_1013_chen2';

OperatorModule _module(String id, String charId, {String tmplId = ''}) =>
    OperatorModule(
      uniEquipId: id,
      uniEquipName: id,
      uniEquipIcon: '',
      typeIcon: '',
      unlockEvolvePhase: 'PHASE_2',
      charId: charId,
      unlockLevel: 60,
      isSpecialEquip: false,
      tmplId: tmplId,
    );

OperatorDetail _operator(
  String id, {
  List<OperatorModule> modules = const [],
}) =>
    OperatorDetail(
      id: id,
      name: id,
      codename: id,
      rarity: 5,
      profession: 'CASTER',
      branch: 'corecaster',
      thumbnailHue: 0,
      quote: '',
      archetypeDescription: '',
      modules: modules,
    );

final _details = [
  // The game lists the modules of all her forms under Amiya.
  _operator(
    _amiya,
    modules: [
      _module('own', _amiya, tmplId: _amiya),
      _module('old', _amiya),
      _module('medic', _amiya, tmplId: _medic),
    ],
  ),
  _operator(_chen, modules: [_module('chen', _chen)]),
];

final _forms = OperatorFormsData(
  forms: [
    OperatorForm(
      operator: _operator(
        _medic,
        modules: [_module('medic', _amiya, tmplId: _medic)],
      ),
      baseId: _amiya,
      unlockStageIds: const ['main_14-21'],
    ),
  ],
  reserve: [_operator(_reserve)],
  versions: const {
    _chen: [_chen, _chenAlter],
  },
);

final _ahead = PreviewData(
  bySource: {
    'cn': PreviewContent(
      modules: {
        _chen: [_module('chen_new', _chen), _module('chen', _chen)],
        _amiya: [
          _module('medic_new', _amiya, tmplId: _medic),
          _module('own_new', _amiya, tmplId: _amiya),
        ],
      },
    ),
  },
);

void main() {
  late FakePackService packs;
  setUp(() {
    packs = FakePackService()
      ..put(RegionCode.kr, operatorFormsPack, _forms)
      ..put(RegionCode.kr, previewPack, _ahead, shard: PreviewShard.modules);
  });

  ProviderContainer container() {
    final result = ProviderContainer(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        packServiceProvider.overrideWithValue(packs),
        operatorServiceProvider
            .overrideWithValue(HomeFakeOperatorService(details: _details)),
      ],
    );
    addTearDown(result.dispose);
    return result;
  }

  Future<OperatorLookup?> lookup(
    String id, {
    RegionCode region = RegionCode.kr,
    ProviderContainer? inside,
  }) {
    final entry = operatorLookupOfProvider((region, id));
    final own = inside ?? container();
    addTearDown(own.listen(entry, (_, __) {}).close);
    return own.read(entry.future);
  }

  List<(String, String?)> modules(OperatorLookup lookup) => [
        for (final module in lookup.detail.modules)
          (module.uniEquipId, module.unreleasedSource),
      ];

  test('an operator of the region: its own modules, then those ahead',
      () async {
    final amiya = (await lookup(_amiya))!;
    expect(amiya.origin, OperatorOrigin.released);
    expect(amiya.baseId, isNull);
    expect(modules(amiya), [('own', null), ('old', null), ('own_new', 'cn')]);
    expect([for (final m in amiya.formModules) m.uniEquipId], ['medic']);
    expect(amiya.versions, isEmpty);
    expect(amiya.extrasFailed, isFalse);

    // One the region has by now is not there twice.
    final chen = (await lookup(_chen))!;
    expect(modules(chen), [('chen', null), ('chen_new', 'cn')]);
    expect(chen.versions, [_chenAlter]);
    expect(chen.formModules, isEmpty);
  });

  test('a form: its base operator, its stages and its own modules', () async {
    final medic = (await lookup(_medic))!;
    expect(medic.origin, OperatorOrigin.form);
    expect(medic.baseId, _amiya);
    expect(medic.unlockStageIds, ['main_14-21']);
    expect(modules(medic), [('medic', null), ('medic_new', 'cn')]);
    expect(medic.formModules, isEmpty);
  });

  test('an operator nobody can obtain, and one nobody knows', () async {
    final reserve = (await lookup(_reserve))!;
    expect(reserve.origin, OperatorOrigin.reserve);
    expect(reserve.detail.id, _reserve);
    expect(await lookup('char_999_nobody'), isNull);
  });

  test('without published packs the operators of the region are there',
      () async {
    packs = FakePackService();
    final amiya = (await lookup(_amiya))!;
    expect(modules(amiya), [('own', null), ('old', null)]);
    // Something is missing, the versions: the page can say so.
    expect(amiya.extrasFailed, isTrue);
    expect(await lookup(_medic), isNull);
  });

  test('a pack that fails takes no operator of the region with it', () async {
    packs
      ..fail(RegionCode.kr, operatorFormsPack.id, PackUnavailableReason.network)
      ..fail(RegionCode.kr, previewPack.id, PackUnavailableReason.network);
    final amiya = (await lookup(_amiya))!;
    expect(modules(amiya), [('own', null), ('old', null)]);
    expect(amiya.extrasFailed, isTrue);
    // This one the pack may know, so it is no "not found".
    await expectLater(lookup(_medic), throwsA(isA<PackUnavailableFailure>()));
  });

  test('a form is there without the modules of a region ahead', () async {
    packs.fail(RegionCode.kr, previewPack.id, PackUnavailableReason.network);
    final medic = (await lookup(_medic))!;
    expect(modules(medic), [('medic', null)]);
    expect(medic.extrasFailed, isTrue);
  });

  test('CN has nobody ahead, so its preview pack is not asked for', () async {
    packs.put(RegionCode.cn, operatorFormsPack, _forms);
    final amiya = (await lookup(_amiya, region: RegionCode.cn))!;
    expect(modules(amiya), [('own', null), ('old', null)]);
    expect(amiya.extrasFailed, isFalse);
    expect(packs.loads, ['cn|operator_forms|']);
  });

  test('the view follows the selected region', () async {
    final own = container();
    final entry = operatorLookupProvider(_reserve);
    addTearDown(own.listen(entry, (_, __) {}).close);
    await pumpEventQueue();
    expect(own.read(entry).requireValue!.origin, OperatorOrigin.reserve);
    own.read(regionProvider.notifier).state = RegionCode.jp;
    await pumpEventQueue();
    expect(own.read(entry).requireValue, isNull);
  });
}
