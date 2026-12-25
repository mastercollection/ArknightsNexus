import '../../domain/operator.dart';
import '../../raw_models/building_data.dart';

/// Reads the operators' base (RIIC) skills from `building_data`.
class BaseSkillNormalizer {
  const BaseSkillNormalizer();

  /// Base skills per character id: slot by slot in the table's order, and
  /// within a slot from the first promotion's skill to the last one's. A
  /// buff id the table does not describe is left out.
  Map<String, List<OperatorBaseSkill>> normalize(RawBuildingData building) {
    final result = <String, List<OperatorBaseSkill>>{};
    for (final MapEntry(key: charId, value: char) in building.chars.entries) {
      final skills = <OperatorBaseSkill>[];
      for (final slot in char.slots) {
        for (final entry in slot) {
          final buff = building.buffs[entry.buffId];
          if (buff == null) {
            continue;
          }
          skills.add(
            OperatorBaseSkill(
              buffId: entry.buffId,
              name: buff.buffName,
              description: buff.description,
              roomType: buff.roomType,
              unlockElite: entry.cond.phase,
              unlockLevel: entry.cond.level,
              color: buff.buffColor,
            ),
          );
        }
      }
      if (skills.isNotEmpty) {
        result[charId] = skills;
      }
    }
    return result;
  }
}
