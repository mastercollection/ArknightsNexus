import 'dart:convert';

import 'package:arknight_nexus/app/app.dart';
import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/router.dart';
import 'package:arknight_nexus/core/storage/key_value_store.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/sync_status.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/operators/operator_detail_screen.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/operators/operators_filters.dart';
import 'package:arknight_nexus/features/operators/operators_list_view.dart';
import 'package:arknight_nexus/features/operators/operators_screen.dart';
import 'package:arknight_nexus/features/search/search_entry.dart';
import 'package:arknight_nexus/features/shared/operator_search.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/key_value_user_data_repository.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/region_readiness.dart';
import 'package:arknight_nexus/services/region_sync_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import 'operators_list_fixture_test.dart';

const _phone = Size(390, 844);
const _pc = Size(1440, 900);

/// An operator KR has not released, trimmed from the same snapshot as the
/// fixture: its second status term and nothing else of it is unknown to the
/// released operators.
const _morpheusJson = r'''
{"id":"char_4152_morphs","name":"莫菲丝","codename":"Morpheus","rarity":6,"profession":"Caster","branch":"셰이퍼 캐스터","teams":[],"nations":["빅토리아"],"groups":[],"baTags":["수면","噩梦"],"baApplied":["ba.sleep","ba.nightmare"],"thumbnailHue":33,"releaseOrder":449,"unreleasedSource":"cn","tags":["소환","범위공격"],"facets":{"position":"RANGED","subProfessionId":"soulcaster","nationId":"victoria","damageKind":"MAGICAL","moduleTypes":["X"],"maxHp":1732,"maxAtk":675,"maxDef":138,"maxCost":21,"obtainApproach":"招募寻访","isSummoner":true}}
''';

/// The fixture's operators with [_morpheusJson], newest first.
List<OperatorSummary> _withMorpheus() => [
      ...fixtureOperators(),
      OperatorSummary.fromJson(
        (jsonDecode(_morpheusJson) as Map).cast<String, Object?>(),
      ),
    ]..sort((a, b) => b.releaseOrder.compareTo(a.releaseOrder));

/// The fixture's operators; a detail is the summary with empty pages.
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
  ) async {
    for (final operator in operators) {
      if (operator.id == operatorId) {
        return OperatorDetail(
          id: operator.id,
          name: operator.name,
          codename: operator.codename,
          rarity: operator.rarity,
          profession: operator.profession,
          branch: operator.branch,
          thumbnailHue: operator.thumbnailHue,
          unreleasedSource: operator.unreleasedSource,
          quote: '',
          archetypeDescription: '',
        );
      }
    }
    return null;
  }
}

class _Sync implements RegionSyncService {
  @override
  Future<SyncResult> ensureRegionFresh(RegionCode region) async =>
      const SyncResult(
        region: RegionCode.kr,
        sourceRevision: 'main',
        sourceVersion: 'test',
        updatedAt: '2026-05-17T00:00:00Z',
        operatorCount: 16,
        status: 'success',
      );

  @override
  Future<RegionSyncStatus?> getRegionSyncStatus(RegionCode region) async =>
      null;

  @override
  Future<Map<String, String>> getRegionStageCodes(RegionCode region) async =>
      const {};

  @override
  Future<Map<String, String>> getRegionTerms(RegionCode region) async =>
      const {};

  @override
  Stream<SyncStatus> syncRegion(RegionCode region) async* {}
}

/// An account that owns two of the fixture's operators.
AccountProfile _account() => AccountProfile(
      region: 'kr',
      uid: '1',
      nickName: 'Doctor',
      nickNumber: '0001',
      level: 120,
      syncedAt: DateTime.utc(2026),
      operators: const [
        AccountOperator(operatorId: 'char_002_amiya', elite: 2, level: 80),
        AccountOperator(operatorId: 'char_102_texas', elite: 1, level: 70),
      ],
    );

/// The app at [location] with the fixture's operators; returns the stored
/// user data.
Future<KeyValueUserDataRepository> _pump(
  WidgetTester tester, {
  required Size size,
  String location = '/operators',
  UserData data = const UserData(),
  List<OperatorSummary>? operators,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

  final repository = KeyValueUserDataRepository(MemoryKeyValueStore());
  await repository.write(data);
  final sync = _Sync();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        regionReadinessProvider.overrideWithValue(
          RegionReadiness(sync, NoopAppLogger()),
        ),
        regionSyncServiceProvider.overrideWithValue(sync),
        regionCacheRepositoryProvider.overrideWithValue(
          MemoryRegionCacheRepository(),
        ),
        operatorServiceProvider.overrideWithValue(
          _Service(operators ?? fixtureOperators()),
        ),
        userDataServiceProvider.overrideWithValue(UserDataService(repository)),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        regionReferenceOfProvider
            .overrideWith((ref, _) async => fixtureReference()),
        operatorSearchNamesOfProvider.overrideWith(
          (ref, _) async => fixtureSearchNames(),
        ),
        packServiceProvider.overrideWithValue(FakePackService()),
        searchEnabledProvider.overrideWithValue(false),
      ],
      child: const ArknightNexusApp(),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Finder _tile(String id) => find.byKey(ValueKey('operator-tile-$id'));

Finder _star(String id) => find.byKey(ValueKey('operator-favorite-$id'));

Finder _group(String name) =>
    find.byKey(ValueKey('operators-filter-group-$name'));

/// The chip of a filter group's option, by its label.
Finder _option(String group, String label) => find.descendant(
      of: find.byKey(ValueKey('operators-filter-options-$group')),
      matching: find.widgetWithText(RdChip, label),
    );

/// A branch chip under its profession.
Finder _branch(String profession, String label) => find.descendant(
      of: find.byKey(ValueKey('operators-filter-branches-$profession')),
      matching: find.widgetWithText(RdChip, label),
    );

Finder _affiliation(String id) =>
    find.byKey(ValueKey('operators-filter-affiliation-$id'));

Finder get _searchField => find.descendant(
      of: find.byType(OperatorsSearchField),
      matching: find.byType(TextField),
    );

/// The released tiles in reading order.
List<String> _tileNames(WidgetTester tester) {
  final tiles = tester.widgetList<OperatorTile>(find.byType(OperatorTile));
  return [for (final tile in tiles) tile.operator.name];
}

/// Opens every filter group that starts folded.
Future<void> _openGroups(WidgetTester tester) async {
  for (final name in const [
    'position',
    'damage',
    'recruit-tags',
    'affiliation',
    'obtain',
    'module',
    'mechanics',
    'ba-tags',
  ]) {
    final header =
        find.descendant(of: _group(name), matching: find.byType(InkWell)).first;
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
  }
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// Opens one filter group of the sidebar or the all-filters sheet.
Future<void> _openGroup(WidgetTester tester, String name) async {
  final header =
      find.descendant(of: _group(name), matching: find.byType(InkWell)).first;
  await _show(tester, header);
  await tester.tap(header);
  await tester.pumpAndSettle();
}

/// The unreleased badges inside [of], by their labels.
List<String> _badges(WidgetTester tester, Finder of) => [
      for (final badge in tester.widgetList<UnreleasedBadge>(
        find.descendant(of: of, matching: find.byType(UnreleasedBadge)),
      ))
        badge.label,
    ];

void main() {
  group('filter groups', () {
    testWidgets('PC sidebar offers every group with the game\'s terms',
        (tester) async {
      await _pump(tester, size: _pc);
      await _openGroups(tester);
      expect(tester.takeException(), isNull);

      expect(_option('position', '근거리'), findsOneWidget);
      expect(_option('position', '원거리'), findsOneWidget);
      expect(_option('damage', '물리'), findsOneWidget);
      expect(_option('damage', '마법'), findsOneWidget);
      expect(_option('recruit-tags', '힐링'), findsOneWidget);
      expect(_option('obtain', '공개모집'), findsOneWidget);
      expect(_option('obtain', '커널 헤드헌팅'), findsOneWidget);
      expect(_option('obtain', '한정'), findsOneWidget);
      expect(_option('module', '모듈 있음'), findsOneWidget);
      expect(_option('module', 'X 모듈'), findsOneWidget);
      expect(_option('mechanics', '탄약류 스킬'), findsOneWidget);
      expect(_option('mechanics', '특별 한정 배지'), findsOneWidget);
      expect(_option('ba-tags', '기절'), findsOneWidget);
      // What the app derives says so.
      expect(
        find.descendant(
          of: _group('mechanics'),
          matching: find.textContaining('공식 분류가 아닙니다'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _group('damage'),
          matching: find.text('세부 직군의 공격 유형 기준입니다.'),
        ),
        findsOneWidget,
      );

      // Melee operators that came from the kernel pool.
      await _show(tester, _option('position', '근거리'));
      await tester.tap(_option('position', '근거리'));
      await tester.pumpAndSettle();
      await _show(tester, _option('obtain', '커널 헤드헌팅'));
      await tester.tap(_option('obtain', '커널 헤드헌팅'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['리', '쏜즈', '텍사스']);

      // The header names each filter; a chip takes its own filter off.
      expect(
        find.byKey(const ValueKey('operators-chip-position-MELEE')),
        findsOneWidget,
      );
      await tester
          .tap(find.byKey(const ValueKey('operators-chip-obtain-kernel')));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['외드레르', '리', '쏜즈', '니엔', '텍사스', '느와르 코르네']);
    });

    testWidgets('phone sheet holds the same groups', (tester) async {
      await _pump(tester, size: _phone);
      await tester.tap(find.byKey(const Key('operators-filter-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operators-filters-sheet')), findsOneWidget);
      await _openGroups(tester);
      expect(tester.takeException(), isNull);

      // Summoners that have an ammo skill.
      await _show(tester, _option('mechanics', '소환물'));
      await tester.tap(_option('mechanics', '소환물'));
      await tester.pumpAndSettle();
      await tester.tap(_option('mechanics', '탄약류 스킬'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['위셔델']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a class opens its branches', (tester) async {
      await _pump(tester, size: _pc);
      // No branches before a class is picked.
      expect(
        find.byKey(const ValueKey('operators-filter-branches-Sniper')),
        findsNothing,
      );
      await tester.tap(_option('profession', '스나이퍼'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['위셔델', 'Ash', '엑시아']);
      expect(find.text('스나이퍼 세부 직군'), findsOneWidget);
      expect(_branch('Sniper', '투척수'), findsOneWidget);
      // An unreleased branch keeps the name of its source.
      expect(_branch('Sniper', '阵地射手'), findsOneWidget);
      // Branches of other classes stay away.
      expect(find.widgetWithText(RdChip, '대검사'), findsNothing);

      await tester.tap(_branch('Sniper', '명사수'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['Ash', '엑시아']);

      // A second class lists all of its operators next to the branch.
      await tester.tap(_option('profession', '가드'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['외드레르', 'Ash', '쏜즈', '엑시아']);
      expect(_branch('Guard', '대검사'), findsOneWidget);
    });

    testWidgets('phone: the class chip opens classes and branches',
        (tester) async {
      await _pump(tester, size: _phone);
      final chip = find.byKey(const Key('operators-filter-profession'));
      await _show(tester, chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(_option('profession', '메딕'));
      await tester.pumpAndSettle();
      await tester.tap(_branch('Medic', '메딕'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('operators-filter-sheet-apply')));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['켈시', 'Lancet-2']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the affiliation tree folds groups under their nation',
        (tester) async {
      await _pump(tester, size: _pc);
      final header = find
          .descendant(of: _group('affiliation'), matching: find.byType(InkWell))
          .first;
      await _show(tester, header);
      await tester.tap(header);
      await tester.pumpAndSettle();

      expect(_affiliation('lungmen'), findsOneWidget);
      expect(_affiliation('penguin'), findsNothing);
      final toggle = find.byKey(
        const ValueKey('operators-filter-affiliation-toggle-lungmen'),
      );
      await _show(tester, toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(_affiliation('penguin'), findsOneWidget);
      expect(_affiliation('lee'), findsOneWidget);
      // A group sits further in than its nation.
      expect(
        tester.getTopLeft(find.text('펭귄 로지스틱스')).dx,
        greaterThan(tester.getTopLeft(find.text('염-용문')).dx),
      );

      await tester.tap(_affiliation('penguin'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['엑시아', '텍사스', '소라']);
      // The nation lists everything under it.
      await tester.tap(_affiliation('penguin'));
      await tester.pumpAndSettle();
      await tester.tap(_affiliation('lungmen'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['리', '엑시아', '텍사스', '소라']);
    });
  });

  group('values of unreleased operators', () {
    testWidgets('PC: source text under the badge, gone with the switch',
        (tester) async {
      await _pump(tester, size: _pc, operators: _withMorpheus());
      await _openGroup(tester, 'ba-tags');
      // A term 莫菲丝 shares with a released operator is the region's own.
      expect(_option('ba-tags', '수면'), findsOneWidget);
      expect(_option('ba-tags', '噩梦'), findsOneWidget);
      expect(_badges(tester, _group('ba-tags')), ['미실장 · CN']);
      // The badge stands over the values it marks.
      expect(
        tester
            .getTopLeft(
              find.descendant(
                of: _group('ba-tags'),
                matching: find.byType(UnreleasedBadge),
              ),
            )
            .dy,
        lessThan(tester.getTopLeft(_option('ba-tags', '噩梦')).dy),
      );
      expect(_badges(tester, _group('rarity')), isEmpty);

      await _show(tester, _option('ba-tags', '噩梦'));
      await tester.tap(_option('ba-tags', '噩梦'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester), isEmpty);
      final chip = find.byKey(const ValueKey('operators-chip-ba-tags-噩梦'));
      expect(chip, findsOneWidget);
      expect(_badges(tester, chip), ['CN']);

      // Hidden operators offer no value, and the pick goes with them.
      final hide =
          find.byKey(const ValueKey('operators-filter-hide-unreleased'));
      await _show(tester, hide);
      await tester.tap(hide);
      await tester.pumpAndSettle();
      expect(_option('ba-tags', '噩梦'), findsNothing);
      expect(_option('ba-tags', '수면'), findsOneWidget);
      expect(_badges(tester, _group('ba-tags')), isEmpty);
      expect(chip, findsNothing);
      expect(_tileNames(tester).first, '위셔델');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a branch and a nation of theirs carry the badge',
        (tester) async {
      await _pump(tester, size: _pc);
      await tester.tap(_option('profession', '스나이퍼'));
      await tester.pumpAndSettle();
      final branches =
          find.byKey(const ValueKey('operators-filter-branches-Sniper'));
      expect(_branch('Sniper', '阵地射手'), findsOneWidget);
      expect(_badges(tester, branches), ['미실장 · CN']);

      // In the fixture only the two unreleased operators are of Victoria.
      await _openGroup(tester, 'affiliation');
      await _show(tester, _affiliation('victoria'));
      expect(_badges(tester, _affiliation('victoria')), ['CN']);
      expect(_badges(tester, _affiliation('rhodes')), isEmpty);
    });

    testWidgets('phone: a suggested term of theirs carries the badge',
        (tester) async {
      await _pump(tester, size: _phone, operators: _withMorpheus());
      await tester.tap(_searchField);
      await tester.enterText(_searchField, '噩');
      await tester.pumpAndSettle();
      final line = find.byKey(const ValueKey('operators-suggestion-term-噩梦'));
      expect(line, findsOneWidget);
      expect(_badges(tester, line), ['CN']);
      // The group's own name in every language, not one of two.
      expect(
        find.descendant(of: line, matching: find.textContaining('용어 태그')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('sort', () {
    testWidgets('PC control orders the grid and labels the tiles',
        (tester) async {
      await _pump(tester, size: _pc);
      expect(_tileNames(tester).first, '위셔델');
      expect(find.byKey(const Key('operators-sort-note')), findsNothing);

      await tester.tap(find.byKey(const Key('operators-sort')));
      await tester.pumpAndSettle();
      // No account: nothing to order by level.
      expect(find.text('정예화·레벨'), findsNothing);
      await tester.tap(find.text('체력').last);
      await tester.pumpAndSettle();
      expect(_tileNames(tester).take(3), ['외드레르', '니엔', '쏜즈']);
      expect(find.text('체력 5,988'), findsOneWidget);
      // The numbers are the table's: no trust, potential or modules.
      expect(find.byKey(const Key('operators-sort-note')), findsOneWidget);

      await tester.tap(find.byKey(const Key('operators-sort-direction')));
      await tester.pumpAndSettle();
      expect(_tileNames(tester).first, 'Lancet-2');
      expect(tester.takeException(), isNull);
    });

    testWidgets('phone sheet picks the order and its direction',
        (tester) async {
      await _pump(tester, size: _phone);
      await tester.tap(find.byKey(const Key('operators-sort-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operators-sort-sheet')), findsOneWidget);
      await tester.tap(find.text('이름'));
      await tester.pumpAndSettle();
      expect(_tileNames(tester).first, 'Ash');
      await tester.tap(find.text('내림차순'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operators-sort-sheet')), findsNothing);
      expect(_tileNames(tester).first, '텍사스');
      expect(tester.takeException(), isNull);
    });

    testWidgets('an account adds the level order and the ownership filter',
        (tester) async {
      await _pump(
        tester,
        size: _pc,
        data: UserData(account: _account()),
      );
      expect(
        find.byKey(const Key('operators-filter-owned-segments')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('operators-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('정예화·레벨').last);
      await tester.pumpAndSettle();
      expect(_tileNames(tester).take(2), ['아미야', '텍사스']);
    });

    testWidgets('a region with Chinese names offers no name order',
        (tester) async {
      await _pump(tester, size: _phone);
      ProviderScope.containerOf(tester.element(find.byType(OperatorsScreen)))
          .read(regionProvider.notifier)
          .state = RegionCode.cn;
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('operators-sort-button')));
      await tester.pumpAndSettle();
      const i18n = NexusI18n(RegionCode.cn);
      final sheet = find.byKey(const Key('operators-sort-sheet'));
      Finder order(String key) =>
          find.descendant(of: sheet, matching: find.text(i18n.t(key)));
      expect(order('rd.operators.list2.sort.release'), findsOneWidget);
      expect(order('rd.operators.list2.sort.name'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('search', () {
    testWidgets('suggests tags and applies one as a filter', (tester) async {
      await _pump(tester, size: _phone);
      await tester.tap(_searchField);
      await tester.enterText(_searchField, '힐');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('operators-suggestions')), findsOneWidget);
      final tag = find.byKey(const ValueKey('operators-suggestion-tag-힐링'));
      expect(tag, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(tag);
      await tester.pumpAndSettle();
      // The pick becomes the filter and the text goes away.
      expect(find.byKey(const Key('operators-suggestions')), findsNothing);
      expect(tester.widget<TextField>(_searchField).controller!.text, isEmpty);
      expect(find.text('공개모집 태그: 힐링'), findsOneWidget);
      expect(_tileNames(tester), ['켈시', 'Lancet-2', '소라']);
    });

    testWidgets('finds an operator by code name and opens it', (tester) async {
      await _pump(tester, size: _phone);
      await tester.tap(_searchField);
      await tester.enterText(_searchField, 'hoed');
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['외드레르']);
      final line = find.byKey(
        const ValueKey('operators-suggestion-operator-char_4088_hodrer'),
      );
      expect(line, findsOneWidget);
      await tester.tap(line);
      await tester.pumpAndSettle();
      expect(find.byType(OperatorDetailScreen), findsOneWidget);
    });

    testWidgets('PC: a branch suggestion picks the branch and its class',
        (tester) async {
      await _pump(tester, size: _pc);
      await tester.tap(_searchField);
      await tester.enterText(_searchField, '명사');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('operators-suggestion-branch-fastshot')),
      );
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['Ash', '엑시아']);
      expect(_branch('Sniper', '명사수'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('matches a skill name', (tester) async {
      await _pump(tester, size: _pc);
      final names = fixtureSearchNames();
      final entry = names.entries.firstWhere(
        (entry) => entry.value.skills.isNotEmpty,
      );
      await tester.tap(_searchField);
      await tester.enterText(_searchField, entry.value.skills.first);
      await tester.pumpAndSettle();
      expect(_tile(entry.key), findsOneWidget);
    });
  });

  group('favourites', () {
    for (final size in const [_phone, _pc]) {
      testWidgets('a tile\'s star marks the operator (${size.width.toInt()})',
          (tester) async {
        final repository = await _pump(tester, size: size);
        const id = 'char_1035_wisdel';
        expect(
          tester.widget<OperatorFavoriteStar>(_star(id)).favorite,
          isFalse,
        );
        await tester.tap(_star(id));
        await tester.pumpAndSettle();
        // The star does not open the operator.
        expect(find.byType(OperatorDetailScreen), findsNothing);
        expect((await repository.read()).favorites, [id]);
        expect(
          tester.widget<OperatorFavoriteStar>(_star(id)).favorite,
          isTrue,
        );

        final only = find.byKey(const Key('operators-filter-favorites'));
        await _show(tester, only);
        await tester.tap(only);
        await tester.pumpAndSettle();
        expect(_tileNames(tester), ['위셔델']);

        // Unmarked, it leaves the favourites.
        await tester.tap(_star(id));
        await tester.pumpAndSettle();
        expect((await repository.read()).favorites, isEmpty);
        expect(_tileNames(tester), isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    for (final (size, side) in const [(_phone, 36.0), (_pc, 30.0)]) {
      testWidgets(
          'the strip\'s star takes a ${side.toInt()}px tap '
          '(${size.width.toInt()})', (tester) async {
        final repository = await _pump(tester, size: size);
        await tester
            .tap(find.byKey(const Key('operators-unreleased-strip-toggle')));
        await tester.pumpAndSettle();
        const id = 'char_4241_renatu';
        expect(tester.getSize(_star(id)), Size.square(side));
        // The target stays inside the tile it belongs to.
        final tile = tester.getRect(_tile(id));
        final star = tester.getRect(_star(id));
        expect(tile.expandToInclude(star), tile);

        // A tap near the target's lower left edge still marks the operator.
        await tester.tapAt(star.bottomLeft + const Offset(3, -3));
        await tester.pumpAndSettle();
        expect(find.byType(OperatorDetailScreen), findsNothing);
        expect((await repository.read()).favorites, [id]);
        expect(tester.takeException(), isNull);
      });
    }

    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('the tiles grow with the text (${size.width.toInt()})',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _pump(tester, size: size);
        expect(_tile('char_1035_wisdel'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // So do the small ones of the operators to come.
        await tester
            .tap(find.byKey(const Key('operators-unreleased-strip-toggle')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('operators-unreleased-strip')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('unreleased operators have a star too', (tester) async {
      final repository = await _pump(
        tester,
        size: _pc,
        data: const UserData(favorites: ['char_002_amiya']),
      );
      expect(
        tester.widget<OperatorFavoriteStar>(_star('char_002_amiya')).favorite,
        isTrue,
      );
      await tester
          .tap(find.byKey(const Key('operators-unreleased-strip-toggle')));
      await tester.pumpAndSettle();
      await tester.tap(_star('char_4241_renatu'));
      await tester.pumpAndSettle();
      expect(
        (await repository.read()).favorites,
        containsAll(['char_002_amiya', 'char_4241_renatu']),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('address', () {
    testWidgets('a link opens the list filtered and sorted', (tester) async {
      await _pump(
        tester,
        size: _pc,
        location: '/operators?class=Guard&class=Defender&rarity=6'
            '&sort=maxHp&dir=asc',
      );
      expect(_tileNames(tester), ['쏜즈', '니엔', '외드레르']);
      expect(find.text('체력 2,612'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('operators-chip-profession-Guard')),
        findsOneWidget,
      );

      // Another link replaces the filters; the order stays.
      final context = tester.element(find.byType(OperatorTile).first);
      ProviderScope.containerOf(context)
          .read(routerProvider)
          .go('/operators?power=penguin');
      await tester.pumpAndSettle();
      expect(_tileNames(tester), ['소라', '엑시아', '텍사스']);
    });

    testWidgets('a link to the account\'s order opens with it', (tester) async {
      // The page reads the link before the user file has been read.
      await _pump(
        tester,
        size: _pc,
        location: '/operators?sort=level&dir=asc&owned=1',
        data: UserData(account: _account()),
      );
      expect(_tileNames(tester), ['텍사스', '아미야']);
      expect(
        find.descendant(
          of: find.byKey(const Key('operators-sort')),
          matching: find.text('정예화·레벨'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('operators-chip-owned')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('without an account such a link shows the whole list',
        (tester) async {
      await _pump(
        tester,
        size: _pc,
        location: '/operators?sort=level&owned=1',
      );
      // No chip for a filter the panel has no control for, nothing to reset.
      expect(find.byKey(const ValueKey('operators-chip-owned')), findsNothing);
      expect(find.text('보유'), findsNothing);
      expect(
        tester
            .widget<RdButton>(find.widgetWithText(RdButton, '필터 초기화'))
            .onPressed,
        isNull,
      );
      expect(_tileNames(tester).first, '위셔델');
      expect(_tileNames(tester), hasLength(14));
      expect(
        find.descendant(
          of: find.byKey(const Key('operators-sort')),
          matching: find.text('실장 순서'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('phone: a branch link names the branch on its chip',
        (tester) async {
      await _pump(
        tester,
        size: _phone,
        location: '/operators?branch=fastshot&fav=0',
      );
      expect(_tileNames(tester), ['Ash', '엑시아']);
      expect(find.textContaining('명사수'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('phone header', () {
    /// The title's paragraph and whether its text is laid out whole.
    bool whole(WidgetTester tester, String title) {
      final paragraph = tester.renderObject<RenderParagraph>(find.text(title));
      return !paragraph.didExceedMaxLines &&
          paragraph.getMaxIntrinsicWidth(double.infinity) <=
              paragraph.size.width + 0.5;
    }

    testWidgets('English: the count goes under the title, not over it',
        (tester) async {
      await _pump(tester, size: _phone);
      ProviderScope.containerOf(tester.element(find.byType(OperatorsScreen)))
          .read(regionProvider.notifier)
          .state = RegionCode.en;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      const title = 'Operator List';
      final count = find.byKey(const Key('operators-count'));
      expect(find.text('14 operators · 2 unreleased'), findsOneWidget);
      // The title and the count do not fit one line next to the two
      // buttons: the title keeps its line.
      expect(whole(tester, title), isTrue);
      expect(
        tester.getTopLeft(count).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(find.text(title)).dy),
      );
      expect(
        tester.getTopLeft(count).dx,
        tester.getTopLeft(find.text(title)).dx,
      );
      // Both buttons stay on the screen.
      expect(
        tester.getRect(find.byKey(const Key('operators-filter-button'))).right,
        lessThanOrEqualTo(_phone.width),
      );
    });

    testWidgets('with room the count ends the title\'s line', (tester) async {
      await _pump(tester, size: const Size(700, 844));
      const title = '오퍼레이터 목록';
      final count = find.byKey(const Key('operators-count'));
      expect(find.text('14명 · 미실장 2명'), findsOneWidget);
      expect(whole(tester, title), isTrue);
      expect(
        tester.getCenter(count).dy,
        moreOrLessEquals(tester.getCenter(find.text(title)).dy, epsilon: 1),
      );
      // At the far end, next to the buttons.
      expect(
        tester.getTopRight(count).dx,
        moreOrLessEquals(
          tester.getTopLeft(find.byKey(const Key('operators-sort-button'))).dx -
              6,
          epsilon: 1,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
