import 'package:arknight_nexus/core/errors/app_failure.dart';
import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/level_index.dart';
import 'package:arknight_nexus/services/level_index_service.dart';
import 'package:arknight_nexus/services/normalizers/packs/level_index_pack.dart';
import 'package:arknight_nexus/services/ra_anchor_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_pack_service.dart';
import '../support/fixtures/packs/ra_anchor/ra_anchor_fixture.dart';

RaAnchorService _service(FakePackService packs) =>
    RaAnchorService(packs, LevelIndexService(packs));

void main() {
  LevelIndexEntry level(String id, List<String> enemies) => LevelIndexEntry(
        levelId: 'obt/sandbox/sandbox_2/$id',
        enemies: [for (final id in enemies) LevelIndexEnemy(enemyId: id)],
      );

  test('the enemies of a scenario are those of its maps, each once', () async {
    final first = level('level_sandbox2_05_02', ['enemy_a', 'enemy_b']);
    final second = level('level_sandbox2_05_05', ['enemy_b', 'enemy_c']);
    final packs = raAnchorFixturePacks()
      ..put(
        RegionCode.kr,
        levelIndexPack,
        LevelIndexShard(
          levels: {first.levelId: first, second.levelId: second},
        ),
        shard: 'obt_sandbox',
      );
    expect(
      await _service(packs).enemies(RegionCode.kr, 'sandbox_2_05'),
      ['enemy_a', 'enemy_b', 'enemy_c'],
    );
  });

  test('a frontier stage has its own list and needs no index', () async {
    final service = _service(raAnchorFixturePacks());
    expect(
      await service.enemies(RegionCode.kr, 'sandbox_2_20'),
      hasLength(3),
    );
    expect(await service.enemies(RegionCode.kr, 'nowhere'), isEmpty);
  });

  test('an unpublished pack is a failure', () async {
    await expectLater(
      _service(FakePackService()).guide(RegionCode.kr),
      throwsA(isA<PackUnavailableFailure>()),
    );
  });
}
