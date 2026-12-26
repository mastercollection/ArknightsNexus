import '../../domain/packs/events.dart';
import 'events_providers.dart';

/// What an event has, as the contents filter names it.
enum EventContent {
  stages,
  drops,
  operator,
  outfit,
  missions,
  record,
  rerun,
}

/// Where an event is in time.
enum EventPeriod { running, scheduled, ended }

/// The search text and filters of the event list.
class EventsFilter {
  const EventsFilter({
    this.query = '',
    this.kinds = const {},
    this.contents = const {},
    this.period,
  });

  final String query;

  /// Any of these; all kinds when empty.
  final Set<EventKind> kinds;

  /// All of these.
  final Set<EventContent> contents;
  final EventPeriod? period;

  /// Number of filters in effect; the search text is not one.
  int get activeCount =>
      kinds.length + contents.length + (period == null ? 0 : 1);

  EventsFilter copyWith({
    String? query,
    Set<EventKind>? kinds,
    Set<EventContent>? contents,
    EventPeriod? Function()? period,
  }) {
    return EventsFilter(
      query: query ?? this.query,
      kinds: kinds ?? this.kinds,
      contents: contents ?? this.contents,
      period: period == null ? this.period : period(),
    );
  }

  /// The same search without filters.
  EventsFilter cleared() => EventsFilter(query: query);
}

/// The list a filter leaves, with what each facet option would match.
class EventsView {
  const EventsView({
    required this.events,
    required this.upcoming,
    required this.total,
    required this.kindCounts,
    required this.contentCounts,
    required this.periodCounts,
  });

  /// Newest first.
  final List<EventEntry> events;

  /// Soonest first.
  final List<UpcomingEvent> upcoming;

  /// Released and upcoming events before any filter.
  final int total;

  /// Matches of each option with the rest of the filter as it is.
  final Map<EventKind, int> kindCounts;
  final Map<EventContent, int> contentCounts;
  final Map<EventPeriod, int> periodCounts;

  int get shown => events.length + upcoming.length;
}

bool eventHasContent(EventEntry event, EventContent content) {
  return switch (content) {
    EventContent.stages => event.hasStages,
    EventContent.drops => event.drops.isNotEmpty,
    EventContent.operator => event.operators.any((e) => !e.isOutfit),
    EventContent.outfit => event.operators.any((e) => e.isOutfit),
    EventContent.missions => event.missionCount > 0,
    EventContent.record => event.retroId != null,
    EventContent.rerun => event.isRerun,
  };
}

/// What the source region's event list says of an upcoming event; the rest
/// is unknown until it is released here.
bool upcomingHasContent(UpcomingEvent event, EventContent content) {
  return switch (content) {
    EventContent.stages => event.hasStages,
    EventContent.operator => event.operatorIds.isNotEmpty,
    EventContent.rerun => event.isRerun,
    _ => false,
  };
}

EventPeriod eventPeriodOf(EventEntry event, int now) {
  if (now < event.startTime) {
    return EventPeriod.scheduled;
  }
  return now <= event.endTime ? EventPeriod.running : EventPeriod.ended;
}

String _fold(String text) => text.trim().toLowerCase();

bool _matchesQuery(Iterable<String?> texts, String query) {
  if (query.isEmpty) {
    return true;
  }
  for (final text in texts) {
    if (text != null && text.toLowerCase().contains(query)) {
      return true;
    }
  }
  return false;
}

/// Applies [filter] to [data] at [now] (epoch seconds). The search covers
/// event names and ids, currency names and reward-operator names; [lookup]
/// names the operators of upcoming events. [includeUpcoming] false leaves
/// upcoming events out altogether, of the total and the counts too.
EventsView applyEventsFilter(
  EventsData data,
  EventsFilter filter, {
  required int now,
  EventsLookup lookup = EventsLookup.empty,
  bool includeUpcoming = true,
}) {
  final ahead = includeUpcoming ? data.upcoming : const <UpcomingEvent>[];
  final query = _fold(filter.query);

  bool eventQuery(EventEntry event) => _matchesQuery(
        [
          event.name,
          event.id,
          for (final currency in event.currencies) currency.name,
          for (final operator in event.operators) operator.name,
        ],
        query,
      );
  bool upcomingQuery(UpcomingEvent event) => _matchesQuery(
        [
          event.name,
          event.id,
          for (final id in event.operatorIds) lookup.operators[id]?.name,
        ],
        query,
      );

  bool kindOk(EventKind kind, Set<EventKind> kinds) =>
      kinds.isEmpty || kinds.contains(kind);

  final events = <EventEntry>[];
  final upcoming = <UpcomingEvent>[];
  final kindCounts = {for (final kind in EventKind.values) kind: 0};
  final contentCounts = {for (final content in EventContent.values) content: 0};
  final periodCounts = {for (final period in EventPeriod.values) period: 0};

  /// One entry through every facet: it is listed when all agree, and it
  /// counts for an option when the other facets agree.
  void visit({
    required EventKind kind,
    required EventPeriod period,
    required bool Function(EventContent content) has,
    required void Function() add,
  }) {
    final kindMatch = kindOk(kind, filter.kinds);
    final contentMatch = filter.contents.every(has);
    final periodMatch = filter.period == null || filter.period == period;
    if (contentMatch && periodMatch) {
      kindCounts[kind] = kindCounts[kind]! + 1;
    }
    if (kindMatch && periodMatch && contentMatch) {
      for (final content in EventContent.values) {
        if (has(content)) {
          contentCounts[content] = contentCounts[content]! + 1;
        }
      }
    }
    if (kindMatch && contentMatch) {
      periodCounts[period] = periodCounts[period]! + 1;
    }
    if (kindMatch && contentMatch && periodMatch) {
      add();
    }
  }

  for (final event in data.events) {
    if (!eventQuery(event)) {
      continue;
    }
    visit(
      kind: event.kind,
      period: eventPeriodOf(event, now),
      has: (content) => eventHasContent(event, content),
      add: () => events.add(event),
    );
  }
  for (final event in ahead) {
    if (!upcomingQuery(event)) {
      continue;
    }
    visit(
      kind: event.kind,
      // Not released here yet, whatever the estimate says.
      period: EventPeriod.scheduled,
      has: (content) => upcomingHasContent(event, content),
      add: () => upcoming.add(event),
    );
  }

  return EventsView(
    events: events,
    upcoming: upcoming,
    total: data.events.length + ahead.length,
    kindCounts: kindCounts,
    contentCounts: contentCounts,
    periodCounts: periodCounts,
  );
}
