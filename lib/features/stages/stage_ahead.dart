import '../../domain/packs/events.dart';
import '../../domain/packs/preview.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../events/events_format.dart';
import 'stage_format.dart';

/// The stages the regions ahead have and the region lacks, as the stage
/// pages show them: grouped by event, soonest first, with the names the
/// source region gives them.
class StagesAhead {
  StagesAhead(PreviewData data, this.names)
      : _entries = [
          for (final MapEntry(key: source, value: content)
              in data.bySource.entries)
            for (final stage in content.stages)
              (
                stage: stage,
                ahead: StageAhead(
                  source: source,
                  event: upcomingEventOfZone(names.events, stage.zoneId),
                ),
              ),
        ];

  final StageZoneNames names;
  final List<({StageSummary stage, StageAhead ahead})> _entries;

  bool get isEmpty => _entries.isEmpty;

  late final Map<String, ({StageSummary stage, StageAhead ahead})> _byId = {
    for (final entry in _entries) entry.stage.stageId: entry,
  };

  /// Where the stage [stageId] comes from; null when it is none of these.
  StageAhead? of(String stageId) => _byId[stageId]?.ahead;

  /// The stage [stageId]; null when it is none of these.
  StageSummary? stageOf(String stageId) => _byId[stageId]?.stage;

  /// By event, or by mode for the stages of a permanent one, in the order the
  /// events may come; what has no estimate is last.
  late final List<StageGroup> groups = () {
    final byGroup = <String, List<({StageSummary stage, StageAhead ahead})>>{};
    for (final entry in _entries) {
      final (:stage, :ahead) = entry;
      final group = ahead.event?.id ?? _modeKeyOf(stage) ?? stage.zoneId;
      (byGroup['${ahead.source}|$group'] ??= []).add(entry);
    }
    final groups = [
      for (final entries in byGroup.values)
        StageGroup(
          name: entries.first.ahead.event?.name ??
              aheadZoneName(entries.first.stage, names),
          ahead: entries.first.ahead,
          zones: _zonesOf([for (final entry in entries) entry.stage]),
        ),
    ];
    // Stable: `sort` is not.
    final order = [...groups.indexed]..sort((a, b) {
        final first = a.$2.ahead!.estimatedStartTime;
        final second = b.$2.ahead!.estimatedStartTime;
        if (first == second) {
          return a.$1.compareTo(b.$1);
        }
        return first == null
            ? 1
            : second == null
                ? -1
                : first.compareTo(second);
      });
    return [for (final (_, group) in order) group];
  }();

  late final StageSearch _search = StageSearch(
    [for (final entry in _entries) entry.stage],
    names,
    labelOf: (stage) => aheadLabel(stage, names, of(stage.stageId)?.event),
  );

  /// The stages that have every word of [query], best first.
  List<StageSummary> find(String query) => _search.find(query);

  List<StageZone> _zonesOf(List<StageSummary> stages) {
    final byZone = <String, List<StageSummary>>{};
    for (final stage in stages) {
      // The zones of a mode have no names: they would repeat the group's.
      final zone = _modeKeyOf(stage) == null ? stage.zoneId : '';
      (byZone[zone] ??= []).add(stage);
    }
    return [
      for (final zoneStages in byZone.values)
        StageZone(
          zoneId: zoneStages.first.zoneId,
          name: aheadZoneName(zoneStages.first, names),
          category: StageCategory.of(zoneStages.first),
          stages: zoneStages,
        ),
    ];
  }
}

/// When stages may come: a month that says it is an estimate, or that there
/// is none.
String aheadEstimate(NexusI18n i18n, StageAhead ahead) =>
    switch (ahead.estimatedStartTime) {
      null => i18n.t('events.upcoming.noEstimate'),
      final seconds => i18n.t('events.upcoming.estimate', {
          'month': formatEventMonth(i18n, seconds),
        }),
    };

/// The event of a region ahead that the zone [zoneId] is a part of: the
/// tables name the zones of an event after it (`act56side_zone1`).
UpcomingEvent? upcomingEventOfZone(EventsData? events, String zoneId) {
  UpcomingEvent? found;
  for (final event in events?.upcoming ?? const <UpcomingEvent>[]) {
    if ((zoneId == event.id || zoneId.startsWith('${event.id}_')) &&
        event.id.length > (found?.id.length ?? 0)) {
      found = event;
    }
  }
  return found;
}

/// The name of the mode an Annihilation or Stationary Security Service stage
/// belongs to. The tables have no names for their zones, and the pack that
/// names the region's own does not know those of a region ahead.
String? _modeKeyOf(StageSummary stage) => switch (StageCategory.of(stage)) {
      final StageCategory category
          when category == StageCategory.annihilation ||
              category == StageCategory.security =>
        category.labelKey,
      _ => null,
    };

/// What the zone of [stage], one the region does not have, is called: its
/// own name, else that of its event, else the mode's.
String aheadZoneName(StageSummary stage, StageZoneNames names) {
  final own = stage.zoneName;
  if (own != null && own.trim().isNotEmpty) {
    return own;
  }
  return upcomingEventOfZone(names.events, stage.zoneId)?.name ??
      switch (_modeKeyOf(stage)) {
        final key? => names.i18n.t(key),
        null => stage.zoneId,
      };
}

/// The zone of [stage] with its [event] in front, where the stage stands
/// alone.
String aheadLabel(
  StageSummary stage,
  StageZoneNames names,
  UpcomingEvent? event,
) {
  final zone = aheadZoneName(stage, names);
  return event == null || event.name == zone ? zone : '${event.name} · $zone';
}
