import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operator_list_extras.dart';
import 'package:arknight_nexus/features/operators/operators_list_controller.dart';
import 'package:arknight_nexus/features/shared/operator_favorites.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_forms_pack.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/pack_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import 'operator_forms_fixture.dart';
import 'operators_list_fixture_test.dart';

const _amiya = 'char_002_amiya';
const _guard = 'char_1001_amiya2';
const _medic = 'char_1037_amiya3';
const _shalem = 'char_512_aprot';

class _Service implements OperatorService {
  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async =>
      fixtureOperators();

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

/// Fails until [working] is set.
class _FlakyPacks extends FakePackService {
  bool working = false;

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) {
    if (!working) {
      throw PackUnavailableFailure(
        'offline',
        packId: spec.id,
        reason: PackUnavailableReason.network,
      );
    }
    return super.load(region, spec, shard: shard);
  }
}

FakePackService _packs() =>
    FakePackService()..put(RegionCode.kr, operatorFormsPack, formsFixtureData);

Future<(ProviderContainer, OperatorsListController)> _load({
  PackService? packs,
  UserData data = const UserData(),
}) async {
  final repository = KeyValueUserDataRepository(MemoryKeyValueStore());
  await repository.write(data);
  final container = ProviderContainer(
    overrides: [
      userDataRepositoryProvider.overrideWithValue(repository),
      packServiceProvider.overrideWithValue(packs ?? _packs()),
      operatorServiceProvider.overrideWithValue(_Service()),
      regionReferenceOfProvider
          .overrideWith((ref, _) async => fixtureReference()),
      operatorSearchNamesOfProvider
          .overrideWith((ref, _) async => fixtureSearchNames()),
    ],
  );
  addTearDown(container.dispose);
  container.read(regionProvider.notifier).state = RegionCode.kr;
  final subscription = container.listen(
    operatorsListControllerProvider,
    (_, __) {},
  );
  addTearDown(subscription.close);
  await container.read(regionReferenceOfProvider(RegionCode.kr).future);
  await container.read(operatorSearchNamesOfProvider(RegionCode.kr).future);
  await container.read(operatorFavoritesProvider.future);
  await container.read(accountProfileProvider.future);
  final controller = container.read(operatorsListControllerProvider);
  await controller.load();
  await container.pump();
  return (container, controller);
}

List<String> _ids(Iterable<OperatorSummary> operators) =>
    [for (final operator in operators) operator.id];

void main() {
  const i18n = NexusI18n(RegionCode.kr);

  group('forms of an operator', () {
    test('are no rows of the plain list, whose operator names them', () async {
      final (_, list) = await _load();
      expect(_ids(list.operatorList), isNot(contains(_guard)));
      expect(list.counts.native, 14);
      expect(_ids(list.formsOf(_amiya)), [_guard, _medic]);
      expect(list.formsOf('char_102_texas'), isEmpty);
      expect(list.isForm(_guard), isTrue);
      expect(list.isForm(_amiya), isFalse);
    });

    test('are rows with their class, and counted nowhere', () async {
      final (_, list) = await _load();
      int guards() => list
          .filterOptions(OperatorFilterDimension.profession, i18n)
          .firstWhere((option) => option.value == 'Guard')
          .count;
      final before = guards();
      list.toggleFilterValue(OperatorFilterDimension.profession, 'Guard');
      expect(
        _ids(list.operatorList),
        ['char_4088_hodrer', 'char_293_thorns', _guard],
      );
      expect(list.counts.native, 2);
      expect(guards(), before);

      list
        ..clearFilters()
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Medic');
      expect(_ids(list.operatorList), contains(_medic));
      list.toggleFilterValue(OperatorFilterDimension.rarity, '6');
      expect(_ids(list.operatorList), ['char_003_kalts']);
    });

    test('stay out of a list no class or search narrows', () async {
      final (_, list) = await _load();
      list.toggleFilterValue(OperatorFilterDimension.rarity, '5');
      expect(_ids(list.operatorList), contains(_amiya));
      expect(_ids(list.operatorList), isNot(contains(_guard)));
    });

    test('are found by name, branch and skill', () async {
      final (_, list) = await _load();
      list.setQuery('아미야');
      expect(_ids(list.operatorList), [_amiya, _guard, _medic]);
      expect(list.counts.native, 1);
      list.setQuery('주술 메딕');
      expect(_ids(list.operatorList), [_medic]);
      expect(list.counts.native, 0);
      list.setQuery('영소·분야');
      expect(_ids(list.operatorList), [_guard]);
      expect(
        list.suggestions('amiya', i18n).map((line) => line.value),
        [_amiya, _guard, _medic],
      );
    });

    test('are a favourite with their operator, owned on their own', () async {
      final (_, list) = await _load(
        data: UserData(
          favorites: const [_amiya],
          account: AccountProfile(
            region: 'kr',
            uid: '1',
            nickName: 'Doctor',
            nickNumber: '1',
            level: 1,
            syncedAt: DateTime.utc(2026),
            // The account names a class once its stage is cleared.
            operators: const [
              AccountOperator(operatorId: _amiya, elite: 2, level: 80),
              AccountOperator(operatorId: _guard, elite: 2, level: 80),
            ],
          ),
        ),
      );
      expect(list.favoriteIdOf(_guard), _amiya);
      expect(list.favoriteIdOf(_amiya), _amiya);
      list
        ..setQuery('아미야')
        ..toggleFavoritesOnly();
      expect(_ids(list.operatorList), [_amiya, _guard, _medic]);
      list
        ..toggleFavoritesOnly()
        ..cycleOwned();
      expect(_ids(list.operatorList), [_amiya, _guard]);
    });

    test('of an operator the region lacks are left out', () {
      final extras = OperatorListExtras.of(
        formsFixtureData,
        [
          for (final operator in fixtureOperators())
            if (operator.id != _amiya) operator,
        ],
      );
      expect(extras.forms, isEmpty);
      expect(extras.reserve, hasLength(3));
    });
  });

  group('operators nobody can obtain', () {
    test('are off until the switch, apart from the grid and the counts',
        () async {
      final (_, list) = await _load();
      expect(list.offersReserve, isTrue);
      expect(list.reserveList, isEmpty);
      final before = list.counts;
      final options = list.options.values;

      list.toggleReserve();
      expect(
        _ids(list.reserveList),
        [_shalem, 'char_601_cguard', 'char_504_rguard'],
      );
      expect(_ids(list.operatorList), isNot(contains(_shalem)));
      expect(list.counts, before);
      expect(list.options.values, options);
      // It adds to the list and does not narrow it.
      expect(list.isFiltering, isFalse);
      expect(list.filters.activeCount, 1);

      final chip = list.activeChips(i18n).single;
      expect(chip.id, 'reserve');
      chip.onRemove();
      expect(list.reserveList, isEmpty);
      expect(list.filters.activeCount, 0);
    });

    test('follow the filters and the search, and are never suggested',
        () async {
      final (_, list) = await _load();
      list
        ..toggleReserve()
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Defender');
      expect(_ids(list.reserveList), [_shalem]);
      list
        ..clearFilters()
        ..toggleReserve()
        ..setQuery('샬렘');
      expect(_ids(list.reserveList), [_shalem]);
      expect(list.suggestions('샬렘', i18n), isEmpty);
      expect(list.suggestions('예비 오퍼레이터', i18n), isEmpty);
      list.toggleFavoritesOnly();
      expect(list.reserveList, isEmpty);
    });

    test('a failed pack is said and loaded again', () async {
      final packs = _FlakyPacks()
        ..put(RegionCode.kr, operatorFormsPack, formsFixtureData);
      final (container, list) = await _load(packs: packs);
      expect(list.operatorList, hasLength(14));
      expect(list.reserveFailed, isTrue);
      expect(list.offersReserve, isTrue);
      list.toggleReserve();
      expect(list.reserveList, isEmpty);

      packs.working = true;
      list.retryReserve();
      await container.read(operatorFormsOfProvider(RegionCode.kr).future);
      await container.pump();
      expect(list.reserveFailed, isFalse);
      expect(list.reserveList, hasLength(3));
    });

    test('a region whose data has none offers no switch', () async {
      final (_, list) = await _load(packs: FakePackService());
      expect(list.offersReserve, isFalse);
      list.applyLink(
        OperatorsListLink.parse(const {
          'reserve': ['1'],
        }),
      );
      expect(list.filters.reserve, isFalse);
      expect(list.operatorList, hasLength(14));
    });
  });

  group('address', () {
    test('has the search, every filter, the order and the direction', () async {
      final (_, list) = await _load();
      expect(list.link.location, '/operators');
      list
        ..setQuery('기절 딜러')
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Guard')
        ..toggleFilterValue(OperatorFilterDimension.profession, 'Sniper')
        ..toggleFilterValue(OperatorFilterDimension.subProfession, 'lord')
        ..toggleFilterValue(OperatorFilterDimension.rarity, '6')
        ..toggleFilterValue(OperatorFilterDimension.position, 'MELEE')
        ..toggleFilterValue(OperatorFilterDimension.damage, 'PHYSICAL')
        ..toggleFilterValue(OperatorFilterDimension.recruitTags, '딜러')
        ..toggleFilterValue(OperatorFilterDimension.affiliation, 'iberia')
        ..toggleFilterValue(OperatorFilterDimension.obtain, 'recruit')
        ..toggleFilterValue(OperatorFilterDimension.module, 'X')
        ..toggleFilterValue(OperatorFilterDimension.mechanics, 'ammo')
        ..toggleFilterValue(OperatorFilterDimension.baTags, '기절')
        ..toggleFavoritesOnly()
        ..toggleReserve()
        ..setSort(OperatorSort.maxAtk)
        ..toggleSortDirection();
      final location = list.link.location;
      final read = OperatorsListLink.parse(
        Uri.parse(location).queryParametersAll,
      );
      expect(read.query, '기절 딜러');
      expect(read.filters!.selected, list.filters.selected);
      expect(
        read.filters!.selected.keys,
        containsAll(OperatorFilterDimension.values),
      );
      expect(read.filters!.favoritesOnly, isTrue);
      expect(read.filters!.reserve, isTrue);
      expect(read.sort, OperatorSort.maxAtk);
      expect(read.ascending, isTrue);
      expect(read.location, location);

      final (_, other) = await _load();
      other.applyLink(read);
      expect(other.link.location, location);
      expect(_ids(other.operatorList), _ids(list.operatorList));
    });

    test('a direction without an order, and what is not known', () async {
      final (_, list) = await _load();
      list.toggleSortDirection();
      expect(list.link.location, '/operators?dir=asc');
      list.applyLink(
        OperatorsListLink.parse(const {
          'sort': ['nonsense'],
          'dir': ['sideways'],
          'reserve': ['maybe'],
          'class': ['Wizard', 'medic'],
          'planet': ['x'],
        }),
      );
      expect(list.sort, OperatorSort.release);
      expect(list.filters.reserve, isFalse);
      expect(
        list.filters.of(OperatorFilterDimension.profession),
        {'Medic'},
      );
    });
  });
}
