import '../../domain/packs/events.dart';

/// Whose sanity costs an event's page shows, where that has to be said.
enum EventCostNote {
  /// The permanent record's.
  record,

  /// The run's, on a page that lists the stages of the record: the pack does
  /// not have the record's costs.
  eventOnly,
}

/// The sanity costs of an event's stages.
///
/// A page that lists the stages of the permanent record shows the record's
/// costs, any other page those of the run, and the record's beside them
/// where they differ (CW-6 costs 15 in the event and 12 in the record).
class EventStageCosts {
  EventStageCosts({
    required EventEntry event,
    required Map<String, int> recordCosts,
    required Map<String, int> tableCosts,
  })  : _record = event.stageSource == EventStageSource.record,
        _recordCosts = recordCosts,
        _tableCosts = tableCosts {
    final stages = [
      for (final zone in event.zones)
        for (final stage in zone.stages)
          if (!stage.isStory) stage,
    ];
    final differing = [
      for (final stage in stages)
        if (recordCosts.containsKey(stage.stageId)) stage,
    ];
    if (_record) {
      note = differing.isNotEmpty
          ? EventCostNote.record
          : recordCosts.isEmpty && stages.any((stage) => costOf(stage) != null)
              ? EventCostNote.eventOnly
              : null;
      recordDifferences = const [];
    } else {
      note = null;
      recordDifferences = [
        if (event.retroId != null)
          for (final stage in differing)
            (stage: stage, cost: recordCosts[stage.stageId]!),
      ];
    }
  }

  final bool _record;
  final Map<String, int> _recordCosts;
  final Map<String, int> _tableCosts;

  late final EventCostNote? note;

  /// On the page of a run whose event has a permanent record: the stages
  /// that cost something else there, with that cost.
  late final List<({EventStage stage, int cost})> recordDifferences;

  /// Null for a stage without a battle, one the stage table does not have,
  /// and one the table gives no sanity cost (paid with tickets).
  int? costOf(EventStage stage) {
    if (stage.isStory) {
      return null;
    }
    if (_record) {
      // 0 is an answer here: OF-1 is free in the record.
      if (_recordCosts[stage.stageId] case final cost?) {
        return cost;
      }
    }
    final cost = _tableCosts[stage.stageId] ?? 0;
    return cost > 0 ? cost : null;
  }
}
