import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/shell.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/penguin_matrix.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/user_data.dart';
import 'package:arknight_nexus/features/farm/farm_providers.dart';
import 'package:arknight_nexus/features/plan/operator_plan_screen.dart';
import 'package:arknight_nexus/features/plan/plan_screen.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/tools/tool_registry.dart';
import 'package:arknight_nexus/repositories/user_data_repository.dart';
import 'package:arknight_nexus/services/farming_service.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/user_data_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/fake_penguin_stats_service.dart';
import '../farm/farm_test_support.dart' show farmFixtureNow;

/// Pumps the full app with in-memory plan data and opens the Plan page from
/// the home menu. [size] picks the layout (phone 390x844, PC 1440x900...);
/// [inShell] wraps the plan routes in the app's [NexusShell]. [location]
/// opens that address instead, as a link does.
///
/// Without a [snapshot] the region has no farming data. With one, [matrix]
/// is what the drop statistics answer; without it they fail to load.
Future<void> pumpPlanPage(
  WidgetTester tester, {
  required PlanFakeOperatorService operatorService,
  required PlanFakeItemService itemService,
  required PlanMemoryUserDataRepository userDataRepository,
  Size size = const Size(1000, 2400),
  bool inShell = false,
  String? location,
  RegionSnapshot? snapshot,
  PenguinMatrix? matrix,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        // These tests cover the shell without the Tools section, whatever
        // tools the app has turned on.
        nexusToolsProvider.overrideWithValue(const []),
        operatorServiceProvider.overrideWithValue(operatorService),
        itemServiceProvider.overrideWithValue(itemService),
        userDataServiceProvider.overrideWithValue(
          UserDataService(userDataRepository),
        ),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        regionSnapshotOfProvider.overrideWith((ref, _) async => snapshot),
        farmClockProvider.overrideWithValue(() => farmFixtureNow),
        farmingServiceProvider.overrideWithValue(
          FakeFarmingService({if (matrix != null) matrix.server: matrix}),
        ),
        packServiceProvider.overrideWithValue(FakePackService()),
        ...overrides,
      ],
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: _planTestRouter(inShell: inShell, location: location),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (location != null) {
    return;
  }
  await tester.tap(find.text('Open plan'));
  await tester.pumpAndSettle();
}

/// Router limited to the plan feature so these tests do not depend on other
/// screens. `/items/:itemId` and `/stages/:stageId` are stub targets.
GoRouter _planTestRouter({required bool inShell, String? location}) {
  final planRoutes = <RouteBase>[
    GoRoute(
      path: '/plan',
      builder: (context, state) => const PlanScreen(),
    ),
    GoRoute(
      path: '/plan/:operatorId',
      builder: (context, state) => OperatorPlanScreen(
        operatorId: state.pathParameters['operatorId']!,
      ),
    ),
    GoRoute(
      path: '/operators/:operatorId',
      builder: (context, state) => Scaffold(
          body: Text('operator:${state.pathParameters['operatorId']}')),
    ),
    GoRoute(
      path: '/items/:itemId',
      builder: (context, state) =>
          Scaffold(body: Text('item:${state.pathParameters['itemId']}')),
    ),
    GoRoute(
      path: '/stages/:stageId',
      builder: (context, state) =>
          Scaffold(body: Text('stage:${state.pathParameters['stageId']}')),
    ),
  ];
  return GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => context.push('/plan'),
              child: const Text('Open plan'),
            ),
          ),
        ),
      ),
      if (inShell)
        ShellRoute(
          builder: (context, state, child) =>
              NexusShell(location: state.uri.toString(), child: child),
          routes: planRoutes,
        )
      else
        ...planRoutes,
    ],
  );
}

/// Opens the plan page's block of [operatorId] and follows its link to the
/// operator plan page.
Future<void> openPlanDetail(WidgetTester tester, String operatorId) async {
  final link = find.byKey(ValueKey('plan-open-detail-$operatorId'));
  if (link.evaluate().isEmpty) {
    await tapPlanKey(tester, 'plan-operator-$operatorId');
  }
  await tapPlanKey(tester, 'plan-open-detail-$operatorId');
}

/// Scrolls to the widget with the string key [key] and taps it.
Future<void> tapPlanKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Finds text inside plain [Text] widgets and [Text.rich] spans.
Finder findPlanText(String text) => find.text(text, findRichText: true);

/// What the summary's tile of the material [name] says it needs and lacks:
/// `필요 3`, `부족 2`.
List<String> planMaterialCounts(WidgetTester tester, String name) {
  final tile =
      find.ancestor(of: find.text(name), matching: find.byType(RdInset)).first;
  return [
    for (final text in tester.widgetList<Text>(
      find.descendant(of: tile, matching: find.byType(Text)),
    ))
      if (text.data case final label? when RegExp('^(필요|부족) ').hasMatch(label))
        label,
  ];
}

class PlanFakeOperatorService implements OperatorService {
  PlanFakeOperatorService(this.operators);

  final List<OperatorDetail> operators;

  /// Makes [listOperators] throw (page load error).
  bool failList = false;

  /// Makes [getOperatorDetail] throw.
  bool failDetail = false;

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async {
    if (failList) {
      throw StateError('list failed');
    }
    return operators
        .map(
          (operator) => OperatorSummary(
            id: operator.id,
            name: operator.name,
            codename: operator.codename,
            rarity: operator.rarity,
            profession: operator.profession,
            branch: operator.branch,
            thumbnailHue: operator.thumbnailHue,
            unreleasedSource: operator.unreleasedSource,
          ),
        )
        .toList();
  }

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async {
    if (failDetail) {
      throw StateError('detail failed');
    }
    for (final operator in operators) {
      if (operator.id == operatorId) {
        return operator;
      }
    }
    return null;
  }
}

class PlanFakeItemService implements ItemService {
  /// [items] replaces the small default list; [owned] sets owned counts by
  /// item id on top of either.
  PlanFakeItemService({
    this.formulas = const BuildingFormulaBundle(),
    List<ItemEntry>? items,
    this.owned = const {},
  }) : items = items ?? _defaultItems;

  final BuildingFormulaBundle formulas;
  final List<ItemEntry> items;
  final Map<String, int> owned;

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) async {
    return formulas;
  }

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async {
    return [
      for (final item in items)
        owned.containsKey(item.itemId)
            ? item.copyWith(ownedCount: owned[item.itemId])
            : item,
    ];
  }

  /// LMD, the EXP icon, two skill materials and the four battle records
  /// (EXP values as in the game).
  static const _defaultItems = [
    ItemEntry(
      itemId: '4001',
      name: 'LMD',
      description: '',
      rarity: '4',
      iconId: 'lmd',
      sortId: 1,
      usage: '',
      obtainApproach: '',
      classifyType: 'MATERIAL',
      itemType: 'MATERIAL',
    ),
    ItemEntry(
      itemId: '5001',
      name: 'EXP',
      description: '',
      rarity: '4',
      iconId: 'exp',
      sortId: 2,
      usage: '',
      obtainApproach: '',
      classifyType: 'MATERIAL',
      itemType: 'MATERIAL',
    ),
    ItemEntry(
      itemId: 'skill_book',
      name: 'Skill Book',
      description: '',
      rarity: '3',
      iconId: 'skill_book',
      sortId: 3,
      usage: '',
      obtainApproach: '',
      classifyType: 'MATERIAL',
      itemType: 'MATERIAL',
      ownedCount: 1,
    ),
    ItemEntry(
      itemId: 'skill_page',
      name: 'Skill Page',
      description: '',
      rarity: '2',
      iconId: 'skill_page',
      sortId: 4,
      usage: '',
      obtainApproach: '',
      classifyType: 'MATERIAL',
      itemType: 'MATERIAL',
    ),
    ItemEntry(
      itemId: '2001',
      name: 'Drill Battle Record',
      description: '',
      rarity: 'TIER_2',
      iconId: 'sprite_exp_card_t1',
      sortId: 10,
      usage: '',
      obtainApproach: '',
      classifyType: 'CONSUME',
      itemType: 'CARD_EXP',
      expValue: 200,
    ),
    ItemEntry(
      itemId: '2002',
      name: 'Frontline Battle Record',
      description: '',
      rarity: 'TIER_3',
      iconId: 'sprite_exp_card_t2',
      sortId: 11,
      usage: '',
      obtainApproach: '',
      classifyType: 'CONSUME',
      itemType: 'CARD_EXP',
      expValue: 400,
    ),
    ItemEntry(
      itemId: '2003',
      name: 'Tactical Battle Record',
      description: '',
      rarity: 'TIER_4',
      iconId: 'sprite_exp_card_t3',
      sortId: 12,
      usage: '',
      obtainApproach: '',
      classifyType: 'CONSUME',
      itemType: 'CARD_EXP',
      expValue: 1000,
    ),
    ItemEntry(
      itemId: '2004',
      name: 'Strategic Battle Record',
      description: '',
      rarity: 'TIER_5',
      iconId: 'sprite_exp_card_t4',
      sortId: 13,
      usage: '',
      obtainApproach: '',
      classifyType: 'CONSUME',
      itemType: 'CARD_EXP',
      expValue: 2000,
    ),
  ];
}

/// Workshop recipe: 1 Skill Book <- 2 Skill Page.
const planSkillBookFormulas = BuildingFormulaBundle(
  workshopFormulas: [
    WorkshopFormula(
      sortId: 1,
      formulaId: 'w1',
      rarity: 3,
      itemId: 'skill_book',
      count: 1,
      goldCost: 0,
      apCost: 0,
      formulaType: 'F_SKILL',
      buffType: '',
      extraOutcomeRate: 0,
      costs: [FormulaCost(id: 'skill_page', count: 2, type: 'MATERIAL')],
    ),
  ],
);

class PlanMemoryUserDataRepository implements UserDataRepository {
  PlanMemoryUserDataRepository(this.data);

  UserData data;

  /// Makes every [write] throw (autosave failure).
  bool failWrites = false;

  @override
  Future<void> backup() async {}

  @override
  Future<UserData> read() async => data;

  @override
  Future<void> write(UserData data) async {
    if (failWrites) {
      throw StateError('disk full');
    }
    this.data = data;
  }
}

/// A 6-star operator with level costs for Lv.1-4 of Elite 0, skill level
/// costs for 2 and 3, and one skill with mastery costs (none of either with
/// [withSkills] off). [unreleasedSource] makes it one the region shows from
/// another region's data.
OperatorDetail planOperatorDetail(
  String id,
  String name,
  String profession, {
  List<OperatorModule> modules = const [],
  bool withSkills = true,
  String? unreleasedSource,
}) {
  return OperatorDetail(
    id: id,
    name: name,
    codename: name,
    unreleasedSource: unreleasedSource,
    rarity: 6,
    profession: profession,
    branch: 'Core',
    thumbnailHue: 210,
    quote: '',
    archetypeDescription: '',
    eliteCaps: const [50, 80, 90],
    eliteExpCosts: const [
      [100, 200, 300],
      [],
      [],
    ],
    eliteUpgradeGoldCosts: const [
      [10, 20, 30],
      [],
      [],
    ],
    modules: modules,
    allSkillLevelUpCosts: !withSkills
        ? const []
        : const [
            OperatorUpgradeCostStage(
              level: 2,
              costs: [
                OperatorCost(
                  id: 'skill_book',
                  count: 3,
                  type: 'MATERIAL',
                  itemName: 'Skill Book',
                  itemRarity: '3',
                  itemIconId: 'skill_book',
                  itemType: 'MATERIAL',
                ),
              ],
            ),
            OperatorUpgradeCostStage(
              level: 3,
              costs: [
                OperatorCost(
                  id: 'skill_book',
                  count: 4,
                  type: 'MATERIAL',
                  itemName: 'Skill Book',
                  itemRarity: '3',
                  itemIconId: 'skill_book',
                  itemType: 'MATERIAL',
                ),
              ],
            ),
          ],
    skills: !withSkills
        ? const []
        : const [
            OperatorSkill(
              id: 'skill_1',
              name: 'Skill 1',
              recoveryType: 'AUTO',
              activationType: 'MANUAL',
              description: '',
              upgradeCosts: [
                OperatorUpgradeCostStage(level: 8, costs: [_skillPages5]),
                OperatorUpgradeCostStage(level: 9, costs: [_skillPages5]),
                OperatorUpgradeCostStage(level: 10, costs: [_skillPages5]),
              ],
            ),
          ],
  );
}

const _skillPages5 = OperatorCost(
  id: 'skill_page',
  count: 5,
  type: 'MATERIAL',
  itemName: 'Skill Page',
  itemRarity: '2',
  itemIconId: 'skill_page',
  itemType: 'MATERIAL',
);

const planTestModule = OperatorModule(
  uniEquipId: 'uniequip_002_amiya',
  uniEquipName: 'Amiya Module',
  uniEquipIcon: '',
  typeIcon: '',
  unlockEvolvePhase: 'PHASE_2',
  charId: 'char_002_amiya',
  unlockLevel: 40,
  isSpecialEquip: false,
  battlePhases: [
    OperatorModuleBattlePhase(equipLevel: 1),
    OperatorModuleBattlePhase(equipLevel: 2),
    OperatorModuleBattlePhase(equipLevel: 3),
  ],
);
