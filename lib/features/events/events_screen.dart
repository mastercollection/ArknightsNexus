import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import 'events_filter.dart';
import 'events_format.dart';
import 'events_providers.dart';
import 'events_tool.dart';
import 'events_widgets.dart';

/// The search text and filters of the event list; back at their defaults
/// once the list is left.
final eventsFilterProvider = StateProvider.autoDispose<EventsFilter>(
  (ref) => const EventsFilter(),
);

/// `/tools/events`: every event of the region newest first, with a dimmed
/// section of the events the regions ahead already had (unless the user left
/// unreleased content out).
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key});

  static const routeName = 'events';

  /// Upcoming tiles shown before "show all": one row of the grid, two tiles
  /// on a phone, so the released events start on the first screen.
  static int upcomingPreview(RdLayout layout) =>
      layout == RdLayout.compact ? 2 : 3;

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  late final TextEditingController _search;
  var _allUpcoming = false;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(eventsFilterProvider).query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String text) {
    final notifier = ref.read(eventsFilterProvider.notifier);
    notifier.state = notifier.state.copyWith(query: text);
  }

  void _openFilters(NexusI18n i18n) {
    showRdFilterSheet(
      context,
      title: i18n.t('kit.filter.title'),
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final data = ref.watch(eventsDataProvider).valueOrNull;
          if (data == null) {
            return const SizedBox.shrink();
          }
          return _FilterPanel(view: _viewOf(ref, data));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final layout = context.rdLayout;
    final filter = ref.watch(eventsFilterProvider);
    final async = ref.watch(eventsDataProvider);
    final sidePanel = layout == RdLayout.expanded;

    final search = RdSearchField(
      controller: _search,
      hintText: i18n.t('events.search.hint'),
      height: layout == RdLayout.compact ? 44 : 40,
      onChanged: _setQuery,
    );
    final header = sidePanel
        ? Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: search,
            ),
          )
        : Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: 8),
              RdIconButton(
                icon: Icons.tune,
                tooltip: filter.activeCount == 0
                    ? i18n.t('kit.filter.title')
                    : i18n.t(
                        'kit.filter.active',
                        {'count': filter.activeCount},
                      ),
                size: layout == RdLayout.compact ? 44 : 40,
                active: filter.activeCount > 0,
                onPressed: async.hasValue ? () => _openFilters(i18n) : null,
              ),
            ],
          );

    return RdToolPage(
      title: i18n.t(eventsTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      headerBottom: header,
      scrollable: false,
      child: async.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => Align(
          alignment: Alignment.topCenter,
          child: RdToolLoading(i18n: i18n),
        ),
        error: (error, _) => Align(
          alignment: Alignment.topCenter,
          child: ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(eventsDataOfProvider),
          ),
        ),
        data: (data) {
          final view = _viewOf(ref, data);
          final list = _EventList(
            view: view,
            allUpcoming: _allUpcoming,
            onToggleUpcoming: () =>
                setState(() => _allUpcoming = !_allUpcoming),
          );
          if (!sidePanel) {
            return list;
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: list),
              const SizedBox(width: 18),
              SizedBox(
                width: RdFilterPanel.sideWidth,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: RdCard(
                    padding: const EdgeInsets.all(16),
                    child: _FilterPanel(view: view),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

EventsView _viewOf(WidgetRef ref, EventsData data) {
  return applyEventsFilter(
    data,
    ref.watch(eventsFilterProvider),
    now: EventService.epochSecondsOf(ref.watch(eventsClockProvider)()),
    lookup: ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty,
    includeUpcoming: ref.watch(includeUnreleasedProvider),
  );
}

/// How much larger than usual the user has text: the cards of a grid have a
/// fixed height, which has to grow with it.
double _textScale(BuildContext context) =>
    math.max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

/// The type, contents and period facets with the reset row.
class _FilterPanel extends ConsumerWidget {
  const _FilterPanel({required this.view});

  final EventsView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(eventsFilterProvider);
    final notifier = ref.read(eventsFilterProvider.notifier);
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => notifier.state = filter.cleared(),
      children: [
        Text(
          i18n.t(
            'events.list.count',
            {'shown': view.shown, 'total': view.total},
          ),
          style: RdText.muted,
        ),
        RdFacetChips<EventKind>(
          facet: RdFacet(
            label: i18n.t('events.filter.kind'),
            options: [
              for (final kind in EventKind.values)
                RdFacetOption(
                  value: kind,
                  label: eventKindLabel(i18n, kind),
                  count: view.kindCounts[kind],
                ),
            ],
            selected: filter.kinds,
            onChanged: (kinds) =>
                notifier.state = filter.copyWith(kinds: kinds),
          ),
        ),
        RdFacetChips<EventContent>(
          facet: RdFacet(
            label: i18n.t('events.filter.contents'),
            options: [
              for (final content in EventContent.values)
                RdFacetOption(
                  value: content,
                  label: i18n.t('events.content.${content.name}'),
                  count: view.contentCounts[content],
                ),
            ],
            selected: filter.contents,
            onChanged: (contents) =>
                notifier.state = filter.copyWith(contents: contents),
          ),
        ),
        RdFacetChips<EventPeriod>(
          facet: RdFacet(
            label: i18n.t('events.filter.period'),
            single: true,
            options: [
              for (final period in EventPeriod.values)
                RdFacetOption(
                  value: period,
                  label: i18n.t('events.period.${period.name}'),
                  count: view.periodCounts[period],
                ),
            ],
            selected: {if (filter.period case final period?) period},
            onChanged: (periods) => notifier.state = filter.copyWith(
              period: () => periods.isEmpty ? null : periods.first,
            ),
          ),
        ),
      ],
    );
  }
}

/// The upcoming section and the released events, built as they scroll in.
class _EventList extends ConsumerWidget {
  const _EventList({
    required this.view,
    required this.allUpcoming,
    required this.onToggleUpcoming,
  });

  final EventsView view;
  final bool allUpcoming;
  final VoidCallback onToggleUpcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final clock = ref.watch(eventsClockProvider);
    final compact = context.rdLayout == RdLayout.compact;

    if (view.shown == 0) {
      final filtered = ref.watch(eventsFilterProvider).activeCount > 0;
      return Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('events.empty.title'),
          message: view.total == 0
              ? i18n.t('events.empty.none')
              : i18n.t('events.empty.filtered'),
          action: filtered
              ? RdButton(
                  label: i18n.t('kit.filter.reset'),
                  variant: RdButtonVariant.tonal,
                  onPressed: () {
                    final notifier = ref.read(eventsFilterProvider.notifier);
                    notifier.state = notifier.state.cleared();
                  },
                )
              : null,
        ),
      );
    }

    final preview = EventsScreen.upcomingPreview(context.rdLayout);
    final upcoming = allUpcoming || view.upcoming.length <= preview
        ? view.upcoming
        : view.upcoming.sublist(0, preview);
    const gap = 12.0;
    final textScale = _textScale(context);
    return CustomScrollView(
      slivers: [
        if (view.upcoming.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: i18n.t('events.upcoming.title'),
              count: view.upcoming.length,
              note: i18n.t('events.upcoming.note'),
              action: view.upcoming.length > preview
                  ? RdButton(
                      label: allUpcoming
                          ? i18n.t('events.upcoming.less')
                          : i18n.t(
                              'events.upcoming.all',
                              {'count': view.upcoming.length},
                            ),
                      variant: RdButtonVariant.ghost,
                      height: 36,
                      onPressed: onToggleUpcoming,
                    )
                  : null,
            ),
          ),
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 420,
              mainAxisExtent: (compact ? 110 : 114) * textScale,
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
            ),
            itemCount: upcoming.length,
            itemBuilder: (context, index) => _UpcomingTile(
              key: ValueKey('event-upcoming-${upcoming[index].id}'),
              event: upcoming[index],
              lookup: lookup,
              i18n: i18n,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 22)),
        ],
        if (view.events.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: i18n.t('events.released.title'),
              count: view.events.length,
            ),
          ),
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 520,
              mainAxisExtent: 158 * textScale,
              crossAxisSpacing: gap,
              mainAxisSpacing: gap,
            ),
            itemCount: view.events.length,
            itemBuilder: (context, index) {
              final event = view.events[index];
              return _EventCard(
                key: ValueKey('event-card-${event.id}'),
                event: event,
                lookup: lookup,
                i18n: i18n,
                clock: clock,
              );
            },
          ),
        ],
        // The frame leaves the end of a page's own list to the page.
        SliverToBoxAdapter(child: SizedBox(height: compact ? 24 : 48)),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    this.note,
    this.action,
  });

  final String title;
  final int count;
  final String? note;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    final action = this.action;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The button goes to its own line when large text needs the room.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: RdHeading(title)),
                  const SizedBox(width: 8),
                  RdPill(label: '$count'),
                ],
              ),
              if (action != null) action,
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 4),
            Text(note, style: RdText.small),
          ],
        ],
      ),
    );
  }
}

/// One line of badges. Badges that do not fit are cut off, not wrapped: the
/// cards of a grid all have the same height.
class _PillRow extends StatelessWidget {
  const _PillRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final height = 24 * _textScale(context);
    return SizedBox(
      height: height,
      child: ClipRect(
        child: Wrap(
          spacing: 6,
          // A second line starts below the clip.
          runSpacing: height,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      ),
    );
  }
}

/// A released event: picture, kind, name, dates, what it has, the operator
/// it gives and, while it matters, the time left.
class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.lookup,
    required this.i18n,
    required this.clock,
    super.key,
  });

  final EventEntry event;
  final EventsLookup lookup;
  final NexusI18n i18n;

  /// The pages' clock.
  final DateTime Function() clock;

  /// "Stages 24 · Currencies 1 · T3+ materials 3", without the zeros.
  String _counts() {
    return [
      if (event.stageCount > 0)
        i18n.t('events.card.stages', {'count': event.stageCount}),
      if (event.currencies.isNotEmpty)
        i18n.t('events.card.currencies', {'count': event.currencies.length}),
      if (event.drops.isNotEmpty)
        i18n.t('events.card.drops', {'count': event.drops.length}),
      if (event.signIn case final signIn? when signIn.orundum > 0)
        i18n.t('events.card.orundum', {'count': signIn.orundum}),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final counts = _counts();
    final status = eventStatusChip(event, i18n, clock);
    final operator = event.operators.isEmpty ? null : event.operators.first;
    final radius = BorderRadius.circular(RdRadii.tile);
    return Semantics(
      button: true,
      label: i18n.t('events.open', {'name': event.name}),
      child: Material(
        color: RdColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.line2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(eventPath(event.id)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      EventIcon(event: event, size: 58),
                      const SizedBox(width: 12),
                      Expanded(child: _texts(counts)),
                    ],
                  ),
                ),
                // Under the picture too: on a phone the text column alone
                // has no room for an operator and the time left.
                if (operator != null || status != null)
                  LayoutBuilder(
                    builder: (context, constraints) => Row(
                      children: [
                        Expanded(
                          child: operator == null
                              ? const SizedBox.shrink()
                              : Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: EventOperatorChip(
                                    operatorId: operator.id,
                                    name: operator.name ??
                                        lookup.operators[operator.id]?.name ??
                                        operator.id,
                                    isOutfit: operator.isOutfit,
                                    i18n: i18n,
                                    dense: true,
                                  ),
                                ),
                        ),
                        if (status != null) ...[
                          const SizedBox(width: 8),
                          // Shrinks only where large text would leave the
                          // operator no room.
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: constraints.maxWidth * 0.65,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: status,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _texts(String counts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PillRow(
          children: [
            EventKindPill(kind: event.kind, i18n: i18n),
            if (event.isRerun) RdPill(label: i18n.t('events.rerun')),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          event.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: RdColors.text,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          formatEventDates(i18n, event),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: RdText.small,
        ),
        if (counts.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            counts,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: RdColors.text2),
          ),
        ],
      ],
    );
  }
}

/// An event of a region ahead: dimmed, with its source-language name, the
/// unreleased badge and an estimated month.
class _UpcomingTile extends StatelessWidget {
  const _UpcomingTile({
    required this.event,
    required this.lookup,
    required this.i18n,
    super.key,
  });

  final UpcomingEvent event;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final estimate = event.estimatedStartTime;
    final operators = [
      for (final id in event.operatorIds)
        if (lookup.operators[id]?.name case final name?) name,
    ];
    final when = estimate == null
        ? i18n.t('events.upcoming.noEstimate')
        : i18n.t(
            'events.upcoming.estimate',
            {'month': formatEventMonth(i18n, estimate)},
          );
    final radius = BorderRadius.circular(RdRadii.tile);
    return Opacity(
      opacity: 0.72,
      child: Semantics(
        button: true,
        label: i18n.t('events.open', {'name': event.name}),
        child: Material(
          color: RdColors.surface1,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: const BorderSide(color: RdColors.line2),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push(eventPath(event.id)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PillRow(
                    children: [
                      UnreleasedBadge(
                        label: unreleasedLabel(i18n, event.unreleasedSource),
                      ),
                      EventKindPill(kind: event.kind, i18n: i18n),
                      if (event.isRerun) RdPill(label: i18n.t('events.rerun')),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    event.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: RdColors.text,
                    ),
                  ),
                  const Spacer(),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: when,
                          style: estimate == null
                              ? null
                              : const TextStyle(color: RdColors.estimate),
                        ),
                        for (final name in operators)
                          TextSpan(text: ' · $name'),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
