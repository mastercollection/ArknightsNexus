import '../../domain/packs/events.dart';

/// Where an entry of the home strip is in time.
enum HomeEventState {
  /// Its stages (or its sign-in, its season) are open.
  running,

  /// It is over, but its rewards can still be claimed.
  claimable,

  /// The one that opens next.
  next,
}

/// An event or a season of a permanent mode as the home strip shows it.
final class HomeEventEntry {
  const HomeEventEntry._({
    required this.id,
    required this.name,
    required this.state,
    required this.start,
    required this.end,
    this.eventKind,
    this.modeKind,
    this.topicId,
    this.notice,
    this.unreleasedSource,
  });

  /// The event's id, or the banner's for a season.
  final String id;
  final String name;
  final HomeEventState state;

  /// The span the entry counts through, in epoch seconds: the period itself
  /// or, for a [HomeEventState.claimable] entry, the days after it. [end] is
  /// the last second. For an event of a region ahead both are null when the
  /// tables give no way to estimate it, and [start] is an estimate.
  final int? start;
  final int? end;

  /// Set for an event, null for a season.
  final EventKind? eventKind;

  /// Set for a season, null for an event.
  final EventModeKind? modeKind;

  /// The theme of Integrated Strategies a season opens.
  final String? topicId;

  /// The line of a season's banner that applies now, when it is a later one
  /// than its name.
  final String? notice;

  /// The region ahead that already had the event; null for what the
  /// region's own table lists.
  final String? unreleasedSource;

  /// How much of the span is over, from 0 to 1; null for what has not begun.
  double? progressAt(int now) {
    final start = this.start;
    final end = this.end;
    if (state == HomeEventState.next || start == null || end == null) {
      return null;
    }
    final length = end - start;
    return length <= 0 ? 1 : ((now - start) / length).clamp(0.0, 1.0);
  }
}

/// What the home strip lists at [now] (epoch seconds): what runs, the one
/// ending first first, then what only has rewards left to claim, then the
/// one entry that opens next. A mode that stays is never listed: it has no
/// end to count down to.
///
/// The next entry comes from the region's own table. Only when that has
/// nothing scheduled, and [includeUpcoming] is true, it is the first stage
/// event of a region ahead whose estimated month is not over yet: the
/// estimate is measured on stage events, and sign-ins often stay in one
/// region.
List<HomeEventEntry> homeEventEntries(
  EventsData data, {
  required int now,
  bool includeUpcoming = true,
}) {
  final running = <HomeEventEntry>[];
  final claimable = <HomeEventEntry>[];
  final scheduled = <HomeEventEntry>[];
  final withStages = <String>{};

  for (final event in data.events) {
    if (event.isPermanent) {
      continue;
    }
    if (event.isClaimableAt(now)) {
      claimable.add(_ofEvent(event, HomeEventState.claimable));
    } else if (event.isOpenAt(now)) {
      running.add(_ofEvent(event, HomeEventState.running));
    } else if (event.startTime > now) {
      scheduled.add(_ofEvent(event, HomeEventState.next));
      if (event.hasStages) {
        withStages.add(event.id);
      }
    }
  }
  for (final window in data.modeWindows) {
    if (window.isPermanent) {
      continue;
    }
    if (window.isOpenAt(now)) {
      running.add(_ofWindow(window, HomeEventState.running, now));
    } else if (window.start > now) {
      scheduled.add(_ofWindow(window, HomeEventState.next, now));
      withStages.add(window.id);
    }
  }

  int byEnd(HomeEventEntry a, HomeEventEntry b) {
    final order = a.end!.compareTo(b.end!);
    return order != 0 ? order : a.id.compareTo(b.id);
  }

  running.sort(byEnd);
  claimable.sort(byEnd);
  // A side story and its sign-in open together: the one with stages leads.
  scheduled.sort((a, b) {
    final byStart = a.start!.compareTo(b.start!);
    if (byStart != 0) {
      return byStart;
    }
    final byStages = (withStages.contains(b.id) ? 1 : 0) -
        (withStages.contains(a.id) ? 1 : 0);
    return byStages != 0 ? byStages : a.id.compareTo(b.id);
  });

  final next = scheduled.isNotEmpty
      ? scheduled.first
      : includeUpcoming
          ? _nextUpcoming(data, now)
          : null;
  return [...running, ...claimable, if (next != null) next];
}

/// The first moment after [now] (epoch seconds) at which
/// [homeEventEntries] gives another list; null when nothing is left to
/// change.
int? nextHomeEventChange(EventsData data, {required int now}) {
  int? next;
  void at(int time) {
    if (time > now && (next == null || time < next!)) {
      next = time;
    }
  }

  for (final event in data.events) {
    if (!event.isPermanent) {
      at(event.startTime);
      at(event.endTime + 1);
      at(event.rewardEndTime + 1);
    }
  }
  for (final window in data.modeWindows) {
    if (!window.isPermanent) {
      at(window.start);
      at(window.end + 1);
      for (final node in window.nodes) {
        at(node.at);
      }
    }
  }
  return next;
}

HomeEventEntry _ofEvent(EventEntry event, HomeEventState state) {
  final claim = state == HomeEventState.claimable;
  return HomeEventEntry._(
    id: event.id,
    name: event.name,
    state: state,
    start: claim ? event.endTime : event.startTime,
    end: claim ? event.rewardEndTime : event.endTime,
    eventKind: event.kind,
  );
}

HomeEventEntry _ofWindow(
  EventModeWindow window,
  HomeEventState state,
  int now,
) {
  return HomeEventEntry._(
    id: window.id,
    name: window.name,
    state: state,
    start: window.start,
    end: window.end,
    modeKind: window.kind,
    topicId: window.topicId,
    notice: window.noticeAt(now),
  );
}

HomeEventEntry? _nextUpcoming(EventsData data, int now) {
  final today = DateTime.fromMillisecondsSinceEpoch(
    now * Duration.millisecondsPerSecond,
  );
  // An estimate is a month, so one from earlier this month still stands.
  final month = DateTime(today.year, today.month).millisecondsSinceEpoch ~/
      Duration.millisecondsPerSecond;
  for (final event in data.upcoming) {
    final estimate = event.estimatedStartTime;
    if (event.hasStages &&
        !event.isPermanent &&
        estimate != null &&
        estimate >= month) {
      return HomeEventEntry._(
        id: event.id,
        name: event.name,
        state: HomeEventState.next,
        start: estimate,
        end: null,
        eventKind: event.kind,
        unreleasedSource: event.unreleasedSource,
      );
    }
  }
  return null;
}
