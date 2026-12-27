import '../../domain/packs/events.dart';
import '../../domain/packs/stories.dart';

/// The story of [event]; null when the archive has none, as for a sign-in or
/// a boss event. A rerun has the story of its first run. A chapter of the
/// main story that opened as an event goes by its number in the archive and
/// by another id in the events, so there the stages tell.
StorySet? storySetOfEvent(StoriesData stories, EventEntry event) {
  if (stories.set(event.id) ?? stories.set(event.originalId ?? '')
      case final set?) {
    return set;
  }
  for (final zone in event.zones) {
    for (final stage in zone.stages) {
      if (stories.episodesAt(stage.stageId).firstOrNull case (final set, _)) {
        return set;
      }
    }
  }
  return null;
}

/// The event [set] was told in, its first run; null for a set without one.
EventEntry? eventOfStorySet(EventsData events, StorySet set) {
  switch (set.kind) {
    case StoryKind.record:
      return null;
    case StoryKind.event || StoryKind.mini:
      return events.event(set.id);
    case StoryKind.main:
      final stageIds = {
        for (final episode in set.episodes)
          if (episode.stageId case final id?) id,
      };
      return [
        for (final event in events.events)
          if (event.zones.any(
            (zone) =>
                zone.stages.any((stage) => stageIds.contains(stage.stageId)),
          ))
            event,
      ].fold<EventEntry?>(
        null,
        (first, event) =>
            first == null || event.startTime < first.startTime ? event : first,
      );
  }
}
