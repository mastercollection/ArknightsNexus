import 'dart:async';
import 'dart:convert';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/gacha.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operators_list_controller.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/operator_favorites.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/gacha_pack.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import 'operators_list_fixture_test.dart';

class _Service implements OperatorService {
  _Service(this.operators);

  final List<OperatorSummary> operators;

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      operators;

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

/// An account that owns four of the fixture's operators.
AccountProfile _account() => AccountProfile(
      region: 'kr',
      uid: '1',
      nickName: 'Doctor',
      nickNumber: '0001',
      level: 120,
      syncedAt: DateTime.utc(2026),
      operators: const [
        AccountOperator(operatorId: 'char_002_amiya', elite: 2, level: 80),
        AccountOperator(operatorId: 'char_003_kalts', elite: 2, level: 90),
        AccountOperator(operatorId: 'char_102_texas', elite: 1, level: 70),
        AccountOperator(operatorId: 'char_285_medic2', elite: 0, level: 30),
      ],
    );

/// Two more operators KR has not released, trimmed from the same snapshot
/// as the fixture: 莫菲丝 has a status term and 结城理 a team and a term that
/// no released operator has (both also share values with released ones).
const _unreleasedOnlyJson = r'''
[
  {"id":"char_4152_morphs","name":"莫菲丝","codename":"Morpheus","rarity":6,"profession":"Caster","branch":"셰이퍼 캐스터","teams":[],"nations":["빅토리아"],"groups":[],"baTags":["수면","噩梦"],"baApplied":["ba.sleep","ba.nightmare"],"thumbnailHue":33,"releaseOrder":449,"unreleasedSource":"cn","tags":["소환","범위공격"],"facets":{"position":"RANGED","subProfessionId":"soulcaster","nationId":"victoria","damageKind":"MAGICAL","moduleTypes":["X"],"maxHp":1732,"maxAtk":675,"maxDef":138,"maxCost":21,"obtainApproach":"招募寻访","isSummoner":true}},
  {"id":"char_4217_makoto","name":"结城理","codename":"Makoto Yuki","rarity":6,"profession":"Specialist","branch":"인형사","teams":["S.E.E.S."],"nations":[],"groups":[],"baTags":["정지","S.E.E.S.","공포","약점 대미지"],"baApplied":["ba.sluggish","ba.sees","ba.fear","ba.weaknessatk"],"thumbnailHue":21,"releaseOrder":436,"unreleasedSource":"cn","tags":["딜러","쾌속부활","힐링"],"facets":{"position":"MELEE","subProfessionId":"dollkeeper","teamId":"sees","damageKind":"PHYSICAL","moduleTypes":["Y"],"maxHp":2805,"maxAtk":785,"maxDef":305,"maxCost":16,"obtainApproach":"招募寻访","limited":true}}
]
''';

/// The fixture's operators with those of [_unreleasedOnlyJson], newest
/// first.
List<OperatorSummary> _withUnreleasedOnly() => [
      ...fixtureOperators(),
      for (final json in jsonDecode(_unreleasedOnlyJson) as List)
        OperatorSummary.fromJson((json as Map).cast<String, Object?>()),
    ]..sort((a, b) => b.releaseOrder.compareTo(a.releaseOrder));

/// A pack service whose gacha pack comes when the test says so.
class _LatePackService extends FakePackService {
  final gacha = Completer<GachaData>();

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async =>
      await gacha.future as T;
}

class _Loaded {
  _Loaded(this.container, this.controller, this.repository);

  final ProviderContainer container;
  final OperatorsListController controller;
  final KeyValueUserDataRepository repository;
}

/// A loaded list of the fixture's operators.
Future<_Loaded> _load({
  UserData data = const UserData(),
  bool withReference = true,
  bool withNames = true,
  List<OperatorSummary>? operators,
  RegionCode region = RegionCode.kr,
  PackService? packs,
}) async {
  final repository = KeyValueUserDataRepository(MemoryKeyValueStore());
  await repository.write(data);
  final container = ProviderContainer(
    overrides: [
      userDataRepositoryProvider.overrideWithValue(repository),
      packServiceProvider.overrideWithValue(packs ?? FakePackService()),
      operatorServiceProvider.overrideWithValue(
        _Service(operators ?? fixtureOperators()),
      ),
      regionReferenceOfProvider.overrideWith(
        (ref, _) async =>
            withReference ? fixtureReference() : const RegionReference(),
      ),
      operatorSearchNamesOfProvider.overrideWith(
        (ref, _) async => withNames
            ? fixtureSearchNames()
            : const <String, OperatorSearchNames>{},
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(regionProvider.notifier).state = region;
  // The provider is auto-disposed: a page keeps it alive by watching it.
  final subscription = container.listen(
    operatorsListControllerProvider,
    (_, __) {},
  );
  addTearDown(subscription.close);
  await container
      .read(regionReferenceOfProvider(container.read(regionProvider)).future);
  await container.read(
      operatorSearchNamesOfProvider(container.read(regionProvider)).future);
  await container.read(operatorFavoritesProvider.future);
  await container.read(userPrefsProvider.future);
  await container.read(accountProfileProvider.future);
  final controller = container.read(operatorsListControllerProvider);
  await controller.load();
  return _Loaded(container, controller, repository);
}

List<String> _names(Iterable<OperatorSummary> operators) =>
    [for (final operator in operators) operator.name];

void main() {
  const i18n = NexusI18n(RegionCode.kr);

  /// The fixture's released operators, newest first.
  const released = [
    '위셔델',
    '외드레르',
    '리',
    '켈시',
    'Ash',
    '쏜즈',
    '니엔',
    '마젤란',
    'Lancet-2',
    '아미야',
    '엑시아',
    '텍사스',
    '소라',
    '느와르 코르네',
  ];

  test('lists the released operators newest first and the unreleased apart',
      () async {
    final controller = (await _load()).controller;

    expect(controller.isLoading, isFalse);
    expect(controller.errorMessage, isEmpty);
    expect(_names(controller.operatorList), released);
    expect(_names(controller.unreleasedList), ['初旬', '罗兰']);
    expect(controller.counts.native, 14);
    expect(controller.counts.unreleased, 2);
    expect(controller.isFiltering, isFalse);
    expect(controller.filters.activeCount, 0);
    expect(controller.sort, OperatorSort.release);
    expect(controller.sortAscending, isFalse);
  });

  group('options', () {
    test('come in the game\'s order with the values the data has', () async {
      final options = (await _load()).controller.options;
      List<String> values(OperatorFilterDimension dimension) =>
          options.values[dimension]!;

      expect(values(OperatorFilterDimension.rarity), ['6', '5', '2', '1']);
      expect(values(OperatorFilterDimension.profession), [
        'Vanguard',
        'Guard',
        'Defender',
        'Sniper',
        'Caster',
        'Medic',
        'Supporter',
        'Specialist',
      ]);
      expect(values(OperatorFilterDimension.position), ['MELEE', 'RANGED']);
      expect(
        values(OperatorFilterDimension.damage),
        ['PHYSICAL', 'MAGICAL', 'HEAL', 'NONE'],
      );
      expect(
        values(OperatorFilterDimension.obtain),
        ['recruit', 'kernel', 'limited'],
      );
      expect(
        values(OperatorFilterDimension.module),
        ['any', 'none', 'X', 'Y', 'D', 'A'],
      );
      expect(
        values(OperatorFilterDimension.mechanics),
        ['summoner', 'ammo', 'special'],
      );
      // Most frequent first.
      expect(values(OperatorFilterDimension.recruitTags).first, '딜러');
      expect(values(OperatorFilterDimension.baTags).first, '기절');
      expect(options.unreleasedCount, 2);
      expect(options.unreleasedSources, ['CN']);
    });

    test('name branches after the region and list them per profession',
        () async {
      final loaded = await _load();
      final controller = loaded.controller;
      final options = controller.options;

      expect(options.branchesByProfession['Sniper'], {
        'mechanizedrifleman',
        'bombarder',
        'fastshot',
      });
      expect(options.branchNames['fastshot'], '명사수');
      expect(options.professionOf('protector'), 'Defender');
      expect(options.professionOf('nothing'), isNull);

      // No branch is offered before a profession is picked.
      expect(
        controller.filterOptions(OperatorFilterDimension.subProfession, i18n),
        isEmpty,
      );
      expect(
        controller.filterOptions(
          OperatorFilterDimension.subProfession,
          i18n,
          allBranches: true,
        ),
        hasLength(13),
      );
      controller.toggleFilterValue(
        OperatorFilterDimension.profession,
        'Sniper',
      );
      final branches =
          controller.filterOptions(OperatorFilterDimension.subProfession, i18n);
      // In the order of the game's branch table.
      expect(
        [for (final option in branches) option.label],
        ['명사수', '투척수', '阵地射手'],
      );
      expect([for (final option in branches) option.count], [2, 1, 1]);
      expect(branches.every((option) => option.parent == 'Sniper'), isTrue);
    });

    test('build the affiliation tree nation > group > team', () async {
      final options = (await _load()).controller.options;

      expect(
        [
          for (final node in options.affiliations)
            '${'  ' * node.depth}${node.name}',
        ],
        [
          '로도스 아일랜드',
          '  작전팀 A4',
          '염',
          '  염-쉐이',
          '염-용문',
          '  펭귄 로지스틱스',
          '  리 탐정사무소',
          '컬럼비아',
          '  라인 랩',
          '이베리아',
          '빅토리아',
          // A group and a team no nation holds.
          '바벨',
          '레인보우 팀',
        ],
      );
      final byId = {for (final node in options.affiliations) node.id: node};
      expect(byId['lungmen']!.hasChildren, isTrue);
      expect(byId['iberia']!.hasChildren, isFalse);
      expect(byId['penguin']!.parent, 'lungmen');
      expect(byId['lee']!.parent, 'lungmen');
      expect(byId['babel']!.parent, isNull);
    });

    test('build the tree from the operators when the reference is missing',
        () async {
      final options = (await _load(withReference: false)).controller.options;

      // Same shape; without the game's order the names sort.
      final byId = {for (final node in options.affiliations) node.id: node};
      expect(byId['penguin']!.name, '펭귄 로지스틱스');
      expect(byId['penguin']!.parent, 'lungmen');
      expect(byId['penguin']!.depth, 1);
      expect(byId['action4']!.parent, 'rhodes');
      expect(options.affiliations.first.depth, 0);
      expect(options.branchNames['fastshot'], '명사수');
    });

    test('fall back to names for data without ids', () async {
      // What a summary cached before schema 10 or a test double carries.
      const operators = [
        OperatorSummary(
          id: 'char_a',
          name: 'A',
          rarity: 6,
          profession: 'CASTER',
          branch: 'Core',
          thumbnailHue: 0,
          nations: ['Rhodes'],
          teams: ['Team A'],
        ),
        OperatorSummary(
          id: 'char_b',
          name: 'B',
          rarity: 5,
          profession: 'MEDIC',
          branch: 'Physician',
          thumbnailHue: 0,
          nations: ['Rhodes'],
        ),
      ];
      final controller = (await _load(operators: operators)).controller;
      final options = controller.options;

      expect(
        [for (final node in options.affiliations) node.id],
        ['Rhodes', 'Team A'],
      );
      expect(options.values[OperatorFilterDimension.profession], [
        'CASTER',
        'MEDIC',
      ]);
      expect(options.branchNames, {'Core': 'Core', 'Physician': 'Physician'});
      // Nothing to choose between: these groups have no options.
      expect(options.values[OperatorFilterDimension.module], isEmpty);
      expect(options.values[OperatorFilterDimension.position], isEmpty);
      expect(options.values[OperatorFilterDimension.mechanics], isEmpty);

      controller.toggleFilterValue(
        OperatorFilterDimension.affiliation,
        'Team A',
      );
      expect(_names(controller.operatorList), ['A']);
      controller.setFilterValues(OperatorFilterDimension.affiliation, {});
      controller.toggleFilterValue(
        OperatorFilterDimension.subProfession,
        'Physician',
      );
      expect(_names(controller.operatorList), ['B']);
    });
  });

  group('filters', () {
    late OperatorsListController controller;

    setUp(() async {
      controller = (await _load()).controller;
    });

    List<String> pick(OperatorFilterDimension dimension, Set<String> values) {
      controller.clearFilters();
      controller.setFilterValues(dimension, values);
      return _names(controller.operatorList);
    }

    test('rarity lists any of the picked rarities', () {
      expect(
        pick(OperatorFilterDimension.rarity, {'5'}),
        ['아미야', '텍사스', '소라'],
      );
      expect(
        pick(OperatorFilterDimension.rarity, {'1', '2'}),
        ['Lancet-2', '느와르 코르네'],
      );
      expect(controller.isFiltering, isTrue);
      expect(controller.filters.activeCount, 1);
    });

    test('a branch narrows its own profession only', () {
      controller.toggleFilterValue(
        OperatorFilterDimension.profession,
        'Sniper',
      );
      expect(_names(controller.operatorList), ['위셔델', 'Ash', '엑시아']);
      expect(_names(controller.unreleasedList), ['罗兰']);

      controller.toggleFilterValue(
        OperatorFilterDimension.subProfession,
        'fastshot',
      );
      expect(_names(controller.operatorList), ['Ash', '엑시아']);
      expect(controller.unreleasedList, isEmpty);
      // One group: a profession with its branch is one filter.
      expect(controller.filters.activeCount, 1);

      // Another profession stays whole next to the narrowed one.
      controller.toggleFilterValue(OperatorFilterDimension.profession, 'Medic');
      expect(
        _names(controller.operatorList),
        ['켈시', 'Ash', 'Lancet-2', '엑시아'],
      );

      // Dropping the profession drops the branch picked under it.
      controller.toggleFilterValue(
        OperatorFilterDimension.profession,
        'Sniper',
      );
      expect(
        controller.filters.of(OperatorFilterDimension.subProfession),
        isEmpty,
      );
      expect(_names(controller.operatorList), ['켈시', 'Lancet-2']);

      controller.clearFilterDimension(OperatorFilterDimension.profession);
      expect(_names(controller.operatorList), released);
    });

    test('a branch alone (a link) lists just that branch', () {
      expect(
        pick(OperatorFilterDimension.subProfession, {'protector'}),
        ['니엔', '느와르 코르네'],
      );
    });

    test('position and damage kind', () {
      expect(
        pick(OperatorFilterDimension.position, {'MELEE'}),
        ['외드레르', '리', '쏜즈', '니엔', '텍사스', '느와르 코르네'],
      );
      expect(
        pick(OperatorFilterDimension.damage, {'HEAL'}),
        ['켈시', 'Lancet-2'],
      );
      expect(pick(OperatorFilterDimension.damage, {'NONE'}), ['소라']);
      expect(
        pick(OperatorFilterDimension.damage, {'HEAL', 'MAGICAL'}),
        ['켈시', '마젤란', 'Lancet-2', '아미야'],
      );
    });

    test('recruitment tags need every picked tag', () {
      expect(
        pick(OperatorFilterDimension.recruitTags, {'방어형'}),
        ['쏜즈', '니엔'],
      );
      expect(
        pick(OperatorFilterDimension.recruitTags, {'방어형', '딜러'}),
        ['쏜즈'],
      );
    });

    test('an affiliation lists everything under it', () {
      expect(
        pick(OperatorFilterDimension.affiliation, {'lungmen'}),
        ['리', '엑시아', '텍사스', '소라'],
      );
      expect(
        pick(OperatorFilterDimension.affiliation, {'penguin'}),
        ['엑시아', '텍사스', '소라'],
      );
      expect(pick(OperatorFilterDimension.affiliation, {'lee'}), ['리']);
      expect(
        pick(OperatorFilterDimension.affiliation, {'lee', 'iberia'}),
        ['리', '쏜즈'],
      );
      expect(
        pick(OperatorFilterDimension.affiliation, {'babel'}),
        ['위셔델', '외드레르'],
      );
    });

    test('obtain category', () {
      expect(
        pick(OperatorFilterDimension.obtain, {'recruit'}),
        ['켈시', '쏜즈', '마젤란', 'Lancet-2', '엑시아', '텍사스', '느와르 코르네'],
      );
      expect(
        pick(OperatorFilterDimension.obtain, {'kernel'}),
        ['리', '켈시', '쏜즈', '마젤란', '엑시아', '텍사스', '소라'],
      );
      expect(pick(OperatorFilterDimension.obtain, {'limited'}), ['Ash']);
    });

    test('module availability and type', () {
      expect(
        pick(OperatorFilterDimension.module, {'none'}),
        ['Lancet-2', '느와르 코르네'],
      );
      expect(_names(controller.unreleasedList), ['罗兰']);
      expect(pick(OperatorFilterDimension.module, {'any'}), hasLength(12));
      expect(pick(OperatorFilterDimension.module, {'D'}), ['쏜즈']);
      expect(pick(OperatorFilterDimension.module, {'A'}), ['켈시']);
      expect(pick(OperatorFilterDimension.module, {'A', 'D'}), ['켈시', '쏜즈']);
    });

    test('mechanic tags need every picked tag', () {
      expect(
        pick(OperatorFilterDimension.mechanics, {'summoner'}),
        ['위셔델', '켈시', '마젤란'],
      );
      expect(
        pick(OperatorFilterDimension.mechanics, {'ammo'}),
        ['위셔델', 'Ash'],
      );
      expect(
        pick(OperatorFilterDimension.mechanics, {'summoner', 'ammo'}),
        ['위셔델'],
      );
      expect(pick(OperatorFilterDimension.mechanics, {'special'}), ['켈시']);
    });

    test('status terms need every picked term', () {
      expect(
        pick(OperatorFilterDimension.baTags, {'속박'}),
        ['외드레르', '마젤란'],
      );
      expect(
        pick(OperatorFilterDimension.baTags, {'속박', '기절'}),
        ['외드레르'],
      );
    });

    test('dimensions combine', () {
      controller
        ..toggleFilterValue(OperatorFilterDimension.rarity, '6')
        ..toggleFilterValue(OperatorFilterDimension.position, 'RANGED')
        ..toggleFilterValue(OperatorFilterDimension.damage, 'PHYSICAL');
      expect(_names(controller.operatorList), ['위셔델', 'Ash', '엑시아']);
      expect(controller.filters.activeCount, 3);

      controller.clearFilters();
      expect(_names(controller.operatorList), released);
      expect(controller.filters.activeCount, 0);
    });

    test('counts say what picking an option would list', () {
      Map<String, int> counts(OperatorFilterDimension dimension) => {
            for (final option in controller.filterOptions(
              dimension,
              i18n,
              allBranches: true,
            ))
              option.value: option.count,
          };

      // Unreleased operators are in the list, so they count.
      expect(counts(OperatorFilterDimension.rarity), {
        '6': 9,
        '5': 5,
        '2': 1,
        '1': 1,
      });

      controller.toggleFilterValue(
        OperatorFilterDimension.profession,
        'Sniper',
      );
      expect(counts(OperatorFilterDimension.rarity), {
        '6': 3,
        '5': 1,
        '2': 0,
        '1': 0,
      });
      // A group does not narrow its own options.
      expect(counts(OperatorFilterDimension.profession)['Medic'], 3);
      expect(counts(OperatorFilterDimension.profession)['Sniper'], 4);
      expect(counts(OperatorFilterDimension.subProfession)['fastshot'], 2);

      controller
        ..clearFilters()
        ..toggleFilterValue(OperatorFilterDimension.recruitTags, '방어형');
      // Tags are all-of: a second tag counts among the first one's.
      expect(counts(OperatorFilterDimension.recruitTags)['딜러'], 1);
      expect(counts(OperatorFilterDimension.recruitTags)['지원'], 1);
      expect(counts(OperatorFilterDimension.recruitTags)['힐링'], 0);

      controller
        ..clearFilters()
        ..setQuery('펭귄');
      expect(counts(OperatorFilterDimension.rarity)['6'], 1);
      expect(counts(OperatorFilterDimension.rarity)['5'], 2);
    });

    test('active chips name the applied filters and remove them', () {
      controller
        ..setQuery('a')
        ..toggleFilterValue(OperatorFilterDimension.rarity, '6')
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Sniper')
        ..toggleFilterValue(OperatorFilterDimension.subProfession, 'fastshot')
        ..toggleFilterValue(OperatorFilterDimension.affiliation, 'rainbow')
        ..toggleFilterValue(OperatorFilterDimension.mechanics, 'ammo')
        ..toggleFavoritesOnly();

      final chips = controller.activeChips(i18n);
      expect([
        for (final chip in chips) chip.label,
      ], [
        '검색: a',
        '즐겨찾기만',
        '6 ★',
        '스나이퍼',
        '명사수',
        '소속: 레인보우 팀',
        '전투 특징: 탄약류 스킬',
      ]);
      expect({for (final chip in chips) chip.id}, hasLength(chips.length));

      chips.firstWhere((chip) => chip.id == 'favorites').onRemove();
      expect(controller.filters.favoritesOnly, isFalse);
      expect(_names(controller.operatorList), ['Ash']);
      controller
          .activeChips(i18n)
          .firstWhere((chip) => chip.id == 'mechanics-ammo')
          .onRemove();
      expect(
        controller.filters.of(OperatorFilterDimension.mechanics),
        isEmpty,
      );
    });

    test('a group\'s label names its picks', () {
      expect(
        controller.shownFilterValue(OperatorFilterDimension.rarity, i18n),
        isNull,
      );
      controller
        ..toggleFilterValue(OperatorFilterDimension.rarity, '5')
        ..toggleFilterValue(OperatorFilterDimension.rarity, '6');
      // Option order, not tap order.
      expect(
        controller.shownFilterValue(OperatorFilterDimension.rarity, i18n),
        '6 ★ 외 1',
      );
      controller
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Sniper')
        ..toggleFilterValue(OperatorFilterDimension.subProfession, 'fastshot');
      expect(
        controller.shownFilterValue(OperatorFilterDimension.profession, i18n),
        '스나이퍼 외 1',
      );
      controller.toggleFilterValue(OperatorFilterDimension.position, 'MELEE');
      expect(
        controller.shownFilterValue(OperatorFilterDimension.position, i18n),
        '근거리',
      );
    });
  });

  group('sort', () {
    late OperatorsListController controller;

    setUp(() async {
      controller = (await _load()).controller;
    });

    test('by name starts at A and flips', () {
      controller.setSort(OperatorSort.name);
      expect(controller.sortAscending, isTrue);
      final ascending = _names(controller.operatorList);
      expect(
        ascending,
        [...released]..sort((a, b) {
            return a.toLowerCase().compareTo(b.toLowerCase());
          }),
      );
      expect(ascending.first, 'Ash');

      controller.toggleSortDirection();
      expect(_names(controller.operatorList), ascending.reversed);
    });

    test('by rarity keeps the newest first within a rarity', () {
      controller.setSort(OperatorSort.rarity);
      expect(controller.sortAscending, isFalse);
      expect(_names(controller.operatorList), [
        '위셔델',
        '외드레르',
        '리',
        '켈시',
        'Ash',
        '쏜즈',
        '니엔',
        '마젤란',
        '엑시아',
        '아미야',
        '텍사스',
        '소라',
        '느와르 코르네',
        'Lancet-2',
      ]);
      controller.toggleSortDirection();
      expect(
        _names(controller.operatorList).take(3),
        ['Lancet-2', '느와르 코르네', '아미야'],
      );
    });

    test('by profession follows the game\'s class and branch order', () {
      controller.setSort(OperatorSort.profession);
      expect(_names(controller.operatorList), [
        '텍사스',
        '쏜즈',
        '외드레르',
        '니엔',
        '느와르 코르네',
        'Ash',
        '엑시아',
        '위셔델',
        '아미야',
        '켈시',
        'Lancet-2',
        '소라',
        '마젤란',
        '리',
      ]);
      // The tile names the branch for this order.
      expect(
        controller.sortValueLabel(controller.operatorList.first, i18n),
        '척후병',
      );
    });

    test('by a stat lists the highest first and labels the tiles', () {
      controller.setSort(OperatorSort.maxHp);
      expect(
        _names(controller.operatorList).take(3),
        ['외드레르', '니엔', '쏜즈'],
      );
      expect(_names(controller.operatorList).last, 'Lancet-2');
      expect(
        controller.sortValueLabel(controller.operatorList.first, i18n),
        '체력 5,988',
      );

      controller.setSort(OperatorSort.maxAtk);
      expect(_names(controller.operatorList).first, '외드레르');
      controller.setSort(OperatorSort.maxDef);
      expect(_names(controller.operatorList).first, '니엔');
      // The table gives Hoederer no defence at all.
      expect(_names(controller.operatorList).last, '외드레르');

      controller.setSort(OperatorSort.cost);
      expect(_names(controller.operatorList).first, '위셔델');
      controller.toggleSortDirection();
      expect(_names(controller.operatorList).first, 'Lancet-2');
      expect(
        controller.sortValueLabel(controller.operatorList.first, i18n),
        '배치 코스트 3',
      );
      expect(OperatorSort.cost.isStat, isTrue);
      expect(OperatorSort.release.isStat, isFalse);
    });

    test('choosing another order resets the direction', () {
      controller
        ..setSort(OperatorSort.maxHp)
        ..toggleSortDirection();
      expect(controller.sortAscending, isTrue);
      controller.setSort(OperatorSort.rarity);
      expect(controller.sortAscending, isFalse);
    });

    test('the unreleased strip follows the order too', () {
      controller.setSort(OperatorSort.maxAtk);
      expect(_names(controller.unreleasedList), ['罗兰', '初旬']);
    });

    test('the account order needs an account', () {
      expect(controller.sortOptions, isNot(contains(OperatorSort.level)));
      expect(controller.sortOptions, hasLength(8));
    });

    test('regions with Chinese names have no name order', () async {
      // Their names would come out by character code, which is no order a
      // reader knows; the snapshot has nothing to sort them by.
      for (final region in const [RegionCode.cn, RegionCode.tw]) {
        final controller = (await _load(region: region)).controller;
        expect(controller.sortOptions, isNot(contains(OperatorSort.name)));
        expect(controller.sortOptions, hasLength(7));

        // A link written for another region falls back to the list's own.
        controller.applyLink(
          OperatorsListLink.parse(const {
            'sort': ['name'],
            'dir': ['asc'],
          }),
        );
        expect(controller.sort, OperatorSort.release);
        expect(controller.sortAscending, isFalse);
        expect(_names(controller.operatorList), released);
      }
      for (final region in const [RegionCode.jp, RegionCode.en]) {
        final controller = (await _load(region: region)).controller;
        expect(controller.sortOptions, contains(OperatorSort.name));
      }
    });
  });

  group('with an account', () {
    late OperatorsListController controller;

    setUp(() async {
      controller =
          (await _load(data: UserData(account: _account()))).controller;
    });

    test('sorts by elite phase and level, operators not owned last', () {
      expect(controller.sortOptions.last, OperatorSort.level);
      controller.setSort(OperatorSort.level);
      expect(
        _names(controller.operatorList).take(4),
        ['켈시', '아미야', '텍사스', 'Lancet-2'],
      );
      // The rest by rarity, newest first.
      expect(_names(controller.operatorList)[4], '위셔델');

      controller.toggleSortDirection();
      expect(
        _names(controller.operatorList).take(4),
        ['Lancet-2', '텍사스', '아미야', '켈시'],
      );
      expect(_names(controller.operatorList)[4], '위셔델');
    });

    test('filters by ownership', () {
      controller.cycleOwned();
      expect(
        _names(controller.operatorList),
        ['켈시', 'Lancet-2', '아미야', '텍사스'],
      );
      expect(controller.filters.activeCount, 1);
      expect(controller.activeChips(i18n).single.label, '보유');

      controller.cycleOwned();
      expect(controller.operatorList, hasLength(10));
      controller.cycleOwned();
      expect(controller.filters.owned, isNull);
    });
  });

  group('search', () {
    test('lists name matches first, then the chosen order', () async {
      final controller = (await _load()).controller;

      // "스" is in the name 텍사스, in the class 스나이퍼, in 로도스 아일랜드...
      controller.setQuery('스');
      final names = _names(controller.operatorList);
      expect(names.first, '텍사스');
      expect(names, containsAll(['위셔델', 'Ash', '엑시아', '켈시', '아미야']));
      // The rest keeps the list's order.
      expect(names.sublist(1), [
        for (final name in released)
          if (name != '텍사스' && names.contains(name)) name,
      ]);

      // A whole name before names that only contain the text.
      controller.setQuery('a');
      expect(
        _names(controller.operatorList).take(3),
        ['Ash', '아미야', '위셔델'],
      );
      controller.setSort(OperatorSort.name);
      expect(_names(controller.operatorList).take(2), ['Ash', '아미야']);
    });

    test('matches skill and talent names when they are loaded', () async {
      final controller = (await _load()).controller;
      controller.setQuery('데스트레자');
      expect(_names(controller.operatorList), ['쏜즈']);
      controller.setQuery('Mon3tr');
      expect(_names(controller.operatorList), ['켈시']);

      final without = (await _load(withNames: false)).controller;
      without.setQuery('데스트레자');
      expect(without.operatorList, isEmpty);
      // The rest of the search does not wait for them.
      without.setQuery('명사수');
      expect(_names(without.operatorList), ['Ash', '엑시아']);
    });

    test('suggests lines for the text and applies them', () async {
      final controller = (await _load()).controller;

      expect(controller.suggestions('  ', i18n), isEmpty);
      final lines = controller.suggestions('명사수', i18n);
      final branch = lines.singleWhere(
        (line) => line.kind == OperatorSuggestionKind.branch,
      );

      // A branch becomes a filter under its profession; the text is used up.
      controller
        ..setQuery('명사수')
        ..applySuggestion(branch);
      expect(controller.filters.query, isEmpty);
      expect(
        controller.filters.of(OperatorFilterDimension.profession),
        {'Sniper'},
      );
      expect(
        controller.filters.of(OperatorFilterDimension.subProfession),
        {'fastshot'},
      );
      expect(_names(controller.operatorList), ['Ash', '엑시아']);

      // A term adds to the filters.
      final term = controller
          .suggestions('기절', i18n)
          .firstWhere((line) => line.kind == OperatorSuggestionKind.term);
      controller.applySuggestion(term);
      expect(_names(controller.operatorList), ['Ash']);

      // A skill is searched by its name.
      controller.clearFilters();
      final skill = controller
          .suggestions('데스트', i18n)
          .singleWhere((line) => line.kind == OperatorSuggestionKind.skill);
      controller.applySuggestion(skill);
      expect(controller.filters.query, '데스트레자');
      expect(_names(controller.operatorList), ['쏜즈']);
    });

    test('does not suggest operators the preference hides', () async {
      final shown = (await _load()).controller;
      expect(
        [for (final line in shown.suggestions('renature', i18n)) line.label],
        ['初旬'],
      );
      final hidden = (await _load(
        data: const UserData(prefs: UserPrefs(includeUnreleased: false)),
      ))
          .controller;
      expect(hidden.suggestions('renature', i18n), isEmpty);
    });
  });

  group('favourites', () {
    test('favourites-only lists the marked operators', () async {
      final loaded = await _load(
        data: const UserData(favorites: ['char_002_amiya', 'char_456_ash']),
      );
      final controller = loaded.controller;

      controller.toggleFavoritesOnly();
      expect(_names(controller.operatorList), ['Ash', '아미야']);
      expect(controller.isFiltering, isTrue);
      expect(controller.filters.activeCount, 1);

      // A star tapped on a tile updates the list.
      await loaded.container
          .read(operatorFavoritesProvider.notifier)
          .toggle('char_456_ash');
      expect(_names(controller.operatorList), ['아미야']);
      await loaded.container
          .read(operatorFavoritesProvider.notifier)
          .toggle('char_003_kalts');
      expect(_names(controller.operatorList), ['켈시', '아미야']);

      controller.clearFilters();
      expect(controller.filters.favoritesOnly, isFalse);
      expect(_names(controller.operatorList), released);
    });

    test('a star does not move a list that is not filtered by them', () async {
      final loaded = await _load();
      final controller = loaded.controller;
      controller.scrollOffset = 420;
      var notified = 0;
      controller.addListener(() => notified += 1);

      await loaded.container
          .read(operatorFavoritesProvider.notifier)
          .toggle('char_456_ash');
      expect(controller.scrollOffset, 420);
      expect(notified, 0);
    });
  });

  group('unreleased operators', () {
    test('follow the app-wide preference', () async {
      final loaded = await _load(
        data: const UserData(prefs: UserPrefs(includeUnreleased: false)),
      );
      final controller = loaded.controller;

      expect(controller.hideUnreleased, isTrue);
      expect(controller.unreleasedList, isEmpty);
      expect(_names(controller.operatorList), released);
      // Hidden operators offer no option: the branch only 罗兰 has would
      // be a chip that lists nothing.
      controller.toggleFilterValue(
        OperatorFilterDimension.profession,
        'Sniper',
      );
      List<OperatorFilterOption> branches() => controller.filterOptions(
            OperatorFilterDimension.subProfession,
            i18n,
          );
      expect([for (final option in branches()) option.label], ['명사수', '투척수']);
      expect([for (final option in branches()) option.count], [2, 1]);
      // The switch itself stays: it counts the operators it would show.
      expect(controller.options.hasUnreleased, isTrue);
      expect(controller.options.unreleasedCount, 2);
      expect(controller.options.unreleasedSources, ['CN']);

      await controller.toggleHideUnreleased();
      expect(controller.hideUnreleased, isFalse);
      expect(_names(controller.unreleasedList), ['罗兰']);
      expect(
        [for (final option in branches()) option.label],
        ['명사수', '투척수', '阵地射手'],
      );
      controller.clearFilters();
      expect(_names(controller.unreleasedList), ['初旬', '罗兰']);
      expect((await loaded.repository.read()).prefs.includeUnreleased, isTrue);
      expect(loaded.container.read(includeUnreleasedProvider), isTrue);
    });

    test('a value only they have names its source', () async {
      final controller =
          (await _load(operators: _withUnreleasedOnly())).controller;
      OperatorFilterOption option(
        OperatorFilterDimension dimension,
        String value,
      ) =>
          controller
              .filterOptions(dimension, i18n, allBranches: true)
              .singleWhere((option) => option.value == value);

      // The source region's own text, to be shown with the badge.
      final term = option(OperatorFilterDimension.baTags, '噩梦');
      expect(term.unreleasedSource, 'CN');
      expect(term.count, 1);
      final team = option(OperatorFilterDimension.affiliation, 'sees');
      expect(team.label, 'S.E.E.S.');
      expect(team.unreleasedSource, 'CN');
      expect(
        option(OperatorFilterDimension.subProfession, 'mechanizedrifleman')
            .unreleasedSource,
        'CN',
      );
      // What a released operator has too is the region's own.
      for (final (dimension, value) in const [
        (OperatorFilterDimension.baTags, '수면'),
        (OperatorFilterDimension.affiliation, 'rhodes'),
        (OperatorFilterDimension.subProfession, 'fastshot'),
        (OperatorFilterDimension.rarity, '6'),
        (OperatorFilterDimension.module, 'X'),
      ]) {
        expect(option(dimension, value).unreleasedSource, isNull);
      }

      controller.toggleFilterValue(OperatorFilterDimension.baTags, '噩梦');
      expect(controller.operatorList, isEmpty);
      expect(_names(controller.unreleasedList), ['莫菲丝']);
      final chip = controller.activeChips(i18n).single;
      expect(chip.label, '용어 태그: 噩梦');
      expect(chip.unreleasedSource, 'CN');
      controller.clearFilters();

      // The dropdown marks the same lines.
      final lines = controller.suggestions('s.e.e.s', i18n);
      expect(
        [
          for (final line in lines)
            (line.kind, controller.suggestionUnreleasedSource(line)),
        ],
        [
          (OperatorSuggestionKind.term, 'CN'),
          (OperatorSuggestionKind.affiliation, 'CN'),
        ],
      );
      final shared = controller
          .suggestions('수면', i18n)
          .singleWhere((line) => line.kind == OperatorSuggestionKind.term);
      expect(shared.operatorCount, 2);
      expect(controller.suggestionUnreleasedSource(shared), isNull);
      final operator = controller.suggestions('罗兰', i18n).first;
      expect(operator.kind, OperatorSuggestionKind.operator);
      expect(controller.suggestionUnreleasedSource(operator), 'CN');
    });

    test('hiding them takes their values and a pick of one away', () async {
      final loaded = await _load(operators: _withUnreleasedOnly());
      final controller = loaded.controller;
      List<String> values(OperatorFilterDimension dimension) => [
            for (final option
                in controller.filterOptions(dimension, i18n, allBranches: true))
              option.value,
          ];
      expect(values(OperatorFilterDimension.baTags), contains('噩梦'));
      expect(values(OperatorFilterDimension.affiliation), contains('sees'));

      controller
        ..toggleFilterValue(OperatorFilterDimension.baTags, '噩梦')
        ..toggleFilterValue(OperatorFilterDimension.rarity, '6');
      expect(controller.filters.activeCount, 2);

      // Set elsewhere (the settings page): the list follows.
      await loaded.container
          .read(userPrefsProvider.notifier)
          .setIncludeUnreleased(false);
      await loaded.container.pump();
      // The term went with the operators that had it; the other pick stays.
      expect(controller.filters.of(OperatorFilterDimension.baTags), isEmpty);
      expect(controller.filters.of(OperatorFilterDimension.rarity), {'6'});
      expect(controller.filters.activeCount, 1);
      expect(controller.operatorList, hasLength(9));
      expect(controller.options.unreleasedCount, 4);

      expect(values(OperatorFilterDimension.baTags), isNot(contains('噩梦')));
      expect(values(OperatorFilterDimension.baTags), contains('수면'));
      expect(
        values(OperatorFilterDimension.affiliation),
        isNot(contains('sees')),
      );
      expect(
        values(OperatorFilterDimension.subProfession),
        isNot(contains('mechanizedrifleman')),
      );
      // The switch alone leaves no option that lists nothing.
      controller.clearFilters();
      for (final dimension in operatorFilterGroups) {
        expect(
          [
            for (final option in controller.filterOptions(dimension, i18n))
              if (option.count == 0) option.label,
          ],
          isEmpty,
          reason: dimension.name,
        );
      }
    });

    test('the switch is not a filter: a reset keeps it', () async {
      final loaded = await _load();
      final controller = loaded.controller;

      await controller.toggleHideUnreleased();
      expect(controller.hideUnreleased, isTrue);
      expect(controller.filters.activeCount, 0);
      expect(controller.isFiltering, isFalse);
      expect(controller.activeChips(i18n), isEmpty);
      expect((await loaded.repository.read()).prefs.includeUnreleased, isFalse);

      controller
        ..toggleFilterValue(OperatorFilterDimension.rarity, '5')
        ..clearFilters();
      expect(controller.hideUnreleased, isTrue);
      expect(controller.unreleasedList, isEmpty);
    });

    test('a change made elsewhere reaches the list', () async {
      final loaded = await _load();
      final controller = loaded.controller;
      expect(controller.unreleasedList, hasLength(2));

      await loaded.container
          .read(userPrefsProvider.notifier)
          .setIncludeUnreleased(false);
      await loaded.container.pump();
      expect(controller.unreleasedList, isEmpty);
    });

    test('the strip opens while filtering and remembers a choice', () async {
      final controller = (await _load()).controller;
      expect(controller.unreleasedExpanded, isFalse);
      controller.toggleFilterValue(OperatorFilterDimension.rarity, '5');
      expect(controller.unreleasedExpanded, isTrue);
      controller.toggleUnreleasedExpanded();
      expect(controller.unreleasedExpanded, isFalse);
      // A new filter is a new question.
      controller.toggleFilterValue(OperatorFilterDimension.rarity, '6');
      expect(controller.unreleasedExpanded, isTrue);
    });
  });

  group('the headhunting data', () {
    final pack = GachaData(
      recruitOnlyIds: const {'char_285_medic2', 'char_500_noirc'},
      festivalIds: const {'char_1035_wisdel', 'char_2014_nian'},
      collaborationIds: const {'char_456_ash'},
    );
    const obtain = OperatorFilterDimension.obtain;

    test("adds the recruit-only operators and the festivals' limited ones",
        () async {
      final packs = FakePackService()..put(RegionCode.kr, gachaPack, pack);
      final controller = (await _load(packs: packs)).controller;
      await pumpEventQueue();

      expect(
        controller.options.values[obtain],
        ['recruit', 'recruitOnly', 'kernel', 'limited'],
      );
      expect(
        controller.optionLabel(obtain, 'recruitOnly', i18n),
        '공개모집 전용',
      );
      controller.toggleFilterValue(obtain, 'recruitOnly');
      expect(_names(controller.operatorList), ['Lancet-2', '느와르 코르네']);
      controller
        ..toggleFilterValue(obtain, 'recruitOnly')
        ..toggleFilterValue(obtain, 'limited');
      expect(_names(controller.operatorList), ['위셔델', 'Ash', '니엔']);
    });

    test('leaves the list as it was when it is not there', () async {
      final controller = (await _load()).controller;
      await pumpEventQueue();

      expect(
        controller.options.values[obtain],
        ['recruit', 'kernel', 'limited'],
      );
      controller.toggleFilterValue(obtain, 'limited');
      expect(_names(controller.operatorList), ['Ash']);
    });

    test('may come after a link that filters by it', () async {
      final packs = _LatePackService();
      final controller = (await _load(packs: packs)).controller;
      controller.applyLink(
        OperatorsListLink.parse(const {
          'obtain': ['recruitonly'],
        }),
      );

      // Not known yet: the pick stays and hides nobody.
      expect(controller.filters.of(obtain), {'recruitOnly'});
      expect(_names(controller.operatorList), released);

      packs.gacha.complete(pack);
      await pumpEventQueue();
      expect(controller.filters.of(obtain), {'recruitOnly'});
      expect(_names(controller.operatorList), ['Lancet-2', '느와르 코르네']);
    });

    test('that never comes drops the pick of such a link', () async {
      final packs = _LatePackService();
      final controller = (await _load(packs: packs)).controller;
      controller.applyLink(
        OperatorsListLink.parse(const {
          'obtain': ['recruitOnly'],
        }),
      );

      packs.gacha.completeError(
        const PackUnavailableFailure(
          'gone',
          packId: 'gacha',
          reason: PackUnavailableReason.network,
        ),
      );
      await pumpEventQueue();
      expect(controller.filters.of(obtain), isEmpty);
      expect(_names(controller.operatorList), released);
    });
  });

  group('OperatorsListLink', () {
    test('reads the address of a filtered list', () {
      final link = OperatorsListLink.parse(
        Uri.parse(
          '/operators?q=ash&class=Sniper&class=Medic&branch=fastshot'
          '&rarity=6&position=RANGED&damage=PHYSICAL&tag=%EB%94%9C%EB%9F%AC'
          '&power=rainbow&obtain=limited&module=X&mech=ammo&term=%EA%B8%B0'
          '%EC%A0%88&fav=1&owned=0&sort=maxAtk&dir=asc&utm=x',
        ).queryParametersAll,
      );
      final filters = link.filters!;

      expect(link.query, 'ash');
      expect(filters.query, 'ash');
      expect(
        filters.of(OperatorFilterDimension.profession),
        {'Sniper', 'Medic'},
      );
      expect(filters.of(OperatorFilterDimension.subProfession), {'fastshot'});
      expect(filters.of(OperatorFilterDimension.rarity), {'6'});
      expect(filters.of(OperatorFilterDimension.position), {'RANGED'});
      expect(filters.of(OperatorFilterDimension.damage), {'PHYSICAL'});
      expect(filters.of(OperatorFilterDimension.recruitTags), {'딜러'});
      expect(filters.of(OperatorFilterDimension.affiliation), {'rainbow'});
      expect(filters.of(OperatorFilterDimension.obtain), {'limited'});
      expect(filters.of(OperatorFilterDimension.module), {'X'});
      expect(filters.of(OperatorFilterDimension.mechanics), {'ammo'});
      expect(filters.of(OperatorFilterDimension.baTags), {'기절'});
      expect(filters.favoritesOnly, isTrue);
      expect(filters.owned, isFalse);
      expect(link.sort, OperatorSort.maxAtk);
      expect(link.ascending, isTrue);
    });

    test('an address without list parameters asks for nothing', () {
      expect(OperatorsListLink.parse(const {}).isEmpty, isTrue);
      final link = OperatorsListLink.parse(const {
        'sort': ['nonsense'],
        'dir': ['sideways'],
        'owned': ['maybe'],
        'class': ['  '],
      });
      expect(link.isEmpty, isTrue);
      // Only a search: the list keeps its filters.
      final search = OperatorsListLink.parse(const {
        'q': ['amiya'],
      });
      expect(search.query, 'amiya');
      expect(search.filters, isNull);
    });

    test('builds an address that reads back the same', () {
      final filters =
          const OperatorFilters(query: '기절', favoritesOnly: true).withSelection(
        OperatorFilterDimension.profession,
        {'Guard'},
      ).withSelection(OperatorFilterDimension.recruitTags, {
        '딜러',
        '방어형',
      }).withSelection(OperatorFilterDimension.affiliation, {'iberia'});
      final location = OperatorsListLink.of(
        filters: filters,
        sort: OperatorSort.maxHp,
        ascending: false,
      ).location;

      expect(location, startsWith('/operators?'));
      final back = OperatorsListLink.parse(
        Uri.parse(location).queryParametersAll,
      );
      expect(back.query, '기절');
      expect(back.filters!.favoritesOnly, isTrue);
      expect(back.filters!.owned, isNull);
      for (final dimension in OperatorFilterDimension.values) {
        expect(back.filters!.of(dimension), filters.of(dimension));
      }
      expect(back.sort, OperatorSort.maxHp);
      expect(back.ascending, isFalse);
      expect(OperatorsListLink.of().location, '/operators');
    });

    test('applies to the list', () async {
      final controller = (await _load()).controller;
      controller.toggleFilterValue(OperatorFilterDimension.rarity, '5');

      // A search alone keeps the filters.
      controller.applyLink(
        OperatorsListLink.parse(const {
          'q': ['텍사스'],
        }),
      );
      expect(controller.filters.of(OperatorFilterDimension.rarity), {'5'});
      expect(_names(controller.operatorList), ['텍사스']);

      // Filters replace the ones the list had, and its search.
      controller.applyLink(
        OperatorsListLink.parse(const {
          'class': ['Guard'],
          'sort': ['maxHp'],
        }),
      );
      expect(controller.filters.query, isEmpty);
      expect(controller.filters.of(OperatorFilterDimension.rarity), isEmpty);
      expect(controller.sort, OperatorSort.maxHp);
      expect(controller.sortAscending, isFalse);
      expect(_names(controller.operatorList), ['외드레르', '쏜즈']);

      controller.applyLink(
        OperatorsListLink.parse(const {
          'dir': ['asc'],
        }),
      );
      expect(_names(controller.operatorList), ['쏜즈', '외드레르']);

      var notified = 0;
      controller.addListener(() => notified += 1);
      controller.applyLink(const OperatorsListLink());
      controller.applyLink(
        OperatorsListLink.parse(const {
          'power': ['babel'],
        }),
        notify: false,
      );
      expect(notified, 0);
      // Still by HP, lowest first.
      expect(_names(controller.operatorList), ['위셔델', '외드레르']);
    });

    test('takes the values as the data spells them', () async {
      final controller = (await _load()).controller;
      controller.applyLink(
        OperatorsListLink.parse(const {
          'power': ['BABEL', 'nowhere'],
          'rarity': ['6', '9'],
        }),
      );
      // A value in another case is the data's own; one that no operator
      // has would list nothing and show no option to take it off.
      expect(controller.filters.of(OperatorFilterDimension.affiliation), {
        'babel',
      });
      expect(controller.filters.of(OperatorFilterDimension.rarity), {'6'});
      expect(_names(controller.operatorList), ['위셔델', '외드레르']);
      expect(controller.activeChips(i18n), hasLength(2));
    });

    test('a link read before the list loaded is checked once it has', () async {
      final repository = KeyValueUserDataRepository(MemoryKeyValueStore());
      final container = ProviderContainer(
        overrides: [
          userDataRepositoryProvider.overrideWithValue(repository),
          packServiceProvider.overrideWithValue(FakePackService()),
          operatorServiceProvider.overrideWithValue(
            _Service(fixtureOperators()),
          ),
          regionReferenceOfProvider.overrideWith(
            (ref, _) async => fixtureReference(),
          ),
          operatorSearchNamesOfProvider.overrideWith(
            (ref, _) async => const <String, OperatorSearchNames>{},
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        operatorsListControllerProvider,
        (_, __) {},
      );
      addTearDown(subscription.close);
      final controller = container.read(operatorsListControllerProvider);
      controller.applyLink(
        OperatorsListLink.parse(const {
          'class': ['GUARD', 'pilot'],
        }),
        notify: false,
      );
      await container.read(
          regionReferenceOfProvider(container.read(regionProvider)).future);
      await controller.load();

      expect(controller.filters.of(OperatorFilterDimension.profession), {
        'Guard',
      });
      expect(_names(controller.operatorList), ['외드레르', '쏜즈']);
    });

    /// The loaded list while its account is still being read; [account] ends
    /// the read. A [link] is applied before the load, as a page opened at the
    /// link's address does.
    Future<OperatorsListController> beforeAccount(
      Completer<AccountProfile?> account, {
      Map<String, List<String>> link = const {},
    }) async {
      final container = ProviderContainer(
        overrides: [
          userDataRepositoryProvider.overrideWithValue(
            KeyValueUserDataRepository(MemoryKeyValueStore()),
          ),
          operatorServiceProvider.overrideWithValue(
            _Service(fixtureOperators()),
          ),
          regionReferenceOfProvider.overrideWith(
            (ref, _) async => fixtureReference(),
          ),
          operatorSearchNamesOfProvider.overrideWith(
            (ref, _) async => const <String, OperatorSearchNames>{},
          ),
          accountProfileProvider.overrideWith((ref) => account.future),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        operatorsListControllerProvider,
        (_, __) {},
      );
      addTearDown(subscription.close);
      final controller = container.read(operatorsListControllerProvider);
      controller.applyLink(OperatorsListLink.parse(link), notify: false);
      await controller.load();
      return controller;
    }

    Future<OperatorsListController> linkedBeforeAccount(
      Completer<AccountProfile?> account,
    ) async {
      final controller = await beforeAccount(
        account,
        link: const {
          'sort': ['level'],
          'dir': ['asc'],
          'owned': ['1'],
        },
      );
      // Still unread: what the link asked of the account is kept.
      expect(controller.sort, OperatorSort.level);
      expect(controller.sortAscending, isTrue);
      expect(controller.sortOptions, contains(OperatorSort.level));
      expect(controller.filters.owned, isTrue);
      return controller;
    }

    test('the account\'s order and filter wait for the account', () async {
      final account = Completer<AccountProfile?>();
      final controller = await linkedBeforeAccount(account);
      var notified = 0;
      controller.addListener(() => notified += 1);

      account.complete(_account());
      await pumpEventQueue();
      expect(notified, greaterThan(0));
      expect(controller.sort, OperatorSort.level);
      expect(controller.sortAscending, isTrue);
      expect(controller.filters.owned, isTrue);
      expect(
        _names(controller.operatorList),
        ['Lancet-2', '텍사스', '아미야', '켈시'],
      );
    });

    test('without an account they are dropped, not kept unseen', () async {
      final account = Completer<AccountProfile?>();
      final controller = await linkedBeforeAccount(account);
      var notified = 0;
      controller.addListener(() => notified += 1);

      account.complete(null);
      await pumpEventQueue();
      expect(notified, greaterThan(0));
      expect(controller.sort, OperatorSort.release);
      expect(controller.sortAscending, isFalse);
      expect(controller.sortOptions, isNot(contains(OperatorSort.level)));
      // No filter that the panel has no control for.
      expect(controller.filters.owned, isNull);
      expect(controller.filters.activeCount, 0);
      expect(controller.activeChips(i18n), isEmpty);
      expect(_names(controller.operatorList), released);
    });

    test('a list that asked nothing of the account keeps its place', () async {
      final account = Completer<AccountProfile?>();
      final controller = await beforeAccount(account);
      controller
        ..scrollOffset = 120
        ..toggleUnreleasedExpanded();
      expect(controller.unreleasedExpanded, isTrue);

      account.complete(null);
      await pumpEventQueue();
      expect(controller.scrollOffset, 120);
      expect(controller.unreleasedExpanded, isTrue);
    });

    test('an account that is removed takes its order and filter along',
        () async {
      final loaded = await _load(data: UserData(account: _account()));
      final controller = loaded.controller
        ..setSort(OperatorSort.level)
        ..cycleOwned();
      expect(controller.operatorList, hasLength(4));

      await loaded.container.read(userDataServiceProvider).clearAccount();
      loaded.container.invalidate(accountProfileProvider);
      await loaded.container.read(accountProfileProvider.future);
      await pumpEventQueue();
      expect(controller.sort, OperatorSort.release);
      expect(controller.filters.owned, isNull);
      expect(_names(controller.operatorList), released);
    });
  });

  test('paging restarts when the filters change', () async {
    final operators = [
      for (var index = 0; index < 80; index += 1)
        OperatorSummary(
          id: 'char_$index',
          name: 'Operator $index',
          rarity: index.isEven ? 6 : 5,
          profession: 'Guard',
          branch: '',
          thumbnailHue: 0,
          releaseOrder: 80 - index,
        ),
    ];
    final controller = (await _load(operators: operators)).controller;

    expect(controller.visibleCount, operatorsInitialCount);
    expect(controller.hasMore, isTrue);
    controller
      ..loadMore()
      ..scrollOffset = 900;
    expect(controller.visibleCount, operatorsInitialCount + operatorsBatchSize);

    controller.toggleFilterValue(OperatorFilterDimension.rarity, '6');
    expect(controller.operatorList, hasLength(40));
    expect(controller.visibleCount, operatorsInitialCount);
    expect(controller.scrollOffset, 0);
  });
}
