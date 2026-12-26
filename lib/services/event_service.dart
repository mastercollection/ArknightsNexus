import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/events.dart';
import 'normalizers/packs/events_pack.dart';
import 'pack_service.dart';

/// The events of a region, from its published `events` pack, and their
/// missions from `events_missions`.
///
/// Every method throws `PackUnavailableFailure` when the pack cannot be
/// loaded; `ToolFailureView` shows it. `PackService` keeps the decoded pack,
/// so calling these again costs nothing.
class EventService {
  const EventService(this._packs);

  final PackService _packs;

  /// Every event, the upcoming ones, and the names of event, tower and
  /// Annihilation zones.
  Future<EventsData> load(RegionCode region) => _packs.load(region, eventsPack);

  /// The missions of every event; only an event's page needs them.
  Future<EventMissionsData> loadMissions(RegionCode region) =>
      _packs.load(region, eventsMissionsPack);

  /// Null for an id the region does not have.
  Future<EventEntry?> event(RegionCode region, String eventId) async =>
      (await load(region)).event(eventId);

  /// The events running at [now] (the device's time when null), the one
  /// ending first first. A mode that stays has no end to count down to
  /// (`EventEntry.isPermanent`) and is listed only with [includePermanent],
  /// after the others.
  Future<List<EventEntry>> openEvents(
    RegionCode region, {
    DateTime? now,
    bool includePermanent = false,
  }) async {
    return (await load(region)).openAt(
      epochSecondsOf(now ?? DateTime.now()),
      includePermanent: includePermanent,
    );
  }

  /// The event a stage zone belongs to; null for a zone of no event.
  Future<EventEntry?> eventOfZone(RegionCode region, String zoneId) async =>
      (await load(region)).eventOfZone(zoneId);

  /// What to call a zone the stage table leaves nameless: the event, the
  /// SSS tower or the Annihilation region.
  Future<String?> zoneTitle(RegionCode region, String zoneId) async =>
      (await load(region)).zoneTitle(zoneId);

  /// Empty for an event without missions.
  Future<List<EventMission>> missionsOf(
    RegionCode region,
    String eventId,
  ) async {
    return (await loadMissions(region)).missions[eventId] ?? const [];
  }

  /// The pack's times are epoch seconds.
  static int epochSecondsOf(DateTime time) =>
      time.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond;

  static DateTime dateTimeOf(int epochSeconds) =>
      DateTime.fromMillisecondsSinceEpoch(
        epochSeconds * Duration.millisecondsPerSecond,
      );
}

final eventServiceProvider = Provider<EventService>((ref) {
  return EventService(ref.watch(packServiceProvider));
});
