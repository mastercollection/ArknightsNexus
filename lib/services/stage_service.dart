import 'dart:convert';

import '../core/concurrency/background.dart';
import '../core/errors/app_failure.dart';
import '../core/http/http_client.dart';
import '../data_sources/region_code.dart';
import '../domain/level_ref.dart';
import '../domain/packs/pack_spec.dart';
import '../domain/packs/preview.dart';
import '../domain/region_snapshot.dart';
import '../domain/stage.dart';
import '../raw_models/level_data.dart';
import '../repositories/region_cache_repository.dart';
import 'normalizers/packs/preview_pack.dart';
import 'normalizers/stage_normalizer.dart';
import 'normalizers/stage_rune_applier.dart';
import 'pack_service.dart';

abstract interface class StageService {
  /// Every stage of [region] with a code, in stage table order.
  Future<List<StageSummary>> listStages(RegionCode region);

  /// The battle of [stageId]: its level file, fetched from the upstream
  /// repository on first use, with the region's enemies. Throws
  /// [MissingLevelFailure] for a stage without one.
  ///
  /// A stage the region does not have yet is the one a region ahead of it
  /// has, with that region's level file. Whether the user wants to see such
  /// a stage is for the caller to ask.
  Future<StageDetail> stageDetail(RegionCode region, String stageId);

  /// Name per `ba.*` battle term of [region].
  Future<Map<String, String>> termNames(RegionCode region);

  /// The battle of any level file, with the region's enemies. Same cache,
  /// in-flight sharing and failures as [stageDetail].
  ///
  /// With a [LevelRef.source] the file is that region's, and the enemies
  /// [region] does not have yet are the ones a region ahead of it has.
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref);
}

/// Stage list and enemies from the cached region snapshot; level files on
/// demand, kept for the session (the most recent [maxCachedDetails]).
///
/// Without a [PackService] a level of another region is shown without the
/// enemies the region's own snapshot lacks, and the stages of other regions
/// are unknown.
class CachedStageService implements StageService {
  CachedStageService(
    this._cache,
    this._httpClient, {
    StageNormalizer normalizer = const StageNormalizer(),
    PackService? packs,
  })  : _normalizer = normalizer,
        _packs = packs;

  static const maxCachedDetails = 12;

  final RegionCacheRepository _cache;
  final NexusHttpClient _httpClient;
  final StageNormalizer _normalizer;
  final PackService? _packs;

  /// Keyed by region, data version and stage or level, most recent last.
  final _details = <String, StageDetail>{};
  final _inFlight = <String, Future<StageDetail>>{};

  /// The enemies of the last snapshot read, by id.
  String? _enemiesKey;
  Map<String, EnemyEntry> _enemies = const {};

  @override
  Future<List<StageSummary>> listStages(RegionCode region) async {
    return (await _cache.readSnapshot(region))?.stages ?? const [];
  }

  @override
  Future<Map<String, String>> termNames(RegionCode region) async {
    return (await _cache.readSnapshot(region))?.termNames ?? const {};
  }

  @override
  Future<StageDetail> stageDetail(RegionCode region, String stageId) async {
    final snapshot = await _cache.readSnapshot(region);
    if (snapshot == null) {
      throw MissingCacheFailure('No data for ${region.value}');
    }
    var stage =
        snapshot.stages.where((stage) => stage.stageId == stageId).firstOrNull;
    RegionCode? source;
    if (stage == null) {
      final ahead = await _stageAhead(region, stageId);
      if (ahead == null) {
        throw InvalidInputFailure('Unknown stage $stageId');
      }
      source = RegionCode.parse(ahead.$1);
      stage = ahead.$2;
    }
    final levelId = playedLevelId(stage);
    if (levelId == null || levelId.isEmpty) {
      throw MissingLevelFailure('$stageId has no level');
    }

    return _detail(
      region,
      snapshot,
      entry: stageId,
      detailId: stageId,
      levelId: levelId,
      // Challenge Mode and the six-star mode share the level file of the
      // normal stage: the stage says which of its rules hold.
      difficulty: stageRuneDifficulty(stage),
      source: source,
      missing: '$stageId: no level file ($levelId)',
    );
  }

  static final _easyLevel = RegExp(r'level_easy_(sub_)?(?=[^/]*$)');

  /// The id of the level file [stage] is played on; null without a battle.
  ///
  /// The level a story environment stage names (`level_easy_10-08`) is in no
  /// region's files: the game plays the standard stage's (`level_main_10-08`,
  /// for S9-1 `level_sub_09-1-1`), which has the rules for it (`EASY`).
  static String? playedLevelId(StageSummary stage) => stage.diffGroup == 'EASY'
      ? stage.levelId?.replaceFirstMapped(
          _easyLevel,
          (match) => 'level_${match.group(1) ?? 'main_'}',
        )
      : stage.levelId;

  /// The stage of a region ahead of [region], with the code of that region;
  /// null when none has it.
  Future<(String, StageSummary)?> _stageAhead(
    RegionCode region,
    String stageId,
  ) async {
    final packs = _packs;
    if (packs == null || aheadRegionsOf(region).isEmpty) {
      return null;
    }
    try {
      final preview = await packs.load(
        region,
        previewPack,
        shard: PreviewShard.stages,
      );
      return preview.stage(stageId);
    } on PackUnavailableFailure catch (failure) {
      if (failure.reason == PackUnavailableReason.notPublished) {
        return null;
      }
      // It may be there: not the answer that nobody has the stage.
      rethrow;
    }
  }

  @override
  Future<StageDetail> levelDetail(RegionCode region, LevelRef ref) async {
    final snapshot = await _cache.readSnapshot(region);
    if (snapshot == null) {
      throw MissingCacheFailure('No data for ${region.value}');
    }

    return _detail(
      region,
      snapshot,
      // Apart from the stage entries, and one per file, difficulty and
      // source however the id is cased.
      entry: 'level:${ref.key}|${ref.difficulty}|${ref.source?.value ?? ''}',
      detailId: ref.levelId,
      levelId: ref.levelId,
      difficulty: ref.difficulty,
      source: ref.source,
      missing: '${ref.levelId}: no level file',
    );
  }

  /// The detail cached as [entry] for the snapshot's data version, else
  /// built from the level file [levelId] with its rules for [difficulty],
  /// sharing a download in flight. A level without a stage is played at
  /// the difficulty its [LevelRef] names, and is [source]'s file when it
  /// names a region.
  Future<StageDetail> _detail(
    RegionCode region,
    RegionSnapshot snapshot, {
    required String entry,
    required String detailId,
    required String levelId,
    required String missing,
    String difficulty = 'NORMAL',
    RegionCode? source,
  }) {
    final version = snapshot.sourceVersion.versionControl;
    final key = '${region.value}|$version|$entry';
    final cached = _details.remove(key);
    if (cached != null) {
      _details[key] = cached;
      return Future.value(cached);
    }

    final enemiesKey = '${region.value}|$version';
    if (_enemiesKey != enemiesKey) {
      _enemies = {for (final enemy in snapshot.enemies) enemy.enemyId: enemy};
      _enemiesKey = enemiesKey;
    }
    final enemies = _enemies;

    return _inFlight.putIfAbsent(key, () async {
      try {
        final String text;
        try {
          text = await _httpClient.getText(
            (source ?? region).descriptor.levelUri(levelId),
          );
        } on NetworkFailure catch (error) {
          if (error.statusCode == 404) {
            throw MissingLevelFailure(missing);
          }
          rethrow;
        }
        final job = _DetailJob(
          normalizer: _normalizer,
          stageId: detailId,
          levelText: text,
          enemies: enemies,
          difficulty: difficulty,
        );
        var built = await _runDetailJob(job);
        var complete = true;
        if (built.unknownEnemies.isNotEmpty &&
            aheadRegionsOf(region).contains(source)) {
          final ahead = await _enemiesAhead(region, built.unknownEnemies);
          complete = ahead != null;
          if (ahead != null && ahead.isNotEmpty) {
            built = await _runDetailJob(job.withEnemiesAhead(ahead));
          }
        }
        // One without enemies that could not be loaded is not kept: the
        // next look at the level may get them.
        if (complete) {
          _details[key] = built.detail;
          while (_details.length > maxCachedDetails) {
            _details.remove(_details.keys.first);
          }
        }
        return built.detail;
      } finally {
        _inFlight.remove(key);
      }
    });
  }

  /// Those of [ids] a region ahead of [region] has. They stay out of
  /// [_enemies], which every stage of the region shares. Null when they
  /// cannot be had right now.
  Future<Map<String, EnemyEntry>?> _enemiesAhead(
    RegionCode region,
    Set<String> ids,
  ) async {
    final packs = _packs;
    if (packs == null) {
      return const {};
    }
    try {
      final preview = await packs.load(
        region,
        previewPack,
        shard: PreviewShard.enemies,
      );
      return {
        for (final id in ids)
          if (preview.enemy(id) case final enemy?) id: enemy,
      };
    } on PackUnavailableFailure {
      return null;
    }
  }
}

/// Everything the background isolate needs; all of it is plain data.
class _DetailJob {
  const _DetailJob({
    required this.normalizer,
    required this.stageId,
    required this.levelText,
    required this.enemies,
    required this.difficulty,
    this.enemiesAhead = const {},
  });

  final StageNormalizer normalizer;
  final String stageId;
  final String levelText;
  final Map<String, EnemyEntry> enemies;
  final String difficulty;

  /// Enemies the region does not have yet, by id.
  final Map<String, EnemyEntry> enemiesAhead;

  _DetailJob withEnemiesAhead(Map<String, EnemyEntry> enemiesAhead) =>
      _DetailJob(
        normalizer: normalizer,
        stageId: stageId,
        levelText: levelText,
        enemies: enemies,
        difficulty: difficulty,
        enemiesAhead: enemiesAhead,
      );
}

/// The detail, and the enemies its level names that no map had.
typedef _BuiltDetail = ({StageDetail detail, Set<String> unknownEnemies});

// Top-level so the closure handed to [runInBackground] captures only the job.
Future<_BuiltDetail> _runDetailJob(_DetailJob job) =>
    runInBackground(() => _buildDetail(job));

_BuiltDetail _buildDetail(_DetailJob job) {
  final level =
      RawLevelData.fromJson(jsonDecode(job.levelText) as Map<String, Object?>);
  return (
    detail: job.normalizer.detail(
      job.stageId,
      level,
      job.enemies,
      difficulty: job.difficulty,
      enemiesAhead: job.enemiesAhead,
    ),
    unknownEnemies: {
      for (final ref in level.enemyDbRefs)
        if (!job.enemies.containsKey(ref.id) &&
            !job.enemiesAhead.containsKey(ref.id))
          ref.id,
    },
  );
}
