import 'character.dart';
import 'raw_helpers.dart';

/// `spCharGroups` of `char_meta_table.json`: the versions of an operator by
/// the id of the original, which every group lists first. Most groups have
/// the original alone.
Map<String, List<String>> rawOperatorVersionGroups(Map<String, Object?> json) =>
    {
      for (final MapEntry(:key, :value) in rawMap(json['spCharGroups']).entries)
        key: rawStringList(value),
    };

/// `char_patch_table.json`: the further forms of an operator (Amiya's).
class RawOperatorPatchTable {
  const RawOperatorPatchTable({
    this.formsByOperator = const {},
    this.characters = const {},
    this.unlockStages = const {},
  });

  /// `infos.*.tmplIds` by operator id: every form in the game's order, the
  /// operator's own id among them.
  final Map<String, List<String>> formsByOperator;

  /// `patchChars` by form id, in the shape of the character table.
  final Map<String, RawCharacterEntry> characters;

  /// The stages of `unlockConds.*.conds` by form id.
  final Map<String, List<String>> unlockStages;

  factory RawOperatorPatchTable.fromJson(Map<String, Object?> json) {
    return RawOperatorPatchTable(
      formsByOperator: {
        for (final MapEntry(:key, :value) in rawMap(json['infos']).entries)
          key: rawStringList(rawMap(value)['tmplIds']),
      },
      characters: rawMapOf(json['patchChars'], RawCharacterEntry.fromJson),
      unlockStages: {
        for (final MapEntry(:key, :value)
            in rawMap(json['unlockConds']).entries)
          key: rawListOf(
            rawMap(value)['conds'],
            (cond) => rawString(cond, 'stageId'),
          ).where((id) => id.isNotEmpty).toList(),
      },
    );
  }
}
