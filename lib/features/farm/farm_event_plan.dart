import '../../domain/packs/events.dart';
import '../../domain/penguin_matrix.dart';
import '../../domain/stage.dart';
import '../../services/event_service.dart';
import '../../services/farming_service.dart';
import '../plan/plan_farm_route.dart';
import 'farm_providers.dart' show FarmFilters;

/// Where an event stands in the region.
enum FarmEventPhase {
  running,

  /// In the region's own event list, with a start that has not come.
  announced,

  /// Only a region ahead had it: no date, only an estimated month.
  upcoming,
}

/// How many of an item a stage was seen to drop.
class FarmMeasure {
  const FarmMeasure({
    required this.server,
    required this.samples,
    required this.quantity,
    required this.ahead,
  });

  final PenguinServer server;

  /// Reported clears.
  final int samples;

  /// Items those clears dropped.
  final int quantity;

  /// Whether it was measured while the event ran on the CN server, and not
  /// in the running event of the user's own statistics.
  final bool ahead;

  /// Items per clear.
  double get dropRate => quantity / samples;

  bool get enough => samples >= FarmFilters.defaultMinSamples;
}

/// One material on one stage of an event.
class FarmEventDrop {
  const FarmEventDrop({
    required this.material,
    required this.stageId,
    required this.code,
    this.stageKnown = false,
    this.sanity,
    this.frequency,
    this.isRare = false,
    this.measure,
    this.permanent,
  });

  final FarmMaterial material;
  final String stageId;
  final String code;

  /// Whether the region has the stage, so that it has a page.
  final bool stageKnown;

  /// Null when the region's stage list does not have the stage yet.
  final int? sanity;

  /// The game's word (`USUAL`); it never stands for a number.
  final String? frequency;

  /// The stage's rare extra, not its regular drop.
  final bool isRare;

  /// Null when nobody reported the stage.
  final FarmMeasure? measure;

  /// The permanent stage that gives [material] for the least sanity, on the
  /// user's own statistics server.
  final FarmStageRow? permanent;

  double? get sanityPerItem {
    final sanity = this.sanity;
    final measure = this.measure;
    return sanity == null || sanity <= 0 || measure == null
        ? null
        : sanity / measure.dropRate;
  }

  /// How much of the sanity an item takes on [permanent] is saved here: 0.2
  /// for a fifth less, negative when the event takes more. Our own rule for
  /// what a good event stage is. Null unless both stages were measured, and
  /// often enough: five lucky clears would beat every stage.
  double? get saving {
    if (!(measure?.enough ?? false) ||
        (permanent?.samples ?? 0) < FarmFilters.defaultMinSamples) {
      return null;
    }
    final here = sanityPerItem;
    final there = permanent?.sanityPerItem;
    return here == null || there == null ? null : 1 - here / there;
  }
}

/// An event with stages worth farming materials on.
class FarmEvent {
  const FarmEvent({
    required this.id,
    required this.name,
    required this.kind,
    required this.phase,
    required this.drops,
    this.startTime,
    this.endTime,
    this.estimatedStartTime,
    this.isRerun = false,
    this.originalName,
    this.unreleasedSource,
  });

  final String id;

  /// In the language of [unreleasedSource] when that is set.
  final String name;
  final EventKind kind;
  final FarmEventPhase phase;

  /// In the order of the event's stages.
  final List<FarmEventDrop> drops;

  /// The region's dates in epoch seconds; null for an upcoming event.
  final int? startTime;
  final int? endTime;

  /// See [UpcomingEvent.estimatedStartTime]: good for a month, not a day.
  final int? estimatedStartTime;
  final bool isRerun;

  /// What the region calls the first run of an upcoming rerun.
  final String? originalName;

  /// Region code of an upcoming event's data (`cn`).
  final String? unreleasedSource;
}

/// Whether [event] can be in a [FarmEventPlan] at [now], as far as its own
/// entry tells: it runs or is announced, does not stay for good, and its
/// stages drop upgrade materials.
bool farmListsEvent(EventEntry event, DateTime now) =>
    !event.isPermanent &&
    event.endTime > EventService.epochSecondsOf(now) &&
    event.drops.any((drop) => drop.stageIds.isNotEmpty);

/// The events of a region that drop upgrade materials of tier 3 or higher:
/// the running ones (the one ending first first), the announced ones and
/// what a region ahead already had (soonest first).
///
/// `ahead` is the CN matrix with closed zones: what players measured there
/// while the event ran. It stands in wherever the user's own statistics have
/// no count of a stage, or too few clears to go by.
///
/// `stagesAhead` are the stages the region lacks that have a page here.
class FarmEventPlan {
  FarmEventPlan({
    required EventsData events,
    required FarmingTable table,
    PenguinMatrix? ahead,
    Set<String> stagesAhead = const {},
    required DateTime now,
  }) : events = _build(events, table, _AheadRates(ahead), stagesAhead, now);

  final List<FarmEvent> events;

  Iterable<FarmEvent> phase(FarmEventPhase phase) =>
      events.where((event) => event.phase == phase);

  static List<FarmEvent> _build(
    EventsData data,
    FarmingTable table,
    _AheadRates ahead,
    Set<String> stagesAhead,
    DateTime now,
  ) {
    final seconds = EventService.epochSecondsOf(now);
    final permanent = <String, FarmStageRow?>{};
    FarmStageRow? permanentOf(FarmMaterial material) =>
        permanent.putIfAbsent(material.item.itemId, () {
          return bestFarmStage(
            FarmMaterial(
              item: material.item,
              kind: material.kind,
              tier: material.tier,
              stages: material.ranked(permanentOnly: true),
            ),
          );
        });

    FarmEvent? own(EventEntry event, FarmEventPhase phase) {
      final byStage = <String, List<EventDrop>>{};
      for (final drop in event.drops) {
        for (final stageId in drop.stageIds) {
          (byStage[stageId] ??= []).add(drop);
        }
      }
      final drops = <FarmEventDrop>[];
      for (final zone in event.zones) {
        for (final entry in zone.stages) {
          final stage = table.stage(entry.stageId);
          if (stage != null && stage.apCost <= 0) {
            // Paid with tickets: nothing to spend sanity on.
            continue;
          }
          for (final drop in byStage[entry.stageId] ?? const <EventDrop>[]) {
            final material = table.material(drop.itemId);
            if (material == null) {
              continue;
            }
            final here = phase == FarmEventPhase.running
                ? _measuredHere(table, material, entry.stageId)
                : null;
            drops.add(
              FarmEventDrop(
                material: material,
                stageId: entry.stageId,
                code: entry.code,
                stageKnown: stage != null,
                sanity: stage?.apCost,
                frequency: stage == null ? null : _wordOf(stage, drop),
                isRare: drop.isRare,
                measure: here != null && here.enough
                    ? here
                    : ahead.of(
                          entry.stageId,
                          drop.itemId,
                          rerun: event.isRerun,
                        ) ??
                        here,
                permanent: permanentOf(material),
              ),
            );
          }
        }
      }
      return drops.isEmpty
          ? null
          : FarmEvent(
              id: event.id,
              name: event.name,
              kind: event.kind,
              phase: phase,
              drops: drops,
              startTime: event.startTime,
              endTime: event.endTime,
              isRerun: event.isRerun,
            );
    }

    final running = data.openAt(seconds);
    final announced = [
      for (final event in data.events)
        if (event.startTime > seconds && !event.isPermanent) event,
    ]..sort((a, b) => a.startTime.compareTo(b.startTime));

    return [
      for (final event in running) own(event, FarmEventPhase.running),
      for (final event in announced) own(event, FarmEventPhase.announced),
      for (final event in data.upcoming)
        _upcoming(data, event, table, ahead, stagesAhead, permanentOf),
    ].nonNulls.toList();
  }

  static FarmEvent? _upcoming(
    EventsData data,
    UpcomingEvent event,
    FarmingTable table,
    _AheadRates ahead,
    Set<String> stagesAhead,
    FarmStageRow? Function(FarmMaterial material) permanentOf,
  ) {
    final drops = [
      for (final stage in event.farmStages)
        for (final drop in stage.drops)
          if (table.material(drop.itemId) case final material?)
            FarmEventDrop(
              material: material,
              stageId: stage.stageId,
              code: stage.code,
              // The region had the first run of a rerun, with its stages.
              stageKnown: table.stage(stage.stageId) != null ||
                  stagesAhead.contains(stage.stageId),
              sanity: stage.sanity,
              frequency: drop.occPercent,
              isRare: drop.isRare,
              measure: ahead.of(
                stage.stageId,
                drop.itemId,
                rerun: event.isRerun,
              ),
              permanent: permanentOf(material),
            ),
    ];
    return drops.isEmpty
        ? null
        : FarmEvent(
            id: event.id,
            name: event.name,
            kind: event.kind,
            phase: FarmEventPhase.upcoming,
            drops: drops,
            estimatedStartTime: event.estimatedStartTime,
            isRerun: event.isRerun,
            originalName:
                event.isRerun ? _originalName(data, drops.first.stageId) : null,
            unreleasedSource: event.unreleasedSource,
          );
  }

  /// A rerun keeps the stage ids of its first run, which begin with that
  /// event's id: `act46side_07`.
  static String? _originalName(EventsData data, String stageId) {
    final cut = stageId.indexOf('_');
    return cut <= 0 ? null : data.event(stageId.substring(0, cut))?.name;
  }

  static String? _wordOf(StageSummary stage, EventDrop drop) {
    final type = drop.isRare ? 'SPECIAL' : 'NORMAL';
    for (final reward in stage.rewards) {
      if (reward.id == drop.itemId && reward.dropType == type) {
        return reward.occPercent;
      }
    }
    return null;
  }

  /// What the user's statistics count in the running event; its permanent
  /// copy is another stage.
  static FarmMeasure? _measuredHere(
    FarmingTable table,
    FarmMaterial material,
    String stageId,
  ) {
    for (final row in material.stages) {
      if (row.stage.stageId == stageId && !row.permanentCopy) {
        return FarmMeasure(
          server: table.matrix!.server,
          samples: row.samples,
          quantity: row.quantity,
          ahead: false,
        );
      }
    }
    return null;
  }
}

/// The rows of the CN matrix with closed zones, by stage and item.
class _AheadRates {
  _AheadRates(this.matrix) {
    for (final row in matrix?.rows ?? const <PenguinMatrixEntry>[]) {
      // A stage that was open twice has a row per period: the newer one.
      final key = (row.stageId, row.itemId);
      final known = _rows[key];
      if (known == null || (row.start ?? 0) > (known.start ?? 0)) {
        _rows[key] = row;
      }
    }
  }

  final PenguinMatrix? matrix;
  final _rows = <(String, String), PenguinMatrixEntry>{};

  /// A rerun was counted under an id of its own next to the first run: its
  /// row, or the first run's when there is none, never both added up.
  FarmMeasure? of(String stageId, String itemId, {required bool rerun}) {
    final row = (rerun
            ? _rows[('$stageId${FarmStageRow.rerunSuffix}', itemId)]
            : null) ??
        _rows[(stageId, itemId)];
    return row == null
        ? null
        : FarmMeasure(
            server: matrix!.server,
            samples: row.times,
            quantity: row.quantity,
            ahead: true,
          );
  }
}
