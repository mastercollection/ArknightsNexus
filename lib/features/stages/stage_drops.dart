import '../../domain/stage.dart';
import '../../services/farming_service.dart';

/// How the reward card groups what a stage gives.
enum StageDropGroup {
  /// Once: for the first clear and the first three stars.
  first('stages.rewards.first'),
  regular('stages.rewards.regular'),
  special('stages.rewards.special'),
  extra('stages.rewards.extra'),

  /// Not in the stage's reward list, but in what players reported.
  measured('stages.rewards.measured');

  const StageDropGroup(this.labelKey);

  final String labelKey;

  static StageDropGroup of(String dropType) => switch (dropType) {
        'ONCE' || 'COMPLETE' => first,
        'NORMAL' => regular,
        'SPECIAL' || 'CONDITION_DROP' => special,
        _ => extra,
      };
}

/// One reward of a stage, with what Penguin Statistics measured of it.
class StageDrop {
  const StageDrop({
    required this.id,
    required this.group,
    this.reward,
    this.row,
    this.rank,
    this.rankedStages = 0,
    this.hasSources = false,
  });

  final String id;
  final StageDropGroup group;

  /// The entry of the stage's reward list; null for a [StageDropGroup.measured]
  /// drop.
  final StageReward? reward;

  /// The measured drop; null while there is none for this stage, and the
  /// game's own word for the chance is what is left to show.
  final FarmStageRow? row;

  /// This stage's place among the [rankedStages] that drop the item now,
  /// least sanity per item first, from 1. Null for a stage without a sanity
  /// cost and for one with too few reported clears to compare.
  final int? rank;
  final int rankedStages;

  /// Whether any stage has a measured drop of the item now.
  final bool hasSources;
}

/// What [stage] gives, by group in the order of [StageDropGroup]; groups
/// without a drop are left out.
///
/// [table] adds the measured drops. Only stages with [minSamples] reported
/// clears are ranked. A reward listed as a regular and as an extra drop has
/// one measured rate for both, shown at the first of them.
Map<StageDropGroup, List<StageDrop>> stageDrops(
  StageSummary stage,
  FarmingTable? table, {
  required int minSamples,
}) {
  final byGroup = {
    for (final group in StageDropGroup.values) group: <StageDrop>[],
  };
  final measured = <String>{};

  StageDrop drop(String id, StageDropGroup group, StageReward? reward) {
    final material = group == StageDropGroup.first ? null : table?.material(id);
    if (material == null || !measured.add(id)) {
      return StageDrop(id: id, group: group, reward: reward);
    }
    final row = _rowOf(stage, material);
    final ranked = [
      for (final other in material.ranked(minSamples: minSamples))
        if (other.sanityPerItem != null) other,
    ];
    final place = row == null ? -1 : ranked.indexOf(row);
    return StageDrop(
      id: id,
      group: group,
      reward: reward,
      row: row,
      rank: place < 0 ? null : place + 1,
      rankedStages: ranked.length,
      hasSources: material.stages.isNotEmpty,
    );
  }

  final rewards = [...stage.rewards];
  for (final group in StageDropGroup.values) {
    for (final reward in rewards) {
      if (StageDropGroup.of(reward.dropType) == group) {
        byGroup[group]!.add(drop(reward.id, group, reward));
      }
    }
  }
  final matrix = table?.matrix;
  if (matrix != null) {
    final ids = {
      stage.stageId,
      '${stage.stageId}${FarmStageRow.permanentCopySuffix}',
    };
    for (final entry in matrix.rows) {
      if (!ids.contains(entry.stageId) || measured.contains(entry.itemId)) {
        continue;
      }
      final found = drop(entry.itemId, StageDropGroup.measured, null);
      // A row of a drop period that is over is not one of this table.
      if (found.row != null) {
        byGroup[StageDropGroup.measured]!.add(found);
      }
    }
  }
  byGroup.removeWhere((_, drops) => drops.isEmpty);
  return byGroup;
}

/// The row of [stage] itself, before the one of its permanent copy.
FarmStageRow? _rowOf(StageSummary stage, FarmMaterial material) {
  FarmStageRow? copy;
  for (final row in material.stages) {
    if (row.stage.stageId != stage.stageId) {
      continue;
    }
    if (!row.permanentCopy) {
      return row;
    }
    copy ??= row;
  }
  return copy;
}
