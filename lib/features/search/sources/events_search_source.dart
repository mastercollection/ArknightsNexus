import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data_sources/region_code.dart';
import '../../../domain/packs/events.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../events/events_format.dart';
import '../../events/events_providers.dart';
import '../../events/events_tool.dart';
import '../../events/events_widgets.dart' show eventKindIcon;
import '../../shared/app_prefs.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// The region's events by name, and those of the regions ahead that it does
/// not have yet.
class EventsSearchSource extends SearchSource {
  const EventsSearchSource();

  @override
  String get id => 'events';

  @override
  String get titleKey => 'events.tool.title';

  @override
  IconData get icon => eventsTool.icon;

  /// The event pages belong to a tool.
  @override
  bool available(Ref ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == eventsTool.id && tool.available);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final unreleased = ref.watch(includeUnreleasedProvider);
    final index = await ref.watch(eventsSearchIndexProvider.future);
    return searchHitsOf(
      index,
      needle,
      include: (hit) => unreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [eventsDataOfProvider(region)];

  /// An upcoming event has no page while the user leaves out unreleased
  /// content, so it is not found then.
  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    final unreleased = ref.watch(includeUnreleasedProvider);
    final hit =
        (await ref.watch(eventsSearchIndexProvider.future))[hitId]?.value;
    return unreleased || hit?.unreleasedSource == null ? hit : null;
  }

  @override
  String locationOf(String hitId) => eventPath(hitId);
}

final eventsSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final data = await ref.watch(
    eventsDataOfProvider(ref.watch(regionProvider)).future,
  );
  return eventsSearchIndex(data, i18n);
});

/// The events, newest first, then the upcoming ones, soonest first: each with
/// its month, which for an upcoming one is an estimate and says so.
SearchIndex<SearchHit> eventsSearchIndex(EventsData data, NexusI18n i18n) {
  String subtitle(String month, EventKind kind, {required bool isRerun}) =>
      searchSubtitle([
        month,
        eventKindLabel(i18n, kind),
        if (isRerun) i18n.t('events.rerun'),
      ]);
  final hits = withTwinIds([
    for (final event in data.events)
      SearchHit(
        sourceId: 'events',
        id: event.id,
        title: event.name,
        subtitle: subtitle(
          formatEventMonth(i18n, event.startTime),
          event.kind,
          isRerun: event.isRerun,
        ),
        icon: eventKindIcon(event.kind),
      ),
    for (final event in data.upcoming)
      SearchHit(
        sourceId: 'events',
        id: event.id,
        title: event.name,
        subtitle: subtitle(
          event.estimatedStartTime == null
              ? i18n.t('events.upcoming.noEstimate')
              : i18n.t('events.upcoming.estimate', {
                  'month': formatEventMonth(i18n, event.estimatedStartTime!),
                }),
          event.kind,
          isRerun: event.isRerun,
        ),
        icon: eventKindIcon(event.kind),
        unreleasedSource: event.unreleasedSource,
      ),
  ]);
  return SearchIndex([
    for (final hit in hits) SearchEntry(hit, id: hit.id, names: [hit.title]),
  ]);
}
