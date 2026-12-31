import '../../../core/errors/app_failure.dart';
import '../../../data_sources/arknights_data_source.dart';
import '../../../domain/packs/operator_forms.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/battle_equip.dart';
import '../../../raw_models/building_data.dart';
import '../../../raw_models/character.dart';
import '../../../raw_models/favor_table.dart';
import '../../../raw_models/gamedata_const.dart';
import '../../../raw_models/handbook_info.dart';
import '../../../raw_models/handbook_team.dart';
import '../../../raw_models/item_table.dart';
import '../../../raw_models/operator_forms_tables.dart';
import '../../../raw_models/range_table.dart';
import '../../../raw_models/skill.dart';
import '../../../raw_models/uniequip.dart';
import '../game_text.dart';
import '../operator_normalizer.dart';

/// Amiya's other forms, reserve operators and alternate versions; see
/// [OperatorFormsData].
const operatorFormsPack = OperatorFormsPackSpec();

const _metaTable = 'char_meta_table.json';
const _patchTable = 'char_patch_table.json';

/// Reads the region's own tables only, with the snapshot's normalizer, so an
/// operator here has everything one of the snapshot has.
final class OperatorFormsPackSpec extends PackSpec<OperatorFormsData> {
  const OperatorFormsPackSpec();

  @override
  String get id => 'operator_forms';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [
        _metaTable,
        _patchTable,
        ArknightsDataSource.characterTableFile,
        ArknightsDataSource.skillTableFile,
        ArknightsDataSource.gamedataConstFile,
        ArknightsDataSource.rangeTableFile,
        ArknightsDataSource.uniequipTableFile,
        ArknightsDataSource.battleEquipTableFile,
        ArknightsDataSource.favorTableFile,
        ArknightsDataSource.itemTableFile,
        ArknightsDataSource.handbookTeamTableFile,
        ArknightsDataSource.handbookInfoTableFile,
        ArknightsDataSource.buildingDataFile,
      ];

  @override
  Map<String, OperatorFormsData> normalize(PackInput input) {
    Map<String, Object?> table(String name) {
      final json = input.tables[name];
      if (json == null) {
        throw ParseFailure('$name is missing', source: name);
      }
      // The snapshot's normalizers expect the texts `decodeGameTable` gives.
      return cleanGameTable(json);
    }

    final characters = RawCharacterTable.fromJson(
      table(ArknightsDataSource.characterTableFile),
    ).characters;
    final patch = RawOperatorPatchTable.fromJson(table(_patchTable));
    final formIds = {
      for (final MapEntry(key: baseId, value: ids)
          in patch.formsByOperator.entries)
        for (final id in ids)
          if (id != baseId && patch.characters.containsKey(id)) id: baseId,
    };
    final reserveIds = {
      for (final MapEntry(key: id, value: character) in characters.entries)
        if (character.isNotObtainable &&
            character.profession != 'TOKEN' &&
            character.profession != 'TRAP')
          id,
    };

    final operators = const OperatorNormalizer().normalize(
      region: input.region,
      characters: RawCharacterTable(
        characters: {...characters, ...patch.characters},
      ),
      skills: RawSkillTable.fromJson(table(ArknightsDataSource.skillTableFile)),
      constants: RawGameDataConst.fromJson(
        table(ArknightsDataSource.gamedataConstFile),
      ),
      ranges: RawRangeTable.fromJson(table(ArknightsDataSource.rangeTableFile)),
      uniequip: RawUniequipTable.fromJson(
        table(ArknightsDataSource.uniequipTableFile),
      ),
      battleEquip: RawBattleEquipTable.fromJson(
        table(ArknightsDataSource.battleEquipTableFile),
      ),
      favor: RawFavorTable.fromJson(table(ArknightsDataSource.favorTableFile)),
      items: RawItemTable.fromJson(table(ArknightsDataSource.itemTableFile)),
      handbook: RawHandbookTeamTable.fromJson(
        table(ArknightsDataSource.handbookTeamTableFile),
      ),
      handbookInfo: RawHandbookInfoTable.fromJson(
        table(ArknightsDataSource.handbookInfoTableFile),
      ),
      building: RawBuildingData.fromJson(
        table(ArknightsDataSource.buildingDataFile),
      ),
      ids: {...formIds.keys, ...reserveIds},
    );
    final byId = {for (final operator in operators) operator.id: operator};

    return {
      '': OperatorFormsData(
        forms: [
          for (final MapEntry(key: id, value: baseId) in formIds.entries)
            OperatorForm(
              operator: byId[id]!,
              baseId: baseId,
              unlockStageIds: patch.unlockStages[id] ?? const [],
            ),
        ],
        // The snapshot's order: by handbook, rarity and name.
        reserve: [
          for (final operator in operators)
            if (reserveIds.contains(operator.id)) operator,
        ],
        versions: {
          for (final group
              in rawOperatorVersionGroups(table(_metaTable)).values)
            if (group.length > 1)
              for (final id in group) id: group,
        },
      ),
    };
  }

  @override
  Map<String, Object?> encode(OperatorFormsData data) => data.toJson();

  @override
  OperatorFormsData decode(Map<String, Object?> json) =>
      OperatorFormsData.fromJson(json);
}
