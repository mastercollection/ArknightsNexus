import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/domain/packs/pack_spec.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/features/modules/modules_filter_panel.dart';
import 'package:arknight_nexus/features/modules/modules_providers.dart';
import 'package:arknight_nexus/features/modules/modules_tool.dart';
import 'package:arknight_nexus/features/shared/app_prefs.dart';
import 'package:arknight_nexus/features/stages/stages_screen.dart';
import 'package:arknight_nexus/i18n/extra/modules.dart';
import 'package:arknight_nexus/repositories/blob_store.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_pack_service.dart';
import '../../support/tool_test_support.dart';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);

Map<String, Object?> _fixture(String name) => jsonDecode(
      File('test/features/modules/fixtures/$name').readAsStringSync(),
    ) as Map<String, Object?>;

AccountOperator _owned(
  String id, {
  int elite = 2,
  int level = 90,
  Map<String, int> modules = const {},
}) =>
    AccountOperator(
      operatorId: id,
      elite: elite,
      level: level,
      modules: modules,
    );

AccountProfile _account(List<AccountOperator> operators) => AccountProfile(
      region: 'kr',
      uid: '1',
      nickName: 'Doctor',
      nickNumber: '0001',
      level: 100,
      syncedAt: DateTime.utc(2026),
      operators: operators,
    );

/// Packs of which one can be out of reach for a while.
class _Packs extends FakePackService {
  String? _down;

  /// Every load of [packId] fails until the function this gives is called.
  VoidCallback takeDown(String packId) {
    _down = packId;
    return () => _down = null;
  }

  @override
  Future<T> load<T>(
    RegionCode region,
    PackSpec<T> spec, {
    String shard = '',
  }) async {
    if (spec.id == _down) {
      throw PackUnavailableFailure(
        'down',
        packId: spec.id,
        reason: PackUnavailableReason.network,
      );
    }
    return super.load(region, spec, shard: shard);
  }
}

void main() {
  late RegionSnapshot snapshot;
  late _Packs packs;

  setUpAll(() {
    snapshot = RegionSnapshot.fromJson(_fixture('kr_snapshot.json'));
  });

  setUp(() {
    final index = LevelIndexShard.fromJson(_fixture('kr_level_index.json'));
    packs = _Packs();
    for (final shard in {
      for (final key in index.levels.keys) levelIndexShardOf(key),
    }) {
      packs.put(RegionCode.kr, levelIndexPack, index, shard: shard);
    }
  });

  Future<void> open(
    WidgetTester tester, {
    Size size = _desktop,
    String? location,
    AccountProfile? account,
    bool unreleased = true,
  }) async {
    final cache = MemoryRegionCacheRepository();
    await cache.writeSnapshot(snapshot);
    await pumpTool(
      tester,
      tool: modulesTool,
      location: location,
      size: size,
      overrides: [
        regionCacheRepositoryProvider.overrideWithValue(cache),
        blobStoreProvider.overrideWithValue(MemoryBlobStore()),
        packServiceProvider.overrideWithValue(packs),
        accountProfileProvider.overrideWith((ref) async => account),
        includeUnreleasedProvider.overrideWithValue(unreleased),
      ],
    );
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  Finder stage(String id) => key('module-stage-$id');
  Finder operator(String id) => key('module-operator-$id');
  Finder mission(String id) => key('module-mission-$id');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  /// What the search box of the page on top says.
  String searchText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  ModulesView? shownView(WidgetTester tester) => tester
      .widget<RdSegmented<ModulesView>>(find.byType(RdSegmented<ModulesView>))
      .selected;

  /// Taps a chip of the filters, in the side column or in the sheet.
  Future<void> tapFilter(WidgetTester tester, String label) async {
    final sheet = find.byKey(const Key('modules-filters'));
    final inSheet = sheet.evaluate().isNotEmpty;
    if (inSheet) {
      await tap(tester, sheet);
    }
    await tap(
      tester,
      find.descendant(
        of: find.byType(ModulesFilterPanel),
        matching: find.text(label),
      ),
    );
    if (inSheet) {
      await tester.tapAt(const Offset(195, 40));
      await tester.pumpAndSettle();
    }
  }

  for (final (name, size) in [('phone', _phone), ('PC', _desktop)]) {
    group(name, () {
      testWidgets('lists the stages with the most missions first',
          (tester) async {
        await open(tester, size: size);
        expect(tester.takeException(), isNull);
        // As many missions each, so in the order of the stage table; the
        // stages before them there have one.
        final many = [
          tester.getTopLeft(stage('main_03-01')).dy,
          tester.getTopLeft(stage('main_03-08')).dy,
        ];
        expect(many[0], lessThan(many[1]));
        expect(
          tester.getTopLeft(stage('sub_02-03')).dy,
          greaterThan(many[1]),
        );
        // Closed: portraits, no sentence. A single mission needs no tap.
        expect(mission('uniequip_002_pepe_2'), findsNothing);
        expect(
          find.descendant(
            of: stage('sub_02-03'),
            matching: find.textContaining('비지원'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('판단하지 않습니다'), findsOneWidget);
      });

      testWidgets('a stage opens into runs with their conditions and kills',
          (tester) async {
        await open(
          tester,
          size: size,
          location: modulesStagePath('main_03-01'),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('편성 1'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('필요 섬멸 수 80 · 고정 웨이브 83명'),
          200,
          scrollable: find.descendant(
            of: find.byKey(const Key('modules-list')),
            matching: find.byType(Scrollable),
          ),
        );
        expect(find.textContaining('디펜더 불가'), findsOneWidget);
      });

      testWidgets('the operator view shows both missions of a module',
          (tester) async {
        await open(tester, size: size);
        await tap(tester, key('modules-view-operator'));
        await search(tester, '비질');
        expect(tester.takeException(), isNull);
        final card = operator('char_427_vigil');
        expect(card, findsOneWidget);
        expect(
          find.descendant(of: card, matching: find.text('시라쿠사 입문 의식')),
          findsOneWidget,
        );
        for (final module in snapshot.operators
            .firstWhere((o) => o.id == 'char_427_vigil')
            .modules) {
          expect(module.missions, hasLength(2));
          for (final mission in module.missions) {
            expect(find.text(mission.description), findsOneWidget);
          }
        }
      });

      testWidgets('the class filter', (tester) async {
        await open(tester, size: size);
        await tapFilter(tester, '스나이퍼');
        // One sniper each is left of 3-1 and 3-8.
        expect(mission('uniequip_002_kroos2_2'), findsOneWidget);
        expect(stage('main_03-01'), findsOneWidget);
        expect(mission('uniequip_002_mitm_2'), findsNothing);
        expect(stage('main_05-10'), findsNothing);
      });

      testWidgets('a page over another leaves it as it was', (tester) async {
        await open(tester, size: size);
        await tap(tester, key('modules-view-operator'));
        await search(tester, '비질');
        await tap(tester, key('module-show-runs-uniequip_002_vigil_2'));
        expect(stage('main_03-08'), findsOneWidget);
        expect(searchText(tester), isEmpty);

        await tap(tester, find.byKey(const Key('modules-clear-focus')));
        await tapFilter(tester, '스나이퍼');
        await search(tester, '3-8');
        expect(stage('main_03-08'), findsOneWidget);
        expect(stage('main_03-01'), findsNothing);

        toolRouter(tester).pop();
        await tester.pumpAndSettle();
        expect(shownView(tester), ModulesView.operator);
        expect(searchText(tester), '비질');
        expect(operator('char_427_vigil'), findsOneWidget);
        expect(operator('char_1021_kroos2'), findsNothing);
        await search(tester, '');
        // No class filter has come over.
        expect(operator('char_4058_pepe'), findsOneWidget);
      });

      testWidgets('a filter on a linked page shows the filtered list',
          (tester) async {
        await open(
          tester,
          size: size,
          location: modulesStagePath('main_03-08'),
        );
        await tapFilter(tester, '스나이퍼');
        expect(find.byKey(const Key('modules-clear-focus')), findsNothing);
        expect(mission('uniequip_002_kroos2_2'), findsOneWidget);
        expect(mission('uniequip_002_pepe_2'), findsNothing);
        expect(stage('main_03-01'), findsOneWidget);
      });
    });
  }

  group('stage view', () {
    testWidgets('a card opens and closes', (tester) async {
      await open(tester);
      await tap(tester, key('module-stage-toggle-main_03-08'));
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      await tap(tester, key('module-stage-toggle-main_03-08'));
      expect(mission('uniequip_002_pepe_2'), findsNothing);
    });

    testWidgets('one named enemy for many operators is an estimate of clears',
        (tester) async {
      await open(tester, location: modulesStagePath('main_03-08'));
      expect(find.textContaining('추정: 약'), findsOneWidget);
      expect(
        find.textContaining(RegExp('스컬슈레더: 필요 섬멸 수 [0-9]+ · 고정 웨이브 1명')),
        findsOneWidget,
      );
    });

    testWidgets('the stage code pushes the stage page', (tester) async {
      await open(tester);
      await tap(tester, key('module-stage-open-main_03-08'));
      expect(toolTopLocation(tester), StagesScreen.detailPath('main_03-08'));
    });

    testWidgets('a mission pushes the operator page', (tester) async {
      await open(tester, location: modulesStagePath('main_03-08'));
      await tester.tap(mission('uniequip_002_pepe_2'));
      await pumpToolFrames(tester);
      expect(toolTopLocation(tester), '/operators/char_4058_pepe');
    });

    testWidgets('search by code, operator and module', (tester) async {
      await open(tester);
      await search(tester, '3-8');
      expect(stage('main_03-08'), findsOneWidget);
      expect(stage('main_03-01'), findsNothing);

      await search(tester, '카제마루');
      expect(stage('main_03-01'), findsOneWidget);
      expect(stage('main_03-08'), findsNothing);
      // The search picks stages; it takes no mission out of them.
      await tap(tester, key('module-stage-toggle-main_03-01'));
      expect(mission('uniequip_002_mitm_2'), findsOneWidget);

      await search(tester, '지나간 시간');
      expect(stage('act21side_06'), findsOneWidget);
      expect(stage('main_03-01'), findsNothing);
    });

    testWidgets('an event name finds its stages in both views', (tester) async {
      await open(tester);
      await search(tester, '계속되는 우기');
      expect(stage('act21side_06'), findsOneWidget);
      expect(stage('main_03-01'), findsNothing);
      await tap(tester, key('modules-view-operator'));
      expect(operator('char_427_vigil'), findsOneWidget);
      expect(operator('char_4058_pepe'), findsNothing);
    });

    testWidgets('the module type filter', (tester) async {
      await open(tester);
      await tapFilter(tester, 'Y');
      // Of 3-8 one is left, so the card is open; S2-3 has only an X module.
      expect(mission('uniequip_002_amiya_2'), findsOneWidget);
      expect(mission('uniequip_002_pepe_2'), findsNothing);
      expect(stage('sub_02-03'), findsNothing);
      await search(tester, 'IS-6');
      expect(mission('uniequip_003_vigil_2'), findsOneWidget);
      await tap(tester, key('modules-view-operator'));
      await search(tester, '비질');
      expect(key('module-entry-uniequip_003_vigil'), findsOneWidget);
      expect(key('module-entry-uniequip_002_vigil'), findsNothing);
    });

    testWidgets('nothing found, and back', (tester) async {
      await open(tester);
      await search(tester, 'zzz');
      expect(find.text('조건에 맞는 모듈 임무가 없습니다'), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const Key('modules-list')),
          matching: find.text('초기화'),
        ),
      );
      expect(stage('main_03-08'), findsOneWidget);
    });

    testWidgets('without the level index the runs stay', (tester) async {
      packs.fail(
        RegionCode.kr,
        levelIndexPack.id,
        PackUnavailableReason.notPublished,
      );
      await open(tester, location: modulesStagePath('main_03-01'));
      expect(find.textContaining('섬멸 수 비교는 표시하지 않습니다'), findsOneWidget);
      expect(find.text('다시 시도'), findsOneWidget);
      expect(find.text('편성 1'), findsOneWidget);
      expect(find.textContaining('고정 웨이브'), findsNothing);
    });
  });

  group('unreleased operators', () {
    testWidgets('stand apart from the runs, with the badge', (tester) async {
      await open(tester, location: modulesStagePath('main_03-08'));
      expect(mission('uniequip_002_alga_2'), findsOneWidget);
      expect(
        find.descendant(
          of: mission('uniequip_002_alga_2'),
          matching: find.text('미실장 · CN'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('편성에 넣지 않음'), findsOneWidget);
    });

    testWidgets('are left out when the user hides them', (tester) async {
      await open(
        tester,
        location: modulesStagePath('main_03-08'),
        unreleased: false,
      );
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      expect(mission('uniequip_002_alga_2'), findsNothing);
      await tap(tester, key('modules-view-operator'));
      await search(tester, '奥尔佳');
      expect(operator('char_4245_alga'), findsNothing);
    });

    testWidgets('a link still opens one', (tester) async {
      await open(
        tester,
        location: modulesOperatorPath('char_4245_alga'),
        unreleased: false,
      );
      expect(operator('char_4245_alga'), findsOneWidget);
    });
  });

  group('with an account', () {
    final account = _account([
      _owned('char_4058_pepe'),
      _owned('char_427_vigil', modules: {'uniequip_002_vigil': 1}),
      _owned('char_1021_kroos2', level: 49),
      _owned('char_422_aurora', elite: 1),
    ]);

    testWidgets('only what can be unlocked now is shown at first',
        (tester) async {
      await open(tester, account: account);
      // 3-8 is left with Pepe alone, so the card is open.
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      expect(find.text('해금 가능'), findsWidgets);
      expect(mission('uniequip_002_vigil_2'), findsNothing);
      expect(mission('uniequip_003_vigil_2'), findsOneWidget);
      expect(stage('main_03-01'), findsNothing);

      await tap(tester, find.byKey(const Key('modules-ready-only')));
      expect(stage('main_03-01'), findsOneWidget);
      await tap(tester, key('module-stage-toggle-main_03-08'));
      Finder state(String missionId, String label) => find.descendant(
            of: mission(missionId),
            matching: find.text(label),
          );
      expect(state('uniequip_002_vigil_2', '해금 완료'), findsOneWidget);
      expect(state('uniequip_002_kroos2_2', '육성 필요'), findsOneWidget);
      expect(state('uniequip_002_aurora_2', '육성 필요'), findsOneWidget);
      expect(state('uniequip_002_robrta_2', '미보유'), findsOneWidget);
    });

    testWidgets('a link shows every mission of the stage', (tester) async {
      await open(
        tester,
        account: account,
        location: modulesStagePath('main_03-08'),
      );
      expect(mission('uniequip_002_vigil_2'), findsOneWidget);
      await tap(tester, find.byKey(const Key('modules-ready-only')));
      expect(mission('uniequip_002_vigil_2'), findsNothing);
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      // Still the one stage.
      expect(find.byKey(const Key('modules-clear-focus')), findsOneWidget);
    });

    testWidgets('a stage with nothing to unlock offers its missions',
        (tester) async {
      await open(
        tester,
        account: account,
        location: modulesStagePath('main_03-01', readyOnly: true),
      );
      expect(stage('main_03-01'), findsNothing);
      await tap(tester, find.text('모두 보기'));
      expect(stage('main_03-01'), findsOneWidget);
      expect(stage('main_03-08'), findsNothing);
    });

    testWidgets('the runs opened from the list keep to what can be unlocked',
        (tester) async {
      await open(tester, account: account);
      await tap(tester, key('modules-view-operator'));
      await tap(tester, key('module-show-runs-uniequip_002_pepe_2'));
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      expect(mission('uniequip_002_vigil_2'), findsNothing);
      await tap(tester, find.byKey(const Key('modules-ready-only')));
      expect(mission('uniequip_002_vigil_2'), findsOneWidget);
    });

    testWidgets('nothing to unlock offers the whole list', (tester) async {
      await open(tester, account: _account(const []));
      expect(find.textContaining('지금은 해금할 수 있는'), findsOneWidget);
      await tap(tester, find.text('모두 보기'));
      expect(stage('main_03-08'), findsOneWidget);
    });

    testWidgets('each form of Amiya has its own modules', (tester) async {
      final amiya =
          snapshot.operators.firstWhere((o) => o.id == 'char_002_amiya');
      expect(amiya.modules.length, greaterThan(1));
      // The guard form is trained, the caster is not.
      await open(
        tester,
        account: _account([
          _owned('char_002_amiya', elite: 1),
          _owned('char_1001_amiya2'),
        ]),
        location: modulesOperatorPath('char_002_amiya'),
      );
      expect(find.text('해금 가능'), findsOneWidget);
      expect(find.text('육성 필요'), findsWidgets);
    });
  });

  group('modules of a region ahead', () {
    const shu = 'char_2025_shu';
    const ahead = 'uniequip_003_shu';
    late RegionSnapshot before;

    setUp(() {
      final fixture = _fixture('kr_module_ahead.json');
      before = snapshot;
      final region = _fixture('kr_snapshot.json');
      snapshot = RegionSnapshot.fromJson({
        ...region,
        'operators': [fixture['operator'], ...region['operators']! as List],
        'stages': [...region['stages']! as List, fixture['stage']],
      });
      packs.put(
        RegionCode.kr,
        previewPack,
        PreviewData.fromJson(fixture['preview']! as Map<String, Object?>),
        shard: PreviewShard.modules,
      );
    });
    tearDown(() => snapshot = before);

    for (final size in const [_phone, _desktop]) {
      testWidgets('have a badge and no run ($size)', (tester) async {
        await open(
          tester,
          size: size,
          location: modulesOperatorPath(shu),
          account: _account([_owned(shu)]),
        );
        expect(tester.takeException(), isNull);
        expect(key('module-entry-$ahead'), findsOneWidget);
        expect(key('module-unreleased-$ahead'), findsOneWidget);
        // Nobody has it here, so the account says nothing of it.
        expect(
          find.descendant(
            of: key('module-entry-$ahead'),
            matching: find.text('해금 가능'),
          ),
          findsNothing,
        );

        await tap(tester, key('module-show-runs-${ahead}_2'));
        expect(stage('act31side_08'), findsOneWidget);
        expect(find.text('미실장 1개', findRichText: true), findsNothing);
        expect(find.textContaining('미실장 1개'), findsOneWidget);
        expect(find.textContaining('남은 자리'), findsNothing);
        expect(find.textContaining('편성에 넣지 않음'), findsOneWidget);
      });
    }

    testWidgets('are in no count of the region', (tester) async {
      await open(tester);
      await search(tester, '슈');
      expect(find.textContaining('스테이지 1곳 · 임무 1개 · 미실장 1개'), findsOneWidget);
      await tap(tester, key('modules-view-operator'));
      expect(find.text('오퍼레이터 1명 · 모듈 1개 · 미실장 1개'), findsOneWidget);
    });

    testWidgets('are not named in the count while the setting is off',
        (tester) async {
      await open(tester, unreleased: false);
      await search(tester, '슈');
      await tap(tester, key('modules-view-operator'));
      expect(find.text('오퍼레이터 1명 · 모듈 1개'), findsOneWidget);
    });

    testWidgets('are not among those the account can unlock', (tester) async {
      await open(tester, account: _account([_owned(shu)]));
      await tap(tester, key('modules-view-operator'));
      await search(tester, '슈');
      expect(key('module-entry-$ahead'), findsNothing);
      await tap(tester, key('modules-ready-only'));
      expect(key('module-entry-$ahead'), findsOneWidget);
    });

    testWidgets('are nowhere while unreleased content is off', (tester) async {
      await open(
        tester,
        location: modulesOperatorPath(shu),
        unreleased: false,
      );
      expect(operator(shu), findsOneWidget);
      expect(key('module-entry-$ahead'), findsNothing);
      toolRouter(tester).go(modulesStagePath('act31side_08'));
      await tester.pumpAndSettle();
      expect(stage('act31side_08'), findsNothing);
    });

    testWidgets('a failed pack is said, and can be tried again',
        (tester) async {
      final restore = packs.takeDown(previewPack.id);
      await open(tester, location: modulesOperatorPath(shu));
      expect(find.byKey(const Key('modules-ahead-failed')), findsOneWidget);
      expect(operator(shu), findsOneWidget);

      restore();
      await tap(
        tester,
        find.descendant(
          of: find.byKey(const Key('modules-ahead-failed')),
          matching: find.byType(RdButton),
        ),
      );
      expect(find.byKey(const Key('modules-ahead-failed')), findsNothing);
      expect(key('module-entry-$ahead'), findsOneWidget);
    });
  });

  testWidgets('the plan of a module of a form is the plan of the form',
      (tester) async {
    await open(tester, location: modulesOperatorPath('char_002_amiya'));
    await tap(tester, key('module-open-plan-uniequip_002_amiya2'));
    expect(toolTopLocation(tester), '/plan/char_1001_amiya2');
    toolRouter(tester).pop();
    await tester.pumpAndSettle();
    await tap(tester, key('module-open-plan-uniequip_002_amiya'));
    expect(toolTopLocation(tester), '/plan/char_002_amiya');
  });

  testWidgets('the kill line says how many enemies the game does not count',
      (tester) async {
    final json = _fixture('kr_level_index.json');
    final level = (json['levels']! as Map).entries.firstWhere(
          (entry) => '${entry.key}'.endsWith('level_main_03-01'),
        );
    final first = (level.value as Map)['enemies'][0] as Map;
    first['uncounted'] = true;
    final count = first['count'] as int;
    final index = LevelIndexShard.fromJson(json);
    for (final shard in {
      for (final key in index.levels.keys) levelIndexShardOf(key),
    }) {
      packs.put(RegionCode.kr, levelIndexPack, index, shard: shard);
    }
    await open(tester, location: modulesStagePath('main_03-01'));
    final line = find.text(
      '필요 섬멸 수 80 · 고정 웨이브 ${83 - count}명 · '
      '적 수에 포함되지 않는 $count명 제외',
    );
    await tester.scrollUntilVisible(
      line,
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('modules-list')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(line, findsOneWidget);
  });

  group('links', () {
    test('escape their id', () {
      expect(modulesStagePath('a b'), '/tools/modules?stage=a%20b');
      expect(modulesOperatorPath('x'), '/tools/modules?operator=x');
      expect(
        modulesStagePath('x', readyOnly: true),
        '/tools/modules?stage=x&ready=1',
      );
    });

    testWidgets('show one stage, and the chip leads to all', (tester) async {
      await open(tester, location: modulesStagePath('main_03-08'));
      expect(stage('main_03-08'), findsOneWidget);
      expect(stage('main_03-01'), findsNothing);
      await tap(tester, find.byKey(const Key('modules-clear-focus')));
      expect(stage('main_03-01'), findsOneWidget);
    });

    testWidgets('the same page follows a new link', (tester) async {
      await open(tester);
      await search(tester, '카제마루');
      toolRouter(tester).go(modulesStagePath('main_03-08'));
      await tester.pumpAndSettle();
      expect(stage('main_03-08'), findsOneWidget);
      expect(searchText(tester), isEmpty);

      toolRouter(tester).go(modulesOperatorPath('char_427_vigil'));
      await tester.pumpAndSettle();
      expect(operator('char_427_vigil'), findsOneWidget);

      // The planner itself still has the search of the session.
      toolRouter(tester).go('/tools/modules');
      await tester.pumpAndSettle();
      expect(searchText(tester), '카제마루');
      expect(stage('main_03-01'), findsOneWidget);
      expect(stage('main_03-08'), findsNothing);
    });

    testWidgets('an operator leads to the runs of a stage', (tester) async {
      await open(tester, location: modulesOperatorPath('char_427_vigil'));
      await tap(tester, key('module-show-runs-uniequip_002_vigil_2'));
      expect(stage('main_03-08'), findsOneWidget);
      expect(find.text('편성 1'), findsOneWidget);
    });

    testWidgets('an operator leads to the stage page', (tester) async {
      await open(tester, location: modulesOperatorPath('char_427_vigil'));
      await tap(tester, key('module-open-stage-uniequip_002_vigil_2'));
      expect(toolTopLocation(tester), StagesScreen.detailPath('main_03-08'));
    });

    testWidgets('a stage without missions says so', (tester) async {
      await open(tester, location: modulesStagePath('main_00-01'));
      expect(find.textContaining('main_00-01'), findsOneWidget);
      expect(find.byKey(const Key('modules-clear-focus')), findsOneWidget);
    });

    testWidgets('an operator without modules says so', (tester) async {
      await open(tester, location: modulesOperatorPath('char_none'));
      expect(find.textContaining('모듈이 없는 오퍼레이터'), findsOneWidget);
    });
  });

  group('data the app does not know', () {
    /// The fixture with the stage mission of Pepe's module changed.
    RegionSnapshot changed(void Function(Map<String, Object?> mission) edit) {
      final json = _fixture('kr_snapshot.json');
      for (final operator in (json['operators']! as List).cast<Map>()) {
        if (operator['id'] == 'char_4058_pepe') {
          final module = (operator['modules'] as List).first as Map;
          edit(((module['missions'] as List)[1] as Map).cast());
        }
      }
      return RegionSnapshot.fromJson(json);
    }

    testWidgets('a new template stands alone, with the sentence of the game',
        (tester) async {
      final known = snapshot;
      addTearDown(() => snapshot = known);
      snapshot = changed((mission) => mission['template'] = 'Brand_New');
      await open(tester, location: modulesStagePath('main_03-08'));
      final text = find.textContaining('편성 조건을 읽을 수 없는 임무');
      await tester.scrollUntilVisible(
        text,
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('modules-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(text, findsOneWidget);
      expect(find.textContaining('페페로 스컬슈레더 섬멸'), findsOneWidget);
    });

    testWidgets('a stage the region lacks is listed without a code',
        (tester) async {
      final known = snapshot;
      addTearDown(() => snapshot = known);
      snapshot = changed((mission) => mission['jumpStageId'] = 'act99_01');
      await open(tester, location: modulesStagePath('act99_01'));
      expect(find.text('이 서버에 없는 스테이지'), findsOneWidget);
      expect(mission('uniequip_002_pepe_2'), findsOneWidget);
      expect(key('module-stage-open-act99_01'), findsNothing);
    });
  });

  testWidgets('the help sheet', (tester) async {
    await open(tester, size: _phone);
    await tap(tester, find.byKey(const Key('modules-help')));
    expect(find.text('모듈 임무 계획 안내'), findsOneWidget);
    expect(find.textContaining('75%'), findsOneWidget);
  });

  testWidgets('a region without data', (tester) async {
    await pumpTool(tester, tool: modulesTool);
    expect(find.text('서버 데이터가 없습니다'), findsOneWidget);
  });

  test('every string is there in every language with the same values', () {
    final placeholder = RegExp(r'\{\w+\}');
    Set<String?> values(String text) =>
        {for (final match in placeholder.allMatches(text)) match[0]};
    final kr = modulesExtraMessages['kr']!;
    expect(
      modulesExtraMessages.keys,
      unorderedEquals(['kr', 'cn', 'jp', 'tw', 'en']),
    );
    for (final MapEntry(key: locale, value: messages)
        in modulesExtraMessages.entries) {
      expect(messages.keys.toSet(), kr.keys.toSet(), reason: locale);
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value.trim(), isNotEmpty, reason: '$locale $key');
        expect(values(value), values(kr[key]!), reason: '$locale $key');
      }
    }
  });
}
