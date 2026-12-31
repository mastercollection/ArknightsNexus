import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:arknight_nexus/app/providers.dart';
import 'package:arknight_nexus/app/theme.dart';
import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/core/http/http_client.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/building_formula.dart';
import 'package:arknight_nexus/domain/item.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/operator.dart';
import 'package:arknight_nexus/domain/packs/preview.dart';
import 'package:arknight_nexus/domain/region_reference.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/features/operators/operators_common.dart';
import 'package:arknight_nexus/features/shared/region_snapshot_providers.dart';
import 'package:arknight_nexus/features/stages/stage_detail_body.dart';
import 'package:arknight_nexus/features/stages/stage_format.dart';
import 'package:arknight_nexus/features/stages/stage_map_preview.dart';
import 'package:arknight_nexus/features/stages/stage_player.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/item_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/preview_pack.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:arknight_nexus/ui/redesign/rd_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../support/fake_http_client.dart';
import '../../support/fake_image_cache_service.dart';
import '../../support/fake_pack_service.dart';
import '../../support/noop_app_logger.dart';
import 'stage_page_fakes.dart';

const _i18n = NexusI18n(RegionCode.kr);

/// An operation of an event: no stage of the fixture table points at it.
const _levelId = 'Activities/act9d0/level_act9d0_01';
const _otherLevelId = 'Activities/act9d0/level_act9d0_02';

const _phone = Size(390, 844);
const _desktop = Size(1440, 900);
const _sizes = {'390x844': _phone, '1440x900': _desktop};

void main() {
  late RegionSnapshot snapshot;
  late String levelText;
  late MemoryRegionCacheRepository cache;
  late FakeHttpClient http;
  late _CountingStageService service;

  Uri uriOf(String levelId) => RegionCode.kr.descriptor.levelUri(levelId);

  setUpAll(() async {
    snapshot = await _snapshot();
    levelText = await _fixtureText('level_main_01-07.json');
  });

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    http = FakeHttpClient();
    service = _CountingStageService(cache, http);
    await cache.writeSnapshot(snapshot);
    _CountingItemService.calls = 0;
  });

  /// The level is built on another isolate, which never answers inside the
  /// fake clock of a widget test: load it first, so the page gets the
  /// service's cached entry.
  Future<StageDetail> warmUp(WidgetTester tester, String levelId) async {
    http.registerText(uriOf(levelId), levelText);
    final detail = await tester.runAsync(
      () => service.levelDetail(RegionCode.kr, LevelRef(levelId: levelId)),
    );
    service.levelCalls.clear();
    service.levelRegions.clear();
    return detail!;
  }

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group('a level under a tool route, $label', () {
      testWidgets('shows the map, the numbers and the enemies of the level',
          (tester) async {
        final detail = await warmUp(tester, _levelId);
        final host = await _pumpLevelRoute(
          tester,
          service,
          size: size,
          code: 'GT-1',
          title: 'Operation Name',
        );

        // Code and name in the header; nothing of the stage table.
        expect(find.text('GT-1'), findsOneWidget);
        expect(find.text('Operation Name'), findsOneWidget);
        expect(find.textContaining(RegExp('이성|권장')), findsNothing);
        expect(find.byType(RdSegmented<String>), findsNothing);
        expect(find.text(_i18n.t('stages.rewards')), findsNothing);
        expect(find.byType(StageMapPreview), findsNothing);

        // The map with its playback, labelled with the header title.
        expect(find.text(_i18n.t('stages.map')), findsOneWidget);
        final player = tester.widget<StagePlayer>(find.byType(StagePlayer));
        expect(identical(player.detail, detail), isTrue);
        expect(player.code, 'GT-1');
        expect(find.byTooltip(_i18n.t('stages.play')), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            _i18n.t('stages.mapLabel', {
              'code': 'GT-1',
              'time': '0:00',
              'count': 0,
            }),
          ),
          findsOneWidget,
        );

        // The level's own numbers, without a briefing.
        final total = detail.enemies.fold(0, (sum, e) => sum + e.count);
        expect(_infoTexts(tester), [
          _i18n.t('stages.info'),
          _i18n.t('stages.characterLimit'),
          '8',
          _i18n.t('stages.lifePoint'),
          '10',
          _i18n.t('stages.enemyTotal'),
          '$total',
          _i18n.t('stages.initialCost'),
          '10',
          _i18n.t('stages.maxCost'),
          '99',
          _i18n.t('stages.costRecovery'),
          _i18n.t('stages.perSecond', {'value': '1'}),
          _i18n.t('stages.lastSpawn'),
          formatStageTime(detail.lastSpawnTime),
        ]);
        // A level alone is played at the normal difficulty: no rule.
        expect(find.text(_i18n.t('stages.rules')), findsNothing);

        // The enemies, named from the region's snapshot.
        expect(find.text(_i18n.t('stages.enemies')), findsOneWidget);
        expect(
          find.text(
            _i18n.t('stages.enemiesSummary', {
              'kinds': detail.enemies.length,
              'count': total,
            }),
          ),
          findsOneWidget,
        );
        for (final enemy in detail.enemies) {
          expect(find.text(enemy.name), findsWidgets);
        }

        // The level came through levelDetail, with what the host knows;
        // neither the stage table nor the items were read for it.
        expect(service.levelCalls, [
          const LevelRef(
            levelId: _levelId,
            code: 'GT-1',
            title: 'Operation Name',
          ),
        ]);
        expect(service.listCalls, 0);
        expect(_CountingItemService.calls, 0);
        expect(host.backs, 0);
      });

      testWidgets('back calls the host and changes no route itself',
          (tester) async {
        await warmUp(tester, _levelId);
        final host = await _pumpLevelRoute(tester, service, size: size);

        // Not the stage page's "to the stage list".
        expect(find.byTooltip(_i18n.t('stages.backToList')), findsNothing);
        await tester.tap(find.byTooltip(_i18n.t('common.back')));
        await tester.pumpAndSettle();

        expect(host.backs, 1);
        expect(
          host.router.routerDelegate.currentConfiguration.uri.path,
          '/tools/x/level/${const LevelRef(levelId: _levelId).toParam()}',
        );
        expect(find.byType(StageDetailBody), findsOneWidget);
      });

      testWidgets('titles the page with what the host knows', (tester) async {
        await warmUp(tester, _levelId);

        // Only a name.
        await _pumpLevelRoute(
          tester,
          service,
          size: size,
          title: 'Operation Name',
        );
        expect(find.text('Operation Name'), findsOneWidget);
        expect(find.text('act9d0_01'), findsNothing);
        expect(_player(tester).code, 'Operation Name');

        // Only a code.
        await _pumpLevelRoute(tester, service, size: size, code: 'GT-1');
        expect(find.text('GT-1'), findsOneWidget);
        expect(_player(tester).code, 'GT-1');

        // Neither: the file name without `level_`.
        await _pumpLevelRoute(tester, service, size: size);
        expect(find.text('act9d0_01'), findsOneWidget);
        expect(_player(tester).code, 'act9d0_01');

        // A table's empty code and name are no heading either.
        await _pumpLevelRoute(tester, service, size: size, code: '', title: '');
        expect(_headerTexts(tester), ['act9d0_01']);
        expect(_player(tester).code, 'act9d0_01');

        // An empty code leaves the name alone, as the heading.
        await _pumpLevelRoute(
          tester,
          service,
          size: size,
          code: ' ',
          title: 'Operation Name',
        );
        expect(_headerTexts(tester), ['Operation Name']);
        expect(_player(tester).code, 'Operation Name');

        // Next to a code an empty name is left out.
        await _pumpLevelRoute(
          tester,
          service,
          size: size,
          code: 'GT-1',
          title: '',
        );
        expect(_headerTexts(tester), ['GT-1']);
        expect(_player(tester).code, 'GT-1');

        // Both: the code, then the name.
        await _pumpLevelRoute(
          tester,
          service,
          size: size,
          code: 'GT-1',
          title: 'Operation Name',
        );
        expect(_headerTexts(tester), ['GT-1', 'Operation Name']);
        expect(_player(tester).code, 'GT-1');
      });

      testWidgets('says so when the level file does not exist', (tester) async {
        // Nothing registered: the request answers 404.
        await _pumpLevelRoute(tester, service, size: size, code: 'GT-1');

        expect(find.text('GT-1'), findsOneWidget);
        expect(find.text(_i18n.t('stages.noLevel')), findsOneWidget);
        expect(find.byType(StagePlayer), findsNothing);
        expect(find.text(_i18n.t('stages.info')), findsNothing);
        expect(find.text(_i18n.t('stages.enemies')), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(http.requestedUris, [uriOf(_levelId)]);
      });

      testWidgets('offers a retry when the level cannot be downloaded',
          (tester) async {
        final failing = _FailingHttpClient();
        await _pumpLevelRoute(
          tester,
          CachedStageService(cache, failing),
          size: size,
        );

        expect(find.text(_i18n.t('stages.levelFailed')), findsOneWidget);
        expect(
          find.text(_i18n.t('kit.error.server', {'status': 500})),
          findsOneWidget,
        );
        expect(find.textContaining('level server down'), findsNothing);
        expect(failing.requests, 1);

        await tester.tap(find.text(_i18n.t('stages.retry')));
        await tester.pumpAndSettle();
        expect(failing.requests, 2);
      });

      testWidgets('a link that names no level is the host\'s to answer',
          (tester) async {
        final host = await _pumpLevelRoute(
          tester,
          service,
          size: size,
          param: 'obt~..~secret',
        );

        expect(find.text(_i18n.t('levels.invalid')), findsOneWidget);
        expect(find.byType(StageDetailBody), findsNothing);
        expect(http.requestedUris, isEmpty);
        expect(host.backs, 0);
      });
    });
  }

  testWidgets('a level without a usable name gets the app\'s own word',
      (tester) async {
    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: 'Obt/Main/level_')),
    );

    expect(find.text(_i18n.t('levels.untitled')), findsOneWidget);
    expect(find.text(_i18n.t('stages.noLevel')), findsOneWidget);
  });

  testWidgets('a level of a region without data shows the failure',
      (tester) async {
    await _pumpBody(
      tester,
      CachedStageService(MemoryRegionCacheRepository(), http),
      const LevelSource(LevelRef(levelId: _levelId)),
    );

    expect(find.text(_i18n.t('stages.levelFailed')), findsOneWidget);
    expect(find.textContaining('No data for kr'), findsOneWidget);
    expect(http.requestedUris, isEmpty);
  });

  testWidgets('a changed source reloads, an equal one does not',
      (tester) async {
    final first = await warmUp(tester, _levelId);
    // The same file under another id is another level to the service.
    final second = await warmUp(tester, _otherLevelId);
    expect(identical(first, second), isFalse);

    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: _levelId, code: 'GT-1')),
    );
    expect(identical(_player(tester).detail, first), isTrue);
    expect(service.levelCalls, hasLength(1));

    // The host rebuilds with a source that says the same.
    await _pumpBody(
      tester,
      service,
      LevelSource(LevelRef(levelId: _levelId.toLowerCase(), code: 'GT-1')),
    );
    expect(service.levelCalls, hasLength(1));
    expect(identical(_player(tester).detail, first), isTrue);

    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: _otherLevelId, code: 'GT-2')),
    );
    expect(service.levelCalls.last.levelId, _otherLevelId);
    expect(service.levelCalls, hasLength(2));
    expect(find.text('GT-1'), findsNothing);
    expect(find.text('GT-2'), findsOneWidget);
    expect(identical(_player(tester).detail, second), isTrue);
    expect(_player(tester).code, 'GT-2');

    // From a level to a stage of the table, and back.
    http.registerText(uriOf('Obt/Main/level_main_01-07'), levelText);
    final stage = await tester.runAsync(
      () => service.stageDetail(RegionCode.kr, 'main_01-07'),
    );
    await _pumpBody(tester, service, const StageSource('main_01-07'));
    expect(find.text('1-7'), findsOneWidget);
    expect(find.text('The Tyrant'), findsOneWidget);
    expect(find.text(_i18n.t('stages.rewards')), findsOneWidget);
    expect(identical(_player(tester).detail, stage), isTrue);
    expect(service.listCalls, 1);
    expect(_CountingItemService.calls, 1);

    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: _levelId, code: 'GT-1')),
    );
    expect(find.text('The Tyrant'), findsNothing);
    expect(find.text(_i18n.t('stages.rewards')), findsNothing);
    expect(identical(_player(tester).detail, first), isTrue);
    expect(service.levelCalls, hasLength(3));
  });

  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    testWidgets('$label: a level of a region ahead marks what is new there',
        (tester) async {
      const rioter = 'enemy_1027_mob';
      final preview =
          snapshot.enemies.where((enemy) => enemy.enemyId == rioter).toList();
      await cache.writeSnapshot(
        (await tester.runAsync(() => _snapshot(without: rioter)))!,
      );
      final packs = FakePackService()
        ..put(
          RegionCode.kr,
          previewPack,
          PreviewData(bySource: {'cn': PreviewContent(enemies: preview)}),
          shard: PreviewShard.enemies,
        );
      final ahead = CachedStageService(cache, http, packs: packs);
      http.registerText(
        RegionCode.cn.descriptor.levelUri(_levelId),
        levelText,
      );
      const ref =
          LevelRef(levelId: _levelId, code: 'GT-1', source: RegionCode.cn);
      final detail = await tester.runAsync(
        () => ahead.levelDetail(RegionCode.kr, ref),
      );
      expect(
        detail!.enemies.where((enemy) => !enemy.inRegionData).single.enemyId,
        rioter,
      );

      final badge = find.byType(UnreleasedBadge, skipOffstage: false);
      Future<void> expectBadge(FakePackService? packs, String label) async {
        await _pumpBody(
          tester,
          ahead,
          const LevelSource(ref),
          size: size,
          packs: packs,
        );
        expect(badge, findsOneWidget);
        expect(tester.widget<UnreleasedBadge>(badge).label, label);
        expect(tester.takeException(), isNull);
      }

      await expectBadge(packs, '미실장 · CN');
      // A CN level, but the enemy's text is the one EN has.
      await expectBadge(
        FakePackService()
          ..put(
            RegionCode.kr,
            previewPack,
            PreviewData(
              bySource: {
                'en': PreviewContent(enemies: preview),
                'cn': const PreviewContent(),
              },
            ),
            shard: PreviewShard.enemies,
          ),
        '미실장 · EN',
      );
      // An enemy only the level defines: its text is the level's.
      await expectBadge(
        FakePackService()
          ..put(
            RegionCode.kr,
            previewPack,
            const PreviewData(bySource: {'en': PreviewContent()}),
            shard: PreviewShard.enemies,
          ),
        '미실장 · CN',
      );
      await expectBadge(null, '미실장 · CN');
    });
  }

  testWidgets('a level of a region ahead names the devices new there',
      (tester) async {
    http.registerText(RegionCode.cn.descriptor.levelUri(_levelId), levelText);
    http.registerText(uriOf(_levelId), levelText);
    const ahead = LevelRef(levelId: _levelId, source: RegionCode.cn);
    // The snapshot of these tests names no device.
    for (final (ref, name) in [
      (ahead, '震撼装置'),
      (const LevelRef(levelId: _levelId), 'trap_002_emp'),
    ]) {
      await tester.runAsync(() => service.levelDetail(RegionCode.kr, ref));
      await _pumpBody(
        tester,
        service,
        LevelSource(ref),
        packs: FakePackService()
          ..put(
            RegionCode.kr,
            previewPack,
            const PreviewData(
              bySource: {
                'cn': PreviewContent(
                  devices: {'trap_002_emp': (name: '震撼装置', description: '')},
                ),
              },
            ),
            shard: PreviewShard.devices,
          ),
      );
      final devices =
          _player(tester).legend.where((entry) => entry.isDevice).toList();
      expect(devices, isNotEmpty);
      expect({for (final entry in devices) entry.name}, {name});
    }
  });

  testWidgets('another code or title of the same level keeps the playback',
      (tester) async {
    final detail = await warmUp(tester, _levelId);

    // The host opens the level before its own table has the names.
    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: _levelId)),
    );
    expect(find.text('act9d0_01'), findsOneWidget);
    final state = tester.state(find.byType(StagePlayer));

    // Into the battle, at another speed.
    await tester.ensureVisible(find.text('4×'));
    await tester.pump();
    final bar = tester.getRect(
      find.bySemanticsLabel(_i18n.t('stages.position')).first,
    );
    await tester.tapAt(Offset(bar.left + bar.width * 0.5, bar.center.dy));
    await tester.tap(find.text('4×'));
    await tester.pump();
    final onMap = _painter(tester).enemies.length;
    expect(onMap, greaterThan(0));

    await _pumpBody(
      tester,
      service,
      const LevelSource(
        LevelRef(levelId: _levelId, code: 'GT-1', title: 'Operation Name'),
      ),
    );

    // The heading and the map's label follow; nothing was read again.
    expect(find.text('act9d0_01'), findsNothing);
    expect(find.text('GT-1'), findsOneWidget);
    expect(find.text('Operation Name'), findsOneWidget);
    expect(_player(tester).code, 'GT-1');
    expect(service.levelCalls, hasLength(1));
    expect(identical(_player(tester).detail, detail), isTrue);

    // The same player, where the user left it.
    expect(identical(tester.state(find.byType(StagePlayer)), state), isTrue);
    expect(_painter(tester).enemies, hasLength(onMap));
    expect(
      tester
          .widget<RdSegmented<double>>(find.byType(RdSegmented<double>))
          .selected,
      4,
    );
  });

  group('a level that answers after the page moved on is dropped:', () {
    // What the level left behind answers with, given its battle.
    final answers = <String, Object Function(StageDetail first)>{
      'its battle': (first) => first,
      'its missing file': (_) => const MissingLevelFailure('gone'),
      'its failure': (_) => const NetworkFailure('level server down'),
    };
    for (final MapEntry(key: label, value: answer) in answers.entries) {
      for (final staleFirst in [true, false]) {
        final order = staleFirst ? 'before' : 'after';
        testWidgets('$label, $order the level on screen', (tester) async {
          final first = await warmUp(tester, _levelId);
          final second = await warmUp(tester, _otherLevelId);
          final gated = _GatedStageService(cache, http);

          await _pumpBody(
            tester,
            gated,
            const LevelSource(LevelRef(levelId: _levelId, code: 'GT-1')),
            settle: false,
          );
          await _pumpBody(
            tester,
            gated,
            const LevelSource(LevelRef(levelId: _otherLevelId, code: 'GT-2')),
            settle: false,
          );
          expect(gated.pending.keys, [
            const LevelRef(levelId: _levelId).key,
            const LevelRef(levelId: _otherLevelId).key,
          ]);
          final [left, shown] = gated.pending.values.toList();

          Future<void> answerLeft() async {
            final result = answer(first);
            if (result is StageDetail) {
              left.complete(result);
            } else {
              left.completeError(result);
            }
            await tester.pump();
          }

          if (staleFirst) {
            // The page keeps waiting for its own level.
            await answerLeft();
            expect(find.byType(CircularProgressIndicator), findsOneWidget);
            expect(find.byType(StagePlayer), findsNothing);
            expect(find.text(_i18n.t('stages.noLevel')), findsNothing);
            expect(find.text(_i18n.t('stages.levelFailed')), findsNothing);
          }
          shown.complete(second);
          await tester.pumpAndSettle();
          expect(identical(_player(tester).detail, second), isTrue);
          if (!staleFirst) {
            await answerLeft();
            await tester.pumpAndSettle();
          }

          expect(find.text('GT-2'), findsOneWidget);
          expect(identical(_player(tester).detail, second), isTrue);
          expect(find.text(_i18n.t('stages.noLevel')), findsNothing);
          expect(find.text(_i18n.t('stages.levelFailed')), findsNothing);
        });
      }
    }
  });

  testWidgets('a level is read again for another region and for new data',
      (tester) async {
    final detail = await warmUp(tester, _levelId);
    await _pumpBody(
      tester,
      service,
      const LevelSource(LevelRef(levelId: _levelId, code: 'GT-1')),
    );
    expect(service.levelRegions, [RegionCode.kr]);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(StageDetailBody)),
    );

    // The test's cache has no data of the other region.
    container.read(regionProvider.notifier).state = RegionCode.en;
    await tester.pumpAndSettle();
    expect(service.levelRegions, [RegionCode.kr, RegionCode.en]);
    expect(find.byType(StagePlayer), findsNothing);
    expect(
      find.text(const NexusI18n(RegionCode.en).t('stages.levelFailed')),
      findsOneWidget,
    );
    expect(find.textContaining('No data for en'), findsOneWidget);

    container.read(regionProvider.notifier).state = RegionCode.kr;
    await tester.pumpAndSettle();
    expect(service.levelRegions, [RegionCode.kr, RegionCode.en, RegionCode.kr]);
    expect(identical(_player(tester).detail, detail), isTrue);

    // A sync or an import brought new data.
    container.read(dataRevisionProvider.notifier).state++;
    await tester.pumpAndSettle();
    expect(service.levelRegions, hasLength(4));
    expect(service.levelRegions.last, RegionCode.kr);
    expect(identical(_player(tester).detail, detail), isTrue);
    expect(service.listCalls, 0);
  });

  testWidgets('new data leaves the battle on screen until it is read',
      (tester) async {
    final detail = await warmUp(tester, _levelId);
    final gated = _GatedStageService(cache, http);
    await _pumpBody(
      tester,
      gated,
      const LevelSource(LevelRef(levelId: _levelId, code: 'GT-1')),
      settle: false,
    );
    gated.pending.values.single.complete(detail);
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(StagePlayer));

    // A sync, with the level still on its way.
    gated.pending.clear();
    ProviderScope.containerOf(tester.element(find.byType(StageDetailBody)))
        .read(dataRevisionProvider.notifier)
        .state++;
    await tester.pump();
    expect(gated.pending, hasLength(1));
    expect(find.byType(StagePlayer), findsOneWidget);
    gated.pending.values.single.complete(detail);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(StagePlayer)), same(state));
  });

  testWidgets('a stage shows its variants only to a host that takes them',
      (tester) async {
    http.registerText(uriOf('Obt/Main/level_main_01-07'), levelText);
    await tester.runAsync(
      () => service.stageDetail(RegionCode.kr, 'main_01-07'),
    );

    await _pumpBody(tester, service, const StageSource('main_01-07'));
    expect(find.text('1-7'), findsOneWidget);
    expect(find.byType(RdSegmented<String>), findsNothing);
    // The sanity cost stays: it is the stage's.
    expect(find.text(_i18n.t('stages.ap', {'ap': 6})), findsOneWidget);

    final picked = <String>[];
    await _pumpBody(
      tester,
      service,
      const StageSource('main_01-07'),
      onVariant: picked.add,
    );
    expect(service.listCalls, 1);
    await tester.tap(
      find.descendant(
        of: find.byType(RdSegmented<String>),
        matching: find.text(_i18n.t('stages.difficulty.challenge')),
      ),
    );
    await tester.pumpAndSettle();
    // The host decides what picking does; the body stays on its stage.
    expect(picked, ['main_01-07#f#']);
    expect(
      find.text(_i18n.t('stages.recommended', {'level': 'LV.10'})),
      findsOneWidget,
    );
  });
}

/// What a tool's level route reports back to the test.
class _Host {
  _Host(this.router);

  final GoRouter router;
  int backs = 0;
}

/// Pumps a level the way a tool hosts it: `/tools/x/level/:level`, with the
/// code and title the tool knows. [param] replaces the level's own segment.
Future<_Host> _pumpLevelRoute(
  WidgetTester tester,
  StageService service, {
  required Size size,
  String? code,
  String? title,
  String? param,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  late final _Host host;
  final router = GoRouter(
    initialLocation:
        '/tools/x/level/${param ?? const LevelRef(levelId: _levelId).toParam()}',
    routes: [
      GoRoute(
        path: '/tools/x',
        builder: (context, state) => const Scaffold(body: Text('TOOL')),
      ),
      GoRoute(
        path: '/tools/x/level/:level',
        builder: (context, state) {
          final ref = LevelRef.tryParse(
            state.pathParameters['level']!,
            code: code,
            title: title,
          );
          if (ref == null) {
            return Scaffold(body: Text(_i18n.t('levels.invalid')));
          }
          return StageDetailBody(
            source: LevelSource(ref),
            onBack: () => host.backs++,
          );
        },
      ),
    ],
  );
  host = _Host(router);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    _scope(
      service,
      // A new app per call: the tests pump several routes in a row.
      key: UniqueKey(),
      child: MaterialApp.router(
        theme: NexusTheme.dark(),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return host;
}

/// Pumps the body alone, keeping its state between calls, so a second call
/// is the host rebuilding with another source. Without [settle] it pumps
/// one frame: a page that is still loading never settles.
Future<void> _pumpBody(
  WidgetTester tester,
  StageService service,
  StageViewSource source, {
  ValueChanged<String>? onVariant,
  bool settle = true,
  Size size = _desktop,
  FakePackService? packs,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    _scope(
      service,
      packs: packs,
      // Other packs are another app; without any the state is kept.
      key: packs == null ? null : ObjectKey(packs),
      child: MaterialApp(
        theme: NexusTheme.dark(),
        home: StageDetailBody(
          source: source,
          onBack: () {},
          onVariant: onVariant,
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

Widget _scope(
  StageService service, {
  required Widget child,
  Key? key,
  FakePackService? packs,
}) {
  return ProviderScope(
    key: key,
    overrides: [
      stageServiceProvider.overrideWithValue(service),
      operatorServiceProvider.overrideWithValue(const _FakeOperatorService()),
      itemServiceProvider.overrideWithValue(const _CountingItemService()),
      imageCacheServiceProvider.overrideWithValue(FakeImageCacheService()),
      appLoggerProvider.overrideWithValue(NoopAppLogger()),
      ...stagePageFakes(packs: packs),
      // The tile and device names come from the region's snapshot, which
      // these tests do not go through.
      regionReferenceOfProvider
          .overrideWith((ref, _) => const RegionReference()),
    ],
    child: child,
  );
}

StagePlayer _player(WidgetTester tester) =>
    tester.widget<StagePlayer>(find.byType(StagePlayer));

/// Every text of the page header, in order.
List<String> _headerTexts(WidgetTester tester) {
  final header = find.ancestor(
    of: find.byTooltip(_i18n.t('common.back')),
    matching: find.byType(SafeArea),
  );
  return [
    for (final text in tester.widgetList<Text>(
      find.descendant(of: header.first, matching: find.byType(Text)),
    ))
      text.data!,
  ];
}

/// What the map draws right now.
StageMapPainter _painter(WidgetTester tester) {
  final map = find.byWidgetPredicate(
    (widget) => widget is CustomPaint && widget.painter is StageMapPainter,
  );
  return tester.widget<CustomPaint>(map).painter! as StageMapPainter;
}

/// Every text of the info card, in order.
List<String> _infoTexts(WidgetTester tester) {
  final card = find.ancestor(
    of: find.text(_i18n.t('stages.info')),
    matching: find.byType(RdCard),
  );
  expect(card, findsOneWidget);
  return [
    for (final text in tester.widgetList<Text>(
      find.descendant(of: card, matching: find.byType(Text)),
    ))
      text.data!,
  ];
}

/// Counts what the page asks of the service.
class _CountingStageService extends CachedStageService {
  _CountingStageService(super.cache, super.httpClient);

  final levelCalls = <LevelRef>[];
  final levelRegions = <RegionCode>[];
  int listCalls = 0;

  @override
  Future<List<StageSummary>> listStages(RegionCode region) {
    listCalls++;
    return super.listStages(region);
  }

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) {
    levelCalls.add(ref);
    levelRegions.add(region);
    return super.levelDetail(region, ref);
  }
}

/// Answers a level only when the test says so, to decide the order in
/// which two levels arrive.
class _GatedStageService extends CachedStageService {
  _GatedStageService(super.cache, super.httpClient);

  /// One answer per level asked for, by [LevelRef.key], in asking order.
  final pending = <String, Completer<StageDetail>>{};

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) =>
      pending.putIfAbsent(ref.key, Completer<StageDetail>.new).future;
}

class _FakeOperatorService implements OperatorService {
  const _FakeOperatorService();

  @override
  Future<List<OperatorSummary>> listOperators(OperatorQuery query) async {
    return const [
      OperatorSummary(
        id: 'char_278_orchid',
        name: 'Orchid',
        rarity: 3,
        profession: 'Supporter',
        branch: '',
        thumbnailHue: 0,
      ),
    ];
  }

  @override
  Future<OperatorDetail?> getOperatorDetail(
    RegionCode region,
    String operatorId,
  ) async =>
      null;
}

/// Items name a stage's rewards; a level has none and must not ask.
class _CountingItemService implements ItemService {
  const _CountingItemService();

  static int calls = 0;

  @override
  Future<List<ItemEntry>> listItems(ItemQuery query) async {
    calls++;
    return const [];
  }

  @override
  Future<BuildingFormulaBundle> listBuildingFormulas(RegionCode region) =>
      throw UnimplementedError();
}

/// A level server that answers every request with an error.
class _FailingHttpClient implements NexusHttpClient {
  int requests = 0;

  @override
  Future<String> getText(Uri uri) async {
    requests++;
    throw const NetworkFailure('level server down', statusCode: 500);
  }

  @override
  Future<HttpTextResponse> getTextWithRevision(Uri uri) async =>
      HttpTextResponse(await getText(uri));

  @override
  Future<Uint8List> getBytes(Uri uri) => throw UnimplementedError();
}

Future<RegionSnapshot> _snapshot({String? without}) async {
  const normalizer = StageNormalizer();
  return RegionSnapshot(
    schemaVersionValue: RegionSnapshot.schemaVersion,
    region: RegionCode.kr,
    sourceRevision: 'etag',
    sourceVersion: const DataVersion(versionControl: '68.2.0'),
    fetchedAt: DateTime.utc(2026, 11, 3),
    stages: normalizer.summaries(
      RawStageTable.fromJson(await _fixture('stage_table.json')),
      RawZoneTable.fromJson(await _fixture('zone_table.json')),
    ),
    enemies: normalizer
        .enemies(
          RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
          RawEnemyHandbookTable.fromJson(
            await _fixture('enemy_handbook_table.json'),
          ),
        )
        .where((enemy) => enemy.enemyId != without)
        .toList(),
  );
}

Future<String> _fixtureText(String name) =>
    File('test/support/fixtures/stage/$name').readAsString();

Future<Map<String, Object?>> _fixture(String name) async =>
    Map<String, Object?>.from(jsonDecode(await _fixtureText(name)) as Map);
