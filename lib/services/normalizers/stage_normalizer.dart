import 'dart:convert';
import 'dart:math' as math;

import '../../domain/stage.dart';
import '../../raw_models/enemy_database.dart';
import '../../raw_models/enemy_handbook.dart';
import '../../raw_models/level_data.dart';
import '../../raw_models/raw_helpers.dart';
import '../../raw_models/stage_table.dart';
import '../../raw_models/zone_table.dart';
import 'stage_path_finder.dart';
import 'stage_rune_applier.dart';

class StageNormalizer {
  const StageNormalizer();

  /// Every stage of [stageTable] with an id and a code.
  List<StageSummary> summaries(
    RawStageTable stageTable,
    RawZoneTable zoneTable,
  ) {
    final result = <StageSummary>[];
    for (final raw in stageTable.stages.values) {
      final stageId = raw.stageId.trim();
      final code = (raw.code ?? '').trim();
      if (stageId.isEmpty || code.isEmpty) {
        continue;
      }
      final zone = zoneTable.zones[raw.zoneId];
      result.add(
        StageSummary(
          stageId: stageId,
          code: code,
          name: (raw.name ?? '').trim(),
          zoneId: raw.zoneId,
          zoneName: zone == null ? null : _zoneName(zone),
          zoneType: zone?.type,
          stageType: raw.stageType,
          difficulty: raw.difficulty,
          diffGroup: raw.diffGroup,
          levelId: raw.levelId,
          apCost: raw.apCost,
          dangerLevel: raw.dangerLevel,
          bossMark: raw.bossMark,
          description: raw.description,
          rewards: [
            for (final reward in raw.displayDetailRewards)
              StageReward(
                type: reward.type,
                id: reward.id,
                dropType: reward.dropType,
                occPercent: reward.occPercent,
              ),
          ],
          expGain: raw.expGain,
          goldGain: raw.goldGain,
          hardStageId: _optionalId(raw.hardStagedId),
          sixStarStageId: _optionalId(raw.sixStarStageId),
          sixStarRules: [
            for (final runeId in raw.advancedRuneIds)
              if (stageTable.sixStarRuneDescs[runeId]?.trim() case final text?
                  when text.isNotEmpty)
                text,
          ],
        ),
      );
    }
    return result;
  }

  String? _optionalId(String? id) {
    final trimmed = id?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Every enemy of [database], with its stats at each of its levels and
  /// what the archive ([handbook]) says of it.
  List<EnemyEntry> enemies(
    RawEnemyDatabase database,
    RawEnemyHandbookTable handbook,
  ) {
    final result = <EnemyEntry>[];
    for (final MapEntry(key: id, value: levels) in database.enemies.entries) {
      final base = database.resolve(id, 0);
      if (base == null) {
        continue;
      }
      final archive = handbook.enemyData[id];
      result.add(
        EnemyEntry(
          enemyId: id,
          name: (archive?.name ?? base.name.value)?.trim() ?? id,
          enemyIndex: archive?.enemyIndex,
          levelType: archive?.enemyLevel ?? base.levelType.value ?? 'NORMAL',
          description: (archive?.description ?? base.description.value)?.trim(),
          damageType: archive?.damageType ?? const [],
          abilities: [
            for (final ability
                in archive?.abilityList ?? const <RawEnemyAbility>[])
              ability.text.trim(),
          ],
          levels: {
            for (final level in levels)
              level.level: _stats(
                database.resolve(id, level.level)!,
                row: level.enemyData,
              ),
          },
          sortId: archive?.sortId ?? 0,
          hideInHandbook: archive?.hideInHandbook ?? false,
          invisibleDetail: archive?.invisibleDetail ?? false,
          abilityLines: [
            for (final ability
                in archive?.abilityList ?? const <RawEnemyAbility>[])
              EnemyAbilityLine(
                text: ability.text.trim(),
                format: ability.textFormat ?? 'NORMAL',
              ),
          ],
          linkEnemies: archive?.linkEnemies ?? const [],
          // Two enemies have a true here that is not marked as defined.
          notCounted:
              base.notCountInTotal.defined && base.notCountInTotal.value,
        ),
      );
    }
    return result;
  }

  /// The battle of [stageId], whose level file is [level], with the enemies
  /// of [enemies] (by id). One missing from it comes from [enemiesAhead],
  /// what another region has already, and is left out when that lacks it
  /// too, unless the level defines it itself.
  ///
  /// The level's rules for [difficulty] (see [stageRuneDifficulty]) are
  /// applied: to the level's numbers, to the enemies' stats, and to which
  /// spawns and devices there are.
  StageDetail detail(
    String stageId,
    RawLevelData level,
    Map<String, EnemyEntry> enemies, {
    String difficulty = 'NORMAL',
    Map<String, EnemyEntry> enemiesAhead = const {},
  }) {
    final rules = StageRuneApplier(level, difficulty: difficulty);
    final map = _map(level.mapData);
    final finder = StagePathFinder(map);
    final counts = <String, int>{};
    var hasVariableSpawns = false;

    final lanes = <_LaneBuilder>[];
    final laneIndexes = <String, int>{};
    final paths = <StagePath>[];
    final pathIndexes = <String, int>{};
    final spawns = <StageSpawn>[];

    // The hidden devices the schedule places during the battle, and those
    // it places only at another difficulty.
    final placedLater = <String>{};
    final placedElsewhere = <String>{};

    int? pathOf(RawWaveAction action) {
      final routeIndex = action.routeIndex;
      if (routeIndex < 0 || routeIndex >= level.routes.length) {
        return null;
      }
      final route = level.routes[routeIndex];
      if (route.motionMode != 'WALK' && route.motionMode != 'FLY') {
        return null;
      }
      final pathKey = _routeKey(route);
      var index = pathIndexes[pathKey];
      if (index == null) {
        final start = _position(route.startPosition);
        final end = _position(route.endPosition);
        final laneKey = '${route.motionMode} ${start.row},${start.col} '
            '${end.row},${end.col}';
        final laneIndex = laneIndexes.putIfAbsent(laneKey, () {
          lanes.add(
            _LaneBuilder(
              motionMode: route.motionMode,
              start: start,
              end: end,
              fromGate: _isInside(map, start) &&
                  map.tileAt(start).tileKey.contains('start'),
            ),
          );
          return lanes.length - 1;
        });
        index = paths.length;
        pathIndexes[pathKey] = index;
        paths.add(
          StagePath(
            laneIndex: laneIndex,
            motionMode: route.motionMode,
            steps: finder.steps(route),
          ),
        );
        lanes[laneIndex].pathIndexes.add(index);
      }
      if (action.autoPreviewRoute && !paths[index].previewed) {
        final path = paths[index];
        paths[index] = StagePath(
          laneIndex: path.laneIndex,
          motionMode: path.motionMode,
          steps: path.steps,
          previewed: true,
        );
      }
      return index;
    }

    // A wave starts once the one before has spawned everything (and its
    // post delay passed); the game often waits for the field to be cleared
    // too, which a schedule cannot know. Within a wave each fragment starts
    // its pre delay after the previous fragment's last spawn. This matches
    // the times PRTS.Map lists.
    var waveStart = 0.0;
    for (final wave in level.waves) {
      var time = waveStart + wave.preDelay;
      for (final fragment in wave.fragments) {
        time += fragment.preDelay;
        var fragmentEnd = time;
        for (final action in fragment.actions) {
          // A hidden group happens when a rule of this difficulty switches
          // it on, and not when the level switches it elsewhere; a group
          // no rune names stays a maybe.
          final group = action.hiddenGroup;
          final groupOn = group == null ? true : rules.hiddenGroup(group);
          if (action.actionType == 'ACTIVATE_PREDEFINED') {
            (groupOn == false ? placedElsewhere : placedLater).add(action.key);
          }
          if (!action.isSpawn || groupOn == false) {
            continue;
          }
          final variable = groupOn == null || action.isRandom;
          hasVariableSpawns |= variable;
          final enemyId = rules.spawnedEnemy(action.key);
          counts[enemyId] = (counts[enemyId] ?? 0) + action.count;
          final start = time + action.preDelay;
          final last = start + action.interval * math.max(action.count - 1, 0);
          fragmentEnd = math.max(fragmentEnd, last);
          final pathIndex = pathOf(action);
          if (pathIndex == null) {
            continue;
          }
          lanes[paths[pathIndex].laneIndex].enemyCount += action.count;
          spawns.add(
            StageSpawn(
              time: start,
              enemyId: enemyId,
              count: action.count,
              interval: action.interval,
              pathIndex: pathIndex,
              variable: variable,
            ),
          );
        }
        time = fragmentEnd;
      }
      waveStart = time + wave.postDelay;
    }
    spawns.sort((a, b) => a.time.compareTo(b.time));

    final stageEnemies = <StageEnemy>[];
    final seen = <String>{};
    for (final ref in level.enemyDbRefs) {
      if (!seen.add(ref.id)) {
        continue;
      }
      final enemy = _stageEnemy(
        ref,
        enemies[ref.id] ?? enemiesAhead[ref.id],
        counts[ref.id] ?? 0,
        rules,
        inRegionData: enemies.containsKey(ref.id),
      );
      if (enemy != null) {
        stageEnemies.add(enemy);
      }
    }

    final baseOptions = StageOptions(
      characterLimit: level.options.characterLimit,
      maxLifePoint: level.options.maxLifePoint,
      initialCost: level.options.initialCost,
      maxCost: level.options.maxCost,
      costIncreaseTime: level.options.costIncreaseTime,
      moveMultiplier: level.options.moveMultiplier,
    );
    return StageDetail(
      stageId: stageId,
      options: rules.changesOptions ? rules.options(baseOptions) : baseOptions,
      map: map,
      lanes: [for (final lane in lanes) lane.build()],
      paths: paths,
      spawns: spawns,
      enemies: stageEnemies,
      devices: [
        for (final token in level.tokenInsts)
          if (_deviceHidden(token, rules, placedLater, placedElsewhere)
              case final hidden?)
            StageDevice(
              characterKey: token.characterKey,
              position: _position(token.position),
              hidden: hidden,
            ),
      ],
      hasVariableSpawns: hasVariableSpawns,
      difficulty: difficulty,
      baseOptions: rules.changesOptions ? baseOptions : null,
      rules: rules.rules,
      initialDangerLevel: rules.initialDangerLevel,
      squad: [
        for (final character in [
          ...level.characterCards,
          ...level.characterInsts,
        ])
          _squadMember(character),
      ],
    );
  }

  StageSquadMember _squadMember(RawLevelCharacter character) {
    final position = character.position;
    return StageSquadMember(
      operatorId: character.characterKey,
      elite: int.tryParse(character.phase.split('_').last) ?? 0,
      level: character.level,
      skillIndex: character.skillIndex < 0 ? null : character.skillIndex,
      // Some files have 0 or -1 for an operator without a skill.
      skillLevel: math.max(1, character.skillLevel),
      modules: character.modules,
      placedAt: position == null ? null : _position(position),
      hidden: character.hidden,
    );
  }

  /// Whether [token] is off the map when the battle starts; null when it is
  /// no part of this battle at all: a rule takes it off, or it is hidden
  /// and only another difficulty places it.
  bool? _deviceHidden(
    RawTokenInst token,
    StageRuneApplier rules,
    Set<String> placedLater,
    Set<String> placedElsewhere,
  ) {
    final state = rules.deviceState(token.alias);
    if (state ?? !token.hidden) {
      return false;
    }
    if (placedLater.contains(token.alias)) {
      return true;
    }
    final elsewhere = state == false ||
        placedElsewhere.contains(token.alias) ||
        rules.isPlaceable(token.alias);
    // One nothing in the file names may be placed by the level's script.
    return elsewhere ? null : true;
  }

  /// Identifies routes that move an enemy the same way.
  String _routeKey(RawLevelRoute route) {
    String at(RawGridPosition position) => '${position.row},${position.col}';
    return [
      route.motionMode,
      at(route.startPosition),
      at(route.endPosition),
      route.allowDiagonalMove,
      route.visitEveryCheckPoint,
      for (final checkpoint in route.checkpoints)
        '${checkpoint.type}@${at(checkpoint.position)}/${checkpoint.time}',
    ].join(' ');
  }

  bool _isInside(StageMap map, GridPosition position) =>
      position.row >= 0 &&
      position.row < map.height &&
      position.col >= 0 &&
      position.col < map.width;

  String _zoneName(RawZoneEntry zone) {
    return [zone.zoneNameFirst, zone.zoneNameSecond]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(' ');
  }

  /// The enemy as this stage has it: its level's stats with the stage's own
  /// changes on top, then what [rules] do to them. Null when neither
  /// [entry] nor the level defines it. [inRegionData] is false for an
  /// [entry] that is another region's: this one has no page for it.
  StageEnemy? _stageEnemy(
    RawEnemyDbRef ref,
    EnemyEntry? entry,
    int count,
    StageRuneApplier rules, {
    required bool inRegionData,
  }) {
    final overwritten = ref.overwrittenData;
    final base = ref.useDb ? entry : null;
    final hasLevel = base?.levels.containsKey(ref.level) ?? false;
    final baseStats = base?.levels[ref.level] ?? base?.levels[0];
    final EnemyStats ownStats;
    if (baseStats != null) {
      ownStats =
          overwritten == null ? baseStats : _patch(baseStats, overwritten);
    } else if (overwritten != null) {
      ownStats = _stats(overwritten);
    } else {
      return null;
    }
    final renamed = overwritten != null && overwritten.name.defined
        ? overwritten.name.value
        : null;
    final factors = rules.enemyFactors(ref.id);
    final adds = rules.enemyAdds(ref.id);
    final stats = rules.applyRules(ownStats, factors: factors, adds: adds);
    // Only a stat that came out different: 0 × 1.2 is still 0.
    final before = ownStats.toJson();
    final after = stats.toJson();
    final ruleBase = {
      for (final field in {...factors.keys, ...adds.keys})
        if (before[field] != after[field])
          field: (before[field]! as num).toDouble(),
    };
    return StageEnemy(
      enemyId: ref.id,
      name: renamed?.trim() ?? entry?.name ?? ref.id,
      enemyIndex: entry?.enemyIndex,
      levelType: entry?.levelType ?? 'NORMAL',
      count: count,
      stats: stats,
      damageType: entry?.damageType ?? const [],
      abilities: entry?.abilities ?? const [],
      description: entry?.description,
      level: hasLevel ? ref.level : 0,
      overridden: baseStats == null || identical(baseStats, ownStats)
          ? const []
          : _changedFields(baseStats, ownStats),
      ruleBase: ruleBase,
      assumedStats: [
        for (final field in ruleBase.keys)
          if (factors.containsKey(field) && adds.containsKey(field)) field,
      ],
      inRegionData: inRegionData,
      notCounted: switch (overwritten?.notCountInTotal) {
        RawDefined(defined: true, :final value) => value,
        _ => entry?.notCounted ?? false,
      },
    );
  }

  /// The [EnemyStats] fields in which [own] differs from [base].
  List<String> _changedFields(EnemyStats base, EnemyStats own) {
    final before = base.toJson();
    final after = own.toJson();
    return [
      for (final field in {...before.keys, ...after.keys})
        // What the enemy's own row defines is no stat.
        if (field != 'definedAttributes' &&
            jsonEncode(before[field]) != jsonEncode(after[field]))
          field,
    ];
  }

  /// Every field of [data], defined or not: a level 0 entry leaves fields
  /// at their (meaningful) defaults without defining them. [row] is the
  /// table row of this level when [data] is that row laid over level 0; it
  /// says what the level itself defines.
  EnemyStats _stats(RawEnemyData data, {RawEnemyData? row}) {
    final attributes = data.attributes;
    return EnemyStats(
      maxHp: attributes.maxHp.value,
      atk: attributes.atk.value,
      def: attributes.def.value,
      magicResistance: attributes.magicResistance.value,
      moveSpeed: attributes.moveSpeed.value,
      attackSpeed: attributes.attackSpeed.value,
      baseAttackTime: attributes.baseAttackTime.value,
      // Almost no enemy defines it: undefined means the game's default.
      blockCnt: attributes.blockCnt.defined ? attributes.blockCnt.value : 1,
      massLevel: attributes.massLevel.value,
      rangeRadius: data.rangeRadius.value,
      lifePointReduce: data.lifePointReduce.value,
      hpRecoveryPerSec: attributes.hpRecoveryPerSec.value,
      applyWay: data.applyWay.value ?? 'NONE',
      motion: data.motion.value ?? 'WALK',
      immunities: [
        for (final entry in attributes.immunities.entries)
          if (entry.value.value) entry.key,
      ],
      skills: _skills(data.skills ?? const []),
      talents: _values(data.talents ?? const []),
      enemyTags: data.enemyTags.value,
      sp: _sp(data.sp),
      definedAttributes: (row ?? data).definedAttributes,
    );
  }

  EnemySp? _sp(RawEnemySp? sp) {
    return sp == null
        ? null
        : EnemySp(type: sp.spType, max: sp.maxSp, initial: sp.initSp);
  }

  List<EnemySkill> _skills(List<RawEnemySkill> skills) {
    final sorted = [...skills]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return [
      for (final skill in sorted)
        EnemySkill(
          key: skill.prefabKey,
          cooldown: skill.cooldown,
          initCooldown: skill.initCooldown,
          spCost: skill.spCost,
          values: _values(skill.blackboard),
        ),
    ];
  }

  List<EnemyValue> _values(List<RawBlackboard> blackboard) => [
        for (final entry in blackboard)
          EnemyValue(key: entry.key, value: entry.value, text: entry.valueStr),
      ];

  /// [base] with the fields [patch] defines replaced.
  EnemyStats _patch(EnemyStats base, RawEnemyData patch) {
    T pick<T>(RawDefined<T> field, T current) =>
        field.defined ? field.value : current;
    final attributes = patch.attributes;
    final immunities = [...base.immunities];
    for (final MapEntry(key: name, value: field)
        in attributes.immunities.entries) {
      if (!field.defined) {
        continue;
      }
      immunities.remove(name);
      if (field.value) {
        immunities.add(name);
      }
    }
    return EnemyStats(
      maxHp: pick(attributes.maxHp, base.maxHp),
      atk: pick(attributes.atk, base.atk),
      def: pick(attributes.def, base.def),
      magicResistance: pick(attributes.magicResistance, base.magicResistance),
      moveSpeed: pick(attributes.moveSpeed, base.moveSpeed),
      attackSpeed: pick(attributes.attackSpeed, base.attackSpeed),
      baseAttackTime: pick(attributes.baseAttackTime, base.baseAttackTime),
      blockCnt: pick(attributes.blockCnt, base.blockCnt),
      massLevel: pick(attributes.massLevel, base.massLevel),
      rangeRadius: pick(patch.rangeRadius, base.rangeRadius),
      lifePointReduce: pick(patch.lifePointReduce, base.lifePointReduce),
      hpRecoveryPerSec:
          pick(attributes.hpRecoveryPerSec, base.hpRecoveryPerSec),
      applyWay: pick<String?>(patch.applyWay, base.applyWay) ?? base.applyWay,
      motion: pick<String?>(patch.motion, base.motion) ?? base.motion,
      immunities: immunities,
      skills: patch.skills == null ? base.skills : _skills(patch.skills!),
      talents: patch.talents == null ? base.talents : _values(patch.talents!),
      enemyTags: pick(patch.enemyTags, base.enemyTags),
      sp: patch.sp == null ? base.sp : _sp(patch.sp),
      // Still what the enemy's own level row defines; what the stage
      // overrides is worked out where the stage is shown.
      definedAttributes: base.definedAttributes,
    );
  }

  /// Flips the upstream top-row-first grid to bottom-row-first.
  StageMap _map(RawMapData mapData) {
    final rows = mapData.map;
    final height = rows.length;
    final width = height == 0 ? 0 : rows.first.length;
    return StageMap(
      width: width,
      height: height,
      tiles: [
        for (var row = 0; row < height; row++)
          for (final index in rows[height - 1 - row])
            _tile(mapData.tiles[index]),
      ],
    );
  }

  StageTile _tile(RawTile raw) {
    return StageTile(
      tileKey: raw.tileKey,
      heightType: raw.heightType,
      buildableType: raw.buildableType,
      passableMask: raw.passableMask,
    );
  }

  GridPosition _position(RawGridPosition raw) {
    return GridPosition(row: raw.row, col: raw.col);
  }
}

class _LaneBuilder {
  _LaneBuilder({
    required this.motionMode,
    required this.start,
    required this.end,
    required this.fromGate,
  });

  final String motionMode;
  final GridPosition start;
  final GridPosition end;
  final bool fromGate;
  final pathIndexes = <int>[];
  var enemyCount = 0;

  StageLane build() {
    return StageLane(
      motionMode: motionMode,
      start: start,
      end: end,
      fromGate: fromGate,
      pathIndexes: pathIndexes,
      enemyCount: enemyCount,
    );
  }
}
