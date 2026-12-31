import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/operator_extras.dart';
import 'package:arknight_nexus/domain/packs/operator_forms.dart';
import 'package:arknight_nexus/domain/packs/stories.dart';
import 'package:arknight_nexus/domain/packs/story_cast.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/sections/operator_sections.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/shared/operator_lookup.dart';
import 'package:arknight_nexus/features/shared/story_cast.dart';
import 'package:arknight_nexus/features/stories/stories_providers.dart';
import 'package:arknight_nexus/features/stories/stories_tool.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/operator_extras_pack.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_image_cache_service.dart';
import '../../../support/fake_pack_service.dart';
import '../../../support/fixtures/packs/operator_extras/operator_extras_fixture.dart';
import '../../../support/noop_app_logger.dart';
import '../../../support/tool_test_support.dart';
import '../../home/home_test_support.dart';

const extrasSizes = [
  ('phone', Size(390, 844)),
  ('desktop', Size(1440, 900)),
];

final _i18n = NexusI18n(RegionCode.kr);

/// The Korean string of `rd.operators.detail2.<key>`.
String extrasText(String key, [Map<String, Object?> params = const {}]) =>
    _i18n.t('rd.operators.detail2.$key', params);

/// The names of the fixture's operators, and of two others of the levels.
const _names = {
  'char_4080_lin': '린',
  'char_230_savage': '새비지',
  'char_009_12fce': '12F',
  'char_476_blkngt': '블랙나이트',
  'char_4155_talr': '피구리노',
  'char_002_amiya': '아미야',
  'char_124_kroos': '크루스',
};

OperatorDetail extrasOperator(
  String id, {
  String? name,
  List<OperatorSkill> skills = const [],
  List<OperatorModule> modules = const [],
}) {
  return OperatorDetail(
    id: id,
    name: name ?? _names[id]!,
    codename: name ?? _names[id]!,
    rarity: 6,
    profession: 'Caster',
    branch: '',
    thumbnailHue: 0,
    quote: '',
    archetypeDescription: '',
    eliteCaps: const [50],
    modules: modules,
    skills: skills,
  );
}

/// The KR fixture as the site would publish it.
FakePackService extrasPacks() {
  final packs = FakePackService();
  for (final MapEntry(:key, :value) in operatorExtrasFixtureShards().entries) {
    packs.put<OperatorExtrasShard>(
      RegionCode.kr,
      operatorExtrasPack,
      value,
      shard: key,
    );
  }
  return packs;
}

/// Serves [squad] for every level, or fails with [failure].
class FakeParadoxStageService implements StageService {
  FakeParadoxStageService({this.squad = const [], this.failure});

  List<StageSquadMember> squad;
  AppFailure? failure;
  final refs = <LevelRef>[];

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    refs.add(ref);
    if (failure case final failure?) {
      throw failure;
    }
    return StageDetail(
      stageId: ref.levelId,
      options: const StageOptions(
        characterLimit: 5,
        maxLifePoint: 1,
        initialCost: 10,
        maxCost: 99,
        costIncreaseTime: 1,
        moveMultiplier: 0.5,
      ),
      map: const StageMap(width: 0, height: 0, tiles: []),
      squad: squad,
    );
  }

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async => const [];

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) =>
      throw UnimplementedError();

  @override
  Future<Map<String, String>> termNames(RegionCode region) async => const {};
}

/// Opens [location], by default the page of [operatorId], and its tab [tab].
Future<void> pumpExtras(
  WidgetTester tester, {
  required String operatorId,
  required Size size,
  String? tab,
  String? location,
  FakePackService? packs,
  FakeParadoxStageService? stages,
  StoryCastData? cast,
  StoriesData? stories,
  bool includeUnreleased = true,
  bool reader = true,
  List<Override> overrides = const [],
}) async {
  final operators = [for (final id in _names.keys) extrasOperator(id)];
  await pumpTool(
    tester,
    tool: reader ? storiesTool : fakeTool('stories', available: false),
    location: location ?? '/operators/$operatorId',
    size: size,
    overrides: [
      operatorServiceProvider.overrideWithValue(
        HomeFakeOperatorService(details: operators),
      ),
      storyOperatorsOfProvider
          .overrideWith((ref, region) async => StoryOperators(operators)),
      packServiceProvider.overrideWithValue(packs ?? extrasPacks()),
      stageServiceProvider
          .overrideWithValue(stages ?? FakeParadoxStageService()),
      storyCastOfProvider.overrideWith((ref, region) async => cast),
      storiesDataOfProvider
          .overrideWith((ref, region) async => stories ?? StoriesData()),
      includeUnreleasedProvider.overrideWithValue(includeUnreleased),
      ...overrides,
    ],
  );
  if (tab != null) {
    await openExtrasTab(tester, tab);
  }
}

Future<void> openExtrasTab(WidgetTester tester, String tab) =>
    tapExtras(tester, find.byKey(ValueKey('detail-tab-$tab')));

/// Scrolls [finder] into view, taps it and waits for the page.
Future<void> tapExtras(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// [section] alone, for [amiyaGuard]: the operator page itself may not have
/// a page for the form of an operator.
Future<void> pumpFormSection(
  WidgetTester tester,
  OperatorSection section, {
  required FakePackService packs,
  StoryCastData? cast,
  StoriesData? stories,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appLoggerProvider.overrideWithValue(NoopAppLogger()),
        regionCacheRepositoryProvider
            .overrideWithValue(MemoryRegionCacheRepository()),
        imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
        operatorServiceProvider.overrideWithValue(
          HomeFakeOperatorService(
            details: [extrasOperator('char_002_amiya')],
          ),
        ),
        packServiceProvider.overrideWithValue(packs),
        operatorFormsOfProvider.overrideWith(
          (ref, region) async => OperatorFormsData(
            forms: [
              OperatorForm(operator: amiyaGuard, baseId: 'char_002_amiya'),
            ],
          ),
        ),
        storyOperatorsOfProvider
            .overrideWith((ref, region) async => StoryOperators.empty),
        storyCastOfProvider.overrideWith((ref, region) async => cast),
        storiesDataOfProvider
            .overrideWith((ref, region) async => stories ?? StoriesData()),
        includeUnreleasedProvider.overrideWithValue(true),
      ],
      child: MaterialApp(
        theme: NexusTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Builder(
              builder: (context) => section.builder(
                context,
                OperatorSectionContext(
                  operator: amiyaGuard,
                  i18n: _i18n,
                  compact: true,
                  onTermTap: (_, __) {},
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final amiyaGuard = extrasOperator('char_1001_amiya2', name: '아미야');
