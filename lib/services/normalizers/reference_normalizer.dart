import '../../domain/region_reference.dart';
import '../../raw_models/building_data.dart';
import '../../raw_models/character.dart';
import '../../raw_models/enemy_handbook.dart';
import '../../raw_models/gamedata_const.dart';
import '../../raw_models/handbook_team.dart';
import '../../raw_models/stage_table.dart';
import '../../raw_models/uniequip.dart';
import '../../raw_models/zone_table.dart';

/// Builds the snapshot's [RegionReference]: the names behind the raw ids of
/// the other blocks, and a few small tables.
class ReferenceNormalizer {
  const ReferenceNormalizer();

  /// Every table is optional and every map is built on its own: a table
  /// that is not given, or a part of one that cannot be read, leaves its map
  /// empty and the others as they are.
  RegionReference normalize({
    RawHandbookTeamTable? handbook,
    RawUniequipTable? uniequip,
    RawGameDataConst? constants,
    RawBuildingData? building,
    RawEnemyHandbookTable? enemyHandbook,
    RawStageTable? stages,
    RawCharacterTable? characters,
    RawZoneTable? zones,
  }) {
    return RegionReference(
      powers: _soft(const {}, () => _powers(handbook)),
      subProfessions:
          _soft(const {}, () => _subProfessions(uniequip, constants)),
      rooms: _soft(const {}, () => building?.roomNames ?? const {}),
      races: _soft(const {}, () => enemyHandbook?.raceNames ?? const {}),
      enemyGrades: _soft(const [], () => _enemyGrades(enemyHandbook)),
      tiles: _soft(const {}, () => _tiles(stages)),
      traps: _soft(const {}, () => _traps(characters)),
      trapDescriptions: _soft(const {}, () => _trapDescriptions(characters)),
      zoneOpenDays: _soft(const {}, () => zones?.weeklyOpenDays ?? const {}),
      forcedOpen: _soft(const [], () => _forcedOpen(stages)),
    );
  }

  T _soft<T>(T empty, T Function() build) {
    try {
      return build();
    } catch (_) {
      return empty;
    }
  }

  /// Ids and names as `RawHandbookTeamTable.powerNames` reads them.
  Map<String, PowerInfo> _powers(RawHandbookTeamTable? handbook) {
    final result = <String, PowerInfo>{};
    for (final MapEntry(:key, value: power)
        in (handbook?.powers ?? const <String, RawPowerEntry>{}).entries) {
      final id = power.powerId.trim().isEmpty ? key : power.powerId;
      final name = power.powerName.trim();
      if (id.trim().isEmpty || name.isEmpty) {
        continue;
      }
      result[id] = PowerInfo(
        name: name,
        level: power.powerLevel,
        order: power.orderNum,
      );
    }
    return result;
  }

  Map<String, SubProfessionInfo> _subProfessions(
    RawUniequipTable? uniequip,
    RawGameDataConst? constants,
  ) {
    final damageKinds =
        constants?.subProfessionDamageTypePairs ?? const <String, String>{};
    return {
      for (final MapEntry(key: id, value: name)
          in (uniequip?.subProfNames() ?? const <String, String>{}).entries)
        id: SubProfessionInfo(name: name, damageKind: damageKinds[id] ?? ''),
    };
  }

  List<EnemyGradeRow> _enemyGrades(RawEnemyHandbookTable? enemyHandbook) {
    return [
      for (final row
          in enemyHandbook?.levelInfoList ?? const <RawEnemyLevelInfo>[])
        if (row.classLevel.trim().isNotEmpty)
          EnemyGradeRow(
            grade: row.classLevel,
            ranges: {
              for (final MapEntry(key: attribute, value: bracket)
                  in row.brackets.entries)
                attribute: EnemyGradeRange(min: bracket.min, max: bracket.max),
            },
          ),
    ];
  }

  Map<String, TileInfo> _tiles(RawStageTable? stages) {
    return {
      for (final MapEntry(key: tileKey, value: tile)
          in (stages?.tileInfo ?? const <String, RawTileInfo>{}).entries)
        if (tile.name.trim().isNotEmpty)
          tileKey: TileInfo(
            name: tile.name.trim(),
            description: tile.description.trim(),
            isFunctional: tile.isFunctional,
          ),
    };
  }

  /// The `TRAP` entries of the character table: what a level's devices are.
  Map<String, String> _traps(RawCharacterTable? characters) {
    return {
      for (final MapEntry(key: id, value: character)
          in (characters?.characters ?? const <String, RawCharacterEntry>{})
              .entries)
        if (character.profession == 'TRAP' && character.name.trim().isNotEmpty)
          id: character.name.trim(),
    };
  }

  /// What the game says of the devices of [_traps]; it is silent on most.
  Map<String, String> _trapDescriptions(RawCharacterTable? characters) {
    return {
      for (final id in _traps(characters).keys)
        if (characters!.characters[id]?.description?.trim() case final text?
            when text.isNotEmpty)
          id: text,
    };
  }

  /// In the table's order.
  List<ForcedOpenPeriod> _forcedOpen(RawStageTable? stages) {
    return [
      for (final MapEntry(:key, value: period)
          in (stages?.forceOpenTable ?? const <String, RawForceOpen>{}).entries)
        ForcedOpenPeriod(
          id: period.id.trim().isEmpty ? key : period.id,
          startTime: period.startTime,
          endTime: period.endTime,
          zoneIds: period.forceOpenList,
        ),
    ];
  }
}
