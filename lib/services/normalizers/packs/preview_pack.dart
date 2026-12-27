import 'dart:convert';

import '../../../core/errors/app_failure.dart';
import '../../../data_sources/arknights_data_source.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/operator.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/preview.dart';
import '../../../raw_models/battle_equip.dart';
import '../../../raw_models/building_data.dart';
import '../../../raw_models/character.dart';
import '../../../raw_models/enemy_database.dart';
import '../../../raw_models/enemy_handbook.dart';
import '../../../raw_models/favor_table.dart';
import '../../../raw_models/gamedata_const.dart';
import '../../../raw_models/item_table.dart';
import '../../../raw_models/range_table.dart';
import '../../../raw_models/stage_table.dart';
import '../../../raw_models/uniequip.dart';
import '../../../raw_models/zone_table.dart';
import '../game_text.dart';
import '../item_normalizer.dart';
import '../operator_normalizer.dart';
import '../recruit_normalizer.dart';
import '../reference_normalizer.dart';
import '../stage_normalizer.dart';

/// What regions ahead have and this one lacks: enemies, stages, items,
/// modules, recruitment operators and devices; see [PreviewData].
const previewPack = PreviewPackSpec();

/// The snapshot's normalizers over the tables of the regions ahead
/// ([aheadRegionsOf]), keeping what the region's own tables do not have.
///
/// A region with one ahead of it gets every shard, an empty one included, so
/// that a shard that cannot be loaded means a failure and not "nothing new".
final class PreviewPackSpec extends PackSpec<PreviewData> {
  const PreviewPackSpec();

  @override
  String get id => 'preview';

  @override
  int get formatVersion => 1;

  // 2: the devices. 3: `EnemyEntry.notCounted`. 4: no stages of zones the
  // game does not show.
  @override
  int get buildRevision => 4;

  /// What tells an entry the region has from one it lacks.
  @override
  List<String> get tables => const [
        ArknightsDataSource.enemyDatabaseFile,
        ArknightsDataSource.stageTableFile,
        ArknightsDataSource.itemTableFile,
        ArknightsDataSource.uniequipTableFile,
        ArknightsDataSource.characterTableFile,
        ArknightsDataSource.gachaTableFile,
        ArknightsDataSource.gamedataConstFile,
      ];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  List<String> get sourceTables => const [
        ArknightsDataSource.enemyDatabaseFile,
        ArknightsDataSource.enemyHandbookTableFile,
        ArknightsDataSource.stageTableFile,
        ArknightsDataSource.zoneTableFile,
        ArknightsDataSource.itemTableFile,
        ArknightsDataSource.uniequipTableFile,
        ArknightsDataSource.battleEquipTableFile,
        ArknightsDataSource.rangeTableFile,
        ArknightsDataSource.favorTableFile,
        ArknightsDataSource.characterTableFile,
        ArknightsDataSource.gachaTableFile,
        ArknightsDataSource.gamedataConstFile,
      ];

  @override
  Map<String, PreviewData> normalize(PackInput input) {
    if (input.sources.isEmpty) {
      return const {};
    }
    final known = _Known(_CleanTables(input.tables));
    final contents = {
      for (final MapEntry(key: region, value: source) in input.sources.entries)
        region.value: _contentOf(_CleanTables(source.tables), known),
    };

    PreviewData shard(PreviewContent Function(PreviewContent content) part) =>
        PreviewData(
          bySource: contents.map((key, value) => MapEntry(key, part(value))),
        );
    return {
      PreviewShard.enemies:
          shard((content) => PreviewContent(enemies: content.enemies)),
      PreviewShard.stages:
          shard((content) => PreviewContent(stages: content.stages)),
      PreviewShard.items:
          shard((content) => PreviewContent(items: content.items)),
      PreviewShard.modules:
          shard((content) => PreviewContent(modules: content.modules)),
      PreviewShard.recruit: shard(
        (content) => PreviewContent(recruitAdded: content.recruitAdded),
      ),
      PreviewShard.terms:
          shard((content) => PreviewContent(terms: content.terms)),
      PreviewShard.devices:
          shard((content) => PreviewContent(devices: content.devices)),
    };
  }

  /// What the source of [tables] has beyond [known], which then knows it
  /// too.
  static PreviewContent _contentOf(_CleanTables tables, _Known known) {
    const stageNormalizer = StageNormalizer();
    const itemNormalizer = ItemNormalizer();
    final stageTable =
        RawStageTable.fromJson(tables[ArknightsDataSource.stageTableFile]);
    final itemTable =
        RawItemTable.fromJson(tables[ArknightsDataSource.itemTableFile]);
    final characters = RawCharacterTable.fromJson(
      tables[ArknightsDataSource.characterTableFile],
    );

    final enemies = stageNormalizer.enemies(
      RawEnemyDatabase.fromJson({
        for (final MapEntry(key: id, value: levels)
            in tables[ArknightsDataSource.enemyDatabaseFile].entries)
          if (known.enemies.add(id)) id: levels,
      }),
      RawEnemyHandbookTable.fromJson(
        tables[ArknightsDataSource.enemyHandbookTableFile],
      ),
    );
    final stages = [
      for (final stage in stageNormalizer.summaries(
        stageTable,
        RawZoneTable.fromJson(tables[ArknightsDataSource.zoneTableFile]),
      ))
        if (!_isHiddenZone(stage.zoneName) && known.stages.add(stage.stageId))
          stage,
    ];
    final items = [
      for (final item in itemNormalizer.normalize(
        itemTable,
        stageTable,
        RawBuildingData.fromJson(const {}),
      ))
        if (known.items.add(item.itemId)) item,
    ];

    final modules = <String, List<OperatorModule>>{};
    final sourceModules = const OperatorNormalizer().modules(
      uniequip: RawUniequipTable.fromJson(
        tables[ArknightsDataSource.uniequipTableFile],
      ),
      battleEquip: RawBattleEquipTable.fromJson(
        tables[ArknightsDataSource.battleEquipTableFile],
      ),
      ranges:
          RawRangeTable.fromJson(tables[ArknightsDataSource.rangeTableFile]),
      favor: RawFavorTable.fromJson(tables[ArknightsDataSource.favorTableFile]),
      // The materials the region has under its own names, like the costs of
      // unreleased operators.
      items: RawItemTable(items: {...itemTable.items, ...known.itemRows}),
    );
    for (final MapEntry(key: operatorId, value: list)
        in sourceModules.entries) {
      if (!known.operators.contains(operatorId)) {
        continue;
      }
      final added = [
        for (final module in list)
          if (known.modules.add(module.uniEquipId)) module,
      ];
      if (added.isNotEmpty) {
        modules[operatorId] = added;
      }
    }

    final recruitAdded = [
      // Without the region's own pool nothing can be told to be new.
      if (known.hasRecruitPool)
        for (final entry in const RecruitNormalizer()
            .normalize(tables[ArknightsDataSource.gachaTableFile], characters)
            .pool)
          if (known.recruited.add(entry.operatorId)) entry,
    ];

    final descriptions = RawGameDataConst.fromJson(
      tables[ArknightsDataSource.gamedataConstFile],
    ).termDescriptions();
    final terms = <String, String>{};
    final pending = _termIdsIn(
      jsonEncode(
        PreviewContent(
          enemies: enemies,
          stages: stages,
          items: items,
          modules: modules,
        ).toJson(),
      ),
    ).toList();
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      final description = descriptions[id];
      if (description != null && known.terms.add(id)) {
        terms[id] = description;
        pending.addAll(_termIdsIn(description));
      }
    }

    final reference =
        const ReferenceNormalizer().normalize(characters: characters);
    final devices = {
      for (final MapEntry(key: id, value: name) in reference.traps.entries)
        if (known.devices.add(id))
          id: (
            name: name,
            description: reference.trapDescriptions[id] ?? '',
          ),
    };

    return PreviewContent(
      enemies: enemies,
      stages: stages,
      items: items,
      modules: modules,
      devices: devices,
      recruitAdded: recruitAdded,
      terms: {for (final id in terms.keys.toList()..sort()) id: terms[id]!},
    );
  }

  /// Whether a zone's [name] is a note for the game's makers that it is not
  /// shown (`RPG关卡（不展示）`, two stages of a minigame): no field of the
  /// zone table says so. Only CN, the first to have a zone, has such a name.
  static bool _isHiddenZone(String? name) => name?.contains('不展示') ?? false;

  @override
  Map<String, Object?> encode(PreviewData data) => data.toJson();

  @override
  PreviewData decode(Map<String, Object?> json) => PreviewData.fromJson(json);
}

/// What the region has itself, and what an earlier source gave.
class _Known {
  factory _Known(_CleanTables tables) {
    final characters = RawCharacterTable.fromJson(
      tables[ArknightsDataSource.characterTableFile],
    );
    final recruited = {
      for (final entry in const RecruitNormalizer()
          .normalize(tables[ArknightsDataSource.gachaTableFile], characters)
          .pool)
        entry.operatorId,
    };
    final items =
        RawItemTable.fromJson(tables[ArknightsDataSource.itemTableFile]).items;
    return _Known._(
      enemies: tables[ArknightsDataSource.enemyDatabaseFile].keys.toSet(),
      stages: const ItemNormalizer()
          .stageCodeMap(
            RawStageTable.fromJson(tables[ArknightsDataSource.stageTableFile]),
          )
          .keys
          .toSet(),
      items: {for (final item in items.values) item.itemId},
      itemRows: items,
      modules: RawUniequipTable.fromJson(
        tables[ArknightsDataSource.uniequipTableFile],
      ).equipDict.keys.toSet(),
      operators: characters.characters.keys.toSet(),
      devices: const ReferenceNormalizer()
          .normalize(characters: characters)
          .traps
          .keys
          .toSet(),
      recruited: recruited,
      hasRecruitPool: recruited.isNotEmpty,
      terms: RawGameDataConst.fromJson(
        tables[ArknightsDataSource.gamedataConstFile],
      ).termDescriptions().keys.toSet(),
    );
  }

  const _Known._({
    required this.enemies,
    required this.stages,
    required this.items,
    required this.itemRows,
    required this.modules,
    required this.operators,
    required this.devices,
    required this.recruited,
    required this.hasRecruitPool,
    required this.terms,
  });

  final Set<String> enemies;
  final Set<String> stages;
  final Set<String> items;

  /// The region's own items, in its language.
  final Map<String, RawItemEntry> itemRows;
  final Set<String> modules;

  /// The region's own, the unobtainable ones included.
  final Set<String> operators;

  /// Those the region has a name for.
  final Set<String> devices;
  final Set<String> recruited;
  final bool hasRecruitPool;
  final Set<String> terms;
}

/// Tables with the texts the snapshot's normalizers expect
/// ([cleanGameTable]); those the packs of a region share stay as they are.
class _CleanTables {
  _CleanTables(this._tables);

  final Map<String, Map<String, Object?>> _tables;

  Map<String, Object?> operator [](String name) {
    final json = _tables[name];
    if (json == null) {
      throw ParseFailure('$name is missing', source: name);
    }
    return cleanGameTable(json);
  }
}

final _termLink = RegExp(r'<\$([^<>]+)>');

/// The ids of the terms [text] links (`<$ba.stun>`).
Iterable<String> _termIdsIn(String text) =>
    _termLink.allMatches(text).map((match) => match.group(1)!.trim());
