import 'dart:convert';
import 'dart:io';

import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/data_version.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/level_ref.dart';
import 'package:arknight_nexus/domain/region_snapshot.dart';
import 'package:arknight_nexus/domain/stage.dart';
import 'package:arknight_nexus/raw_models/enemy_database.dart';
import 'package:arknight_nexus/raw_models/enemy_handbook.dart';
import 'package:arknight_nexus/raw_models/stage_table.dart';
import 'package:arknight_nexus/raw_models/zone_table.dart';
import 'package:arknight_nexus/repositories/memory_region_cache_repository.dart';
import 'package:arknight_nexus/services/normalizers/stage_normalizer.dart';
import 'package:arknight_nexus/services/stage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_http_client.dart';

void main() {
  late MemoryRegionCacheRepository cache;
  late FakeHttpClient http;
  late CachedStageService service;

  setUp(() async {
    cache = MemoryRegionCacheRepository();
    http = FakeHttpClient();
    service = CachedStageService(cache, http);
    await cache.writeSnapshot(await _snapshot());
  });

  test('lists the snapshot stages', () async {
    final stages = await service.listStages(RegionCode.kr);

    expect(stages.map((stage) => stage.stageId), contains('main_01-07'));
    expect(await service.listStages(RegionCode.en), isEmpty);
  });

  test('fetches a level once and builds its detail', () async {
    final uri = RegionCode.kr.descriptor.levelUri('Obt/Main/level_main_01-07');
    http.registerText(uri, await _fixtureText('level_main_01-07.json'));

    final detail = await service.stageDetail(RegionCode.kr, 'main_01-07');
    final again = await service.stageDetail(RegionCode.kr, 'main_01-07');

    expect(detail.spawns, hasLength(24));
    expect(detail.enemies.first.name, 'Rioter');
    expect(identical(detail, again), isTrue);
    final requests = http.requestedUris.where((requested) => requested == uri);
    expect(requests, hasLength(1));
  });

  test('a stage is built with the rules of its own difficulty', () async {
    // Challenge Mode shares the level file of the normal stage.
    const levelId = 'Obt/Main/level_main_01-07';
    final uri = RegionCode.kr.descriptor.levelUri(levelId);
    http.registerText(uri, await _fixtureText('level_main_01-07.json'));

    final normal = await service.stageDetail(RegionCode.kr, 'main_01-07');
    final challenge = await service.stageDetail(RegionCode.kr, 'main_01-07#f#');
    final level = await service.levelDetail(
      RegionCode.kr,
      const LevelRef(levelId: levelId),
    );

    expect(normal.difficulty, 'NORMAL');
    expect(normal.options.maxLifePoint, 10);
    expect(normal.rules, isEmpty);
    expect(normal.enemies.first.stats.maxHp, 1700);

    expect(challenge.difficulty, 'FOUR_STAR');
    expect(challenge.options.maxLifePoint, 1);
    expect(challenge.baseOptions!.maxLifePoint, 10);
    expect(challenge.rules, hasLength(3));
    expect(challenge.enemies.first.stats.maxHp, 2040);
    expect(challenge.enemies.first.ruleBase['maxHp'], 1700);

    // A level file alone is played at the normal difficulty.
    expect(level.difficulty, 'NORMAL');
    expect(level.options.maxLifePoint, 10);
    expect(level.enemies.first.stats.maxHp, 1700);

    // Unless its ref names another one, which is an entry of its own.
    final hard = await service.levelDetail(
      RegionCode.kr,
      const LevelRef(levelId: levelId, difficulty: 'FOUR_STAR'),
    );
    expect(hard.difficulty, 'FOUR_STAR');
    expect(hard.options.maxLifePoint, 1);
    expect(hard.enemies.first.stats.maxHp, 2040);
  });

  test('a level of another source region is an entry of its own', () async {
    const levelId = 'Obt/Main/level_main_01-07';
    http.registerText(
      RegionCode.kr.descriptor.levelUri(levelId),
      await _fixtureText('level_main_01-07.json'),
    );

    final own = await service.levelDetail(
      RegionCode.kr,
      const LevelRef(levelId: levelId),
    );
    // Whether the other region's file can be had or not, the region's own
    // is never handed out for it.
    StageDetail? ahead;
    try {
      ahead = await service.levelDetail(
        RegionCode.kr,
        const LevelRef(levelId: levelId, source: RegionCode.cn),
      );
    } on MissingLevelFailure {
      ahead = null;
    }
    expect(identical(ahead, own), isFalse);
  });

  test('reports a stage whose level file is missing', () async {
    expect(
      () => service.stageDetail(RegionCode.kr, 'main_01-07'),
      throwsA(isA<MissingLevelFailure>()),
    );
    expect(
      () => service.stageDetail(RegionCode.kr, 'no_such_stage'),
      throwsA(isA<InvalidInputFailure>()),
    );
  });

  group('levelDetail', () {
    const levelId = 'Activities/act9d0/level_act9d0_01';
    late Uri uri;

    setUp(() async {
      uri = RegionCode.kr.descriptor.levelUri(levelId);
      http.registerText(uri, await _fixtureText('level_main_01-07.json'));
    });

    int requests(Uri uri) =>
        http.requestedUris.where((requested) => requested == uri).length;

    test('builds a level no stage points at, fetched once', () async {
      const ref = LevelRef(levelId: levelId, code: 'GT-1');

      final detail = await service.levelDetail(RegionCode.kr, ref);
      final again = await service.levelDetail(RegionCode.kr, ref);

      expect(detail.stageId, levelId);
      expect(detail.spawns, hasLength(24));
      expect(detail.map.width, 11);
      // The enemies come from the region's snapshot.
      expect(detail.enemies, hasLength(6));
      expect(detail.enemies.first.name, 'Rioter');
      expect(identical(detail, again), isTrue);
      expect(requests(uri), 1);
    });

    test('upper-case and lower-case ids share one entry', () async {
      final detail = await service.levelDetail(
        RegionCode.kr,
        const LevelRef(levelId: levelId),
      );
      final lower = await service.levelDetail(
        RegionCode.kr,
        LevelRef(levelId: levelId.toLowerCase(), title: 'Other title'),
      );
      final upper = await service.levelDetail(
        RegionCode.kr,
        LevelRef(levelId: levelId.toUpperCase()),
      );

      expect(identical(detail, lower), isTrue);
      expect(identical(detail, upper), isTrue);
      expect(http.requestedUris, [uri]);
    });

    test('concurrent requests share one download', () async {
      final details = await Future.wait([
        service.levelDetail(RegionCode.kr, const LevelRef(levelId: levelId)),
        service.levelDetail(
          RegionCode.kr,
          LevelRef(levelId: levelId.toLowerCase()),
        ),
      ]);

      expect(identical(details[0], details[1]), isTrue);
      expect(requests(uri), 1);
    });

    test('is cached apart from the stage with the same level file', () async {
      const stageLevelId = 'Obt/Main/level_main_01-07';
      final stageUri = RegionCode.kr.descriptor.levelUri(stageLevelId);
      http.registerText(stageUri, await _fixtureText('level_main_01-07.json'));

      final stage = await service.stageDetail(RegionCode.kr, 'main_01-07');
      final level = await service.levelDetail(
        RegionCode.kr,
        const LevelRef(levelId: stageLevelId),
      );

      expect(stage.stageId, 'main_01-07');
      expect(level.stageId, stageLevelId);
      expect(identical(stage, level), isFalse);
      expect(requests(stageUri), 2);

      // Each keeps its own entry.
      expect(
        identical(
          await service.stageDetail(RegionCode.kr, 'main_01-07'),
          stage,
        ),
        isTrue,
      );
      expect(
        identical(
          await service.levelDetail(
            RegionCode.kr,
            const LevelRef(levelId: stageLevelId),
          ),
          level,
        ),
        isTrue,
      );
      expect(requests(stageUri), 2);
    });

    test('shares the stage details\' session limit', () async {
      final text = await _fixtureText('level_main_01-07.json');
      const first = LevelRef(levelId: levelId);
      final firstDetail = await service.levelDetail(RegionCode.kr, first);

      // The stage and enough other levels to fill the cache push it out.
      http.registerText(
        RegionCode.kr.descriptor.levelUri('Obt/Main/level_main_01-07'),
        text,
      );
      await service.stageDetail(RegionCode.kr, 'main_01-07');
      for (var i = 1; i < CachedStageService.maxCachedDetails; i++) {
        final other = 'Activities/act9d0/level_act9d0_other_$i';
        http.registerText(RegionCode.kr.descriptor.levelUri(other), text);
        await service.levelDetail(RegionCode.kr, LevelRef(levelId: other));
      }
      expect(requests(uri), 1);

      final reloaded = await service.levelDetail(RegionCode.kr, first);
      expect(identical(reloaded, firstDetail), isFalse);
      expect(requests(uri), 2);
    });

    test('reports a level file the repository does not have', () async {
      expect(
        () => service.levelDetail(
          RegionCode.kr,
          const LevelRef(levelId: 'Activities/act9d0/level_act9d0_99'),
        ),
        throwsA(isA<MissingLevelFailure>()),
      );
    });

    test('fails like stageDetail without the region\'s data', () async {
      expect(
        () => service.levelDetail(
          RegionCode.en,
          const LevelRef(levelId: levelId),
        ),
        throwsA(isA<MissingCacheFailure>()),
      );
      expect(
        () => service.stageDetail(RegionCode.en, 'main_01-07'),
        throwsA(isA<MissingCacheFailure>()),
      );
      expect(http.requestedUris, isEmpty);
    });
  });
}

Future<RegionSnapshot> _snapshot() async {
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
    enemies: normalizer.enemies(
      RawEnemyDatabase.fromJson(await _fixture('enemy_database.json')),
      RawEnemyHandbookTable.fromJson(
        await _fixture('enemy_handbook_table.json'),
      ),
    ),
  );
}

Future<String> _fixtureText(String name) =>
    File('test/support/fixtures/stage/$name').readAsString();

Future<Map<String, Object?>> _fixture(String name) async =>
    Map<String, Object?>.from(jsonDecode(await _fixtureText(name)) as Map);
