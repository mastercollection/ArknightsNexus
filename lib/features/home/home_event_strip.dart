import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../crisis/crisis_history_providers.dart';
import '../crisis/crisis_tool.dart';
import '../events/events_format.dart';
import '../events/events_providers.dart';
import '../events/events_tool.dart';
import '../events/events_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../ra/ra_tool.dart';
import '../rogue/rogue_tool.dart';
import '../shared/app_prefs.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'home_events.dart';
import 'home_section_header.dart';
import 'home_ticker.dart';

/// What runs in the selected region now: events, seasons of the permanent
/// modes, rewards left to claim, and the entry that opens next. Nothing at
/// all while the event data is loading or not available; the rest of home
/// does not depend on it. [gap] is the space kept below the strip.
class HomeEventStrip extends ConsumerWidget {
  const HomeEventStrip({required this.compact, this.gap = 0, super.key});

  final bool compact;
  final double gap;

  /// Width of a tile in the phone scroller; the next one shows at the edge.
  static const _phoneTileWidth = 292.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(eventsDataProvider);
    final loaded = events.hasError ? null : events.valueOrNull;
    if (loaded == null) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    final clock = ref.watch(eventsClockProvider);
    final includeUpcoming = ref.watch(includeUnreleasedProvider);
    final tools = ref.watch(nexusToolsProvider);
    final eventPages = tools.offers(eventsTool);
    final roguePages = tools.offers(rogueTool);
    final contractPages = tools.offers(crisisTool);
    final raPages = tools.offers(raTool);
    final raOpen = ref.watch(raAvailableSeasonsProvider);
    final opened = EventService.epochSecondsOf(clock());
    // The history of the contract, only while a season of it can be listed.
    final contracts = contractPages &&
            loaded.modeWindows.any(
              (window) =>
                  window.kind == EventModeKind.contingencyContract &&
                  window.end >= opened,
            )
        ? ref.watch(crisisHistoryProvider).valueOrNull
        : null;

    /// The page of [entry]; null for a mode without one.
    String? targetOf(HomeEventEntry entry) {
      if (entry.modeKind == null) {
        return eventPages ? eventPath(entry.id) : null;
      }
      switch (entry.modeKind!) {
        case EventModeKind.integratedStrategies:
          final topicId = entry.topicId;
          return topicId != null && roguePages ? roguePath(topicId) : null;
        case EventModeKind.contingencyContract:
          // A banner has the start of its season and nothing else of it.
          final season = contracts?.seasons
              .where((season) => season.start == entry.start)
              .firstOrNull;
          return !contractPages
              ? null
              : season == null
                  ? crisisHistoryPath
                  : crisisHistorySeasonPath(season.id);
        case EventModeKind.reclamationAlgorithm:
          final season = raSeasonOfBanner(entry.id, raOpen);
          return !raPages
              ? null
              : season == null
                  ? raTool.path
                  : raSeasonPath(season.id);
      }
    }

    return HomeTicker(
      clock: clock,
      nextChange: (now) {
        final change = nextHomeEventChange(
          loaded,
          now: EventService.epochSecondsOf(now),
        );
        return change == null ? null : EventService.dateTimeOf(change);
      },
      builder: (context, time) {
        final now = EventService.epochSecondsOf(time);
        final entries = homeEventEntries(
          loaded,
          now: now,
          includeUpcoming: includeUpcoming,
        );
        if (entries.isEmpty) {
          return const SizedBox.shrink();
        }
        final tiles = [
          for (final entry in entries)
            _EventTile(
              key: Key('home-event-${entry.id}'),
              entry: entry,
              now: now,
              clock: clock,
              i18n: i18n,
              target: targetOf(entry),
            ),
        ];
        return Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: Semantics(
            container: true,
            child: Column(
              key: const Key('home-events'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HomeSectionHeader(
                  title: i18n.t('rd.home.events.title'),
                  linkLabel: i18n.t('rd.home.events.all'),
                  linkKey: const Key('home-events-all'),
                  onLink:
                      eventPages ? () => context.push(eventsTool.path) : null,
                ),
                const SizedBox(height: 4),
                if (compact && tiles.length > 1)
                  _scroller(tiles)
                else
                  RdAutoGrid(
                    minTileWidth: 300,
                    maxColumns: 4,
                    equalHeight: true,
                    children: tiles,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// One row that scrolls sideways and bleeds into the page padding.
  Widget _scroller(List<Widget> tiles) {
    return SingleChildScrollView(
      key: const Key('home-events-scroller'),
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, tile) in tiles.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              SizedBox(width: _phoneTileWidth, child: tile),
            ],
          ],
        ),
      ),
    );
  }
}

/// `04-14 16:00`, in the device's time zone.
String _shortTime(int epochSeconds) {
  String two(int value) => value.toString().padLeft(2, '0');
  final time = EventService.dateTimeOf(epochSeconds);
  return '${formatEventShortDate(epochSeconds)} '
      '${two(time.hour)}:${two(time.minute)}';
}

IconData _modeIcon(EventModeKind kind) => switch (kind) {
      EventModeKind.integratedStrategies => Icons.explore_outlined,
      EventModeKind.contingencyContract => Icons.gavel_outlined,
      EventModeKind.reclamationAlgorithm => Icons.terrain_outlined,
    };

/// One entry: kind, name, dates and the time left. The tables have no banner
/// art, so an icon of the kind stands in its place.
class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.entry,
    required this.now,
    required this.clock,
    required this.i18n,
    required this.target,
    super.key,
  });

  final HomeEventEntry entry;
  final int now;
  final DateTime Function() clock;
  final NexusI18n i18n;

  /// The location a tap pushes; null for an entry without a page.
  final String? target;

  Widget _kindPill() {
    final event = entry.eventKind;
    if (event != null) {
      return EventKindPill(kind: event, i18n: i18n);
    }
    return RdPill(
      label: i18n.t('rd.home.events.mode.${entry.modeKind!.name}'),
      color: RdColors.accentSoft,
      textColor: RdColors.accentText,
    );
  }

  /// The local-time window, the claiming deadline or the estimated month.
  String _when() {
    final start = entry.start;
    final end = entry.end;
    if (entry.unreleasedSource != null) {
      return start == null
          ? i18n.t('events.upcoming.noEstimate')
          : i18n.t(
              'events.upcoming.estimate',
              {'month': formatEventMonth(i18n, start)},
            );
    }
    if (entry.state == HomeEventState.claimable) {
      return '${i18n.t('events.detail.rewardEnd')} ${_shortTime(end!)}';
    }
    return '${_shortTime(start!)} – ${_shortTime(end!)}';
  }

  Widget? _countdown() {
    if (entry.unreleasedSource != null) {
      // An estimate is a month: nothing to count down to.
      return null;
    }
    final (int until, String prefix) = switch (entry.state) {
      HomeEventState.running => (entry.end! + 1, 'events.status.endsIn'),
      HomeEventState.claimable => (entry.end! + 1, 'rd.home.events.claimIn'),
      HomeEventState.next => (entry.start!, 'events.status.startsIn'),
    };
    return RdCountdownChip(
      until: EventService.dateTimeOf(until),
      i18n: i18n,
      prefix: i18n.t(prefix),
      now: clock,
    );
  }

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    final notice = entry.notice;
    final source = entry.unreleasedSource;
    final countdown = _countdown();
    final progress = entry.progressAt(now);
    final claimable = entry.state == HomeEventState.claimable;
    final event = entry.eventKind;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.tile),
      side: const BorderSide(color: RdColors.line2),
    );
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            if (source != null)
              UnreleasedBadge(label: unreleasedLabel(i18n, source)),
            _kindPill(),
            if (claimable)
              RdPill(
                label: i18n.t('events.status.claimable'),
                color: RdColors.warningFill,
                textColor: RdColors.warningText,
              )
            else if (entry.state == HomeEventState.next && source == null)
              RdPill(label: i18n.t('events.period.scheduled')),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          entry.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: RdColors.text,
          ),
        ),
        if (notice != null) ...[
          const SizedBox(height: 2),
          Text(
            notice,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: RdColors.text2),
          ),
        ],
        const SizedBox(height: 3),
        Text(
          _when(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: entry.unreleasedSource != null && entry.start != null
              ? RdText.small.copyWith(color: RdColors.estimate)
              : RdText.small,
        ),
      ],
    );
    return Semantics(
      button: target != null,
      child: Material(
        color: RdColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: target == null ? null : () => context.push(target),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: RdColors.surface3,
                        borderRadius: BorderRadius.circular(RdRadii.chip),
                      ),
                      child: Icon(
                        event != null
                            ? eventKindIcon(event)
                            : _modeIcon(entry.modeKind!),
                        size: 20,
                        color: RdColors.text2,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: texts),
                  ],
                ),
                if (countdown != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        if (progress != null) ...[
                          Expanded(
                            child: _ProgressBar(
                              value: progress,
                              color: claimable
                                  ? RdColors.warning
                                  : RdColors.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        // The chip does not wrap: large text shrinks to
                        // what the narrowest tile has room for.
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 210),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: countdown,
                          ),
                        ),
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
}

/// How much of a period is over. Only a picture: the countdown next to it
/// says the same in words.
class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 4,
      alignment: AlignmentDirectional.centerStart,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RdColors.white10,
        borderRadius: BorderRadius.circular(RdRadii.pill),
      ),
      child: FractionallySizedBox(
        widthFactor: value,
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(RdRadii.pill),
          ),
        ),
      ),
    );
  }
}
