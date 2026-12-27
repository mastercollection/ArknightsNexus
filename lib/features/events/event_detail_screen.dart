import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../autochess/autochess_links.dart';
import '../autochess/autochess_tool.dart';
import '../farm/farm_event_plan.dart';
import '../farm/farm_tool.dart';
import '../operators/operators_common.dart';
import '../shared/app_prefs.dart';
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../stages/stage_format.dart';
import '../stages/stage_providers.dart';
import '../stages/stages_screen.dart';
import '../stories/stories_providers.dart';
import '../stories/stories_tool.dart';
import '../stories/story_links.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'event_enemies.dart';
import 'event_enemies_section.dart';
import 'event_medals_section.dart';
import 'event_releases.dart';
import 'event_releases_section.dart';
import 'event_stage_costs.dart';
import 'events_format.dart';
import 'events_providers.dart';
import 'events_tool.dart';
import 'events_widgets.dart';

/// `/tools/events/:eventId`: one event of the region, or what is known of
/// an event a region ahead already had.
class EventDetailScreen extends ConsumerWidget {
  const EventDetailScreen({required this.eventId, super.key});

  static const routeName = 'event-detail';

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(eventsDataProvider).orLoading;
    final data = async.valueOrNull;
    final event = data?.event(eventId);
    // The preference that hides unreleased content hides its pages too.
    final upcoming = event == null && ref.watch(includeUnreleasedProvider)
        ? data?.upcomingEvent(eventId)
        : null;

    final Widget body;
    if (data == null) {
      body = async.hasError
          ? ToolFailureView(
              i18n: i18n,
              error: async.error!,
              onRetry: () => ref.invalidate(eventsDataOfProvider),
            )
          : RdToolLoading(i18n: i18n);
    } else if (event != null) {
      body = _EventBody(data: data, event: event);
    } else if (upcoming != null) {
      body = _UpcomingBody(event: upcoming);
    } else {
      body = RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('events.detail.missing.title'),
        message: i18n.t('events.detail.missing.message'),
        action: RdButton(
          label: i18n.t('events.detail.missing.action'),
          variant: RdButtonVariant.tonal,
          onPressed: () => context.go(eventsTool.path),
        ),
      );
    }

    return RdToolPage(
      title: event?.name ?? upcoming?.name ?? i18n.t(eventsTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: eventsTool.path,
      child: body,
    );
  }
}

const _gap = SizedBox(height: 14);

/// The sections of a released event: two columns on a wide window.
class _EventBody extends ConsumerWidget {
  const _EventBody({required this.data, required this.event});

  final EventsData data;
  final EventEntry event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final retro = data.retros[event.retroId];
    final signIn = event.signIn;
    final roster = ref.watch(eventEnemiesProvider(event.id)).valueOrNull;
    final releases = ref.watch(eventReleasesProvider(event.id)).isEmpty
        ? null
        : EventReleasesSection(event: event);

    final overview = _Overview(data: data, event: event, i18n: i18n);
    final main = <Widget>[
      if (event.timeline.isNotEmpty) _Schedule(event: event, i18n: i18n),
      if (event.hasStages)
        _Zones(
          event: event,
          costs: EventStageCosts(
            event: event,
            recordCosts: data.recordCosts,
            tableCosts: lookup.stageCosts,
          ),
          lookup: lookup,
          autochessId: ref.watch(autochessSeasonOfEventProvider(event.id))?.id,
          i18n: i18n,
        ),
      if (event.drops.isNotEmpty)
        _Drops(event: event, lookup: lookup, i18n: i18n),
      // While it loads it holds its place, and a failure says why.
      if (event.hasStages && (roster == null || !roster.isEmpty))
        EventEnemiesSection(event: event),
      if (signIn != null) _SignIn(signIn: signIn, lookup: lookup, i18n: i18n),
      if (event.missionCount > 0) _Missions(event: event),
    ];
    final side = <Widget>[
      if (event.operators.isNotEmpty)
        _Operators(event: event, lookup: lookup, i18n: i18n),
      if (event.currencies.isNotEmpty)
        _Currencies(event: event, lookup: lookup, i18n: i18n),
      if (retro != null && retro.trail.isNotEmpty)
        _Trail(retro: retro, lookup: lookup, i18n: i18n),
      if (EventMedalsSection.maybeOf(ref, event.id) case final medals?) medals,
    ];

    List<Widget> spaced(List<Widget> sections) => [
          for (final (index, section) in sections.indexed) ...[
            if (index > 0) _gap,
            section,
          ],
        ];

    if (context.rdLayout != RdLayout.expanded ||
        main.isEmpty ||
        side.isEmpty && releases == null) {
      // One column: what the event gives comes before the long lists, and
      // what only came out at the same time after them.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: spaced([
          overview,
          ...side,
          ...main,
          if (releases != null) releases,
        ]),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        overview,
        _gap,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: spaced(main),
              ),
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: spaced([...side, if (releases != null) releases]),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A label with its value; the label sits above the value on phones.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(label, style: RdText.muted);
    if (context.rdLayout == RdLayout.compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [labelText, const SizedBox(height: 2), child],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 132, child: labelText),
        Expanded(child: child),
      ],
    );
  }
}

Widget _factText(String text, {Color? color}) =>
    Text(text, style: RdText.body.copyWith(color: color));

/// A line that opens another event's page.
class _EventLink extends StatelessWidget {
  _EventLink({required this.target, required this.i18n})
      : super(key: ValueKey('event-link-${target.id}'));

  final EventEntry target;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      link: true,
      label: i18n.t('events.open', {'name': target.name}),
      child: RdTapTarget(
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: () => context.push(eventPath(target.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text.rich(
              TextSpan(
                text: target.name,
                style: const TextStyle(fontSize: 14, color: RdColors.link),
                children: [
                  TextSpan(
                    text: '  ${formatEventDates(i18n, target)}',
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

/// Picture, badges, dates, the other run, the permanent record and the
/// story blurb.
class _Overview extends ConsumerWidget {
  const _Overview({
    required this.data,
    required this.event,
    required this.i18n,
  });

  final EventsData data;
  final EventEntry event;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compact = context.rdLayout == RdLayout.compact;
    final clock = ref.watch(eventsClockProvider);
    final status = eventStatusChip(event, i18n, clock);
    final original = data.event(event.originalId ?? '');
    final rerun = data.event(event.rerunId ?? '');
    final retro = data.retros[event.retroId];
    // The archive files the blurb under the first run.
    final description = event.description ?? original?.description;
    final stories = ref.watch(storiesDataProvider).valueOrNull;

    final badges = Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        EventKindPill(kind: event.kind, i18n: i18n),
        if (event.isRerun) RdPill(label: i18n.t('events.rerun')),
        if (status != null) status,
      ],
    );
    final facts = <Widget>[
      _Fact(
        label: i18n.t('events.detail.period'),
        child: _factText(
          formatEventPeriod(
            i18n,
            event.startTime,
            event.endTime,
            permanent: event.isPermanent,
          ),
        ),
      ),
      if (event.rewardEndTime != event.endTime && !event.isPermanent)
        _Fact(
          label: i18n.t('events.detail.rewardEnd'),
          child: _factText(formatEventDateTime(event.rewardEndTime)),
        ),
      if (original != null)
        _Fact(
          label: i18n.t('events.detail.original'),
          child: _EventLink(target: original, i18n: i18n),
        ),
      if (rerun != null)
        _Fact(
          label: i18n.t('events.detail.rerunOf'),
          child: _EventLink(target: rerun, i18n: i18n),
        ),
      if (retro != null)
        _Fact(
          label: i18n.t('events.detail.record'),
          child: _factText(
            i18n.t('events.detail.record.since', {
              'name': retro.name,
              'date': formatEventDate(retro.startTime),
            }),
          ),
        ),
    ];
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        badges,
        const SizedBox(height: 12),
        for (final (index, fact) in facts.indexed) ...[
          if (index > 0) SizedBox(height: compact ? 10 : 6),
          fact,
        ],
      ],
    );

    return RdCard(
      padding: EdgeInsets.all(compact ? 14 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (compact) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: EventArt(event: event, width: 160),
            ),
            const SizedBox(height: 12),
            details,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EventArt(event: event, width: 240),
                const SizedBox(width: 18),
                Expanded(child: details),
              ],
            ),
          if (description != null) ...[
            const SizedBox(height: 14),
            Text(
              description,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: RdColors.text2,
              ),
            ),
          ],
          _ToolLinks(
            eventId: event.id,
            storySetId:
                stories == null ? null : storySetOfEvent(stories, event)?.id,
            isFarmed: farmListsEvent(event, clock()),
            i18n: i18n,
          ),
        ],
      ),
    );
  }
}

/// The ways from an event to the tools that know more of it; nothing without
/// one.
class _ToolLinks extends ConsumerWidget {
  const _ToolLinks({
    required this.eventId,
    required this.isFarmed,
    required this.i18n,
    this.storySetId,
  });

  final String eventId;
  final String? storySetId;

  /// Whether the farming planner lists the event.
  final bool isFarmed;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = ref.watch(nexusToolsProvider);
    final setId = tools.offers(storiesTool) ? storySetId : null;
    final farms = isFarmed && tools.offers(farmTool);
    final season = ref.watch(autochessSeasonOfEventProvider(eventId));
    if (setId == null && !farms && season == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (season != null)
            RdButton(
              key: const Key('event-autochess'),
              label: i18n.t(autochessTool.titleKey),
              icon: autochessTool.icon,
              onPressed: () => context.push(autochessSeasonPath(season.id)),
            ),
          if (setId != null)
            RdButton(
              key: const Key('event-story'),
              label: i18n.t(storiesTool.titleKey),
              icon: storiesTool.icon,
              onPressed: () => context.push(storySetPath(setId)),
            ),
          if (farms)
            RdButton(
              key: const Key('event-farm'),
              label: i18n.t(farmTool.titleKey),
              icon: farmTool.icon,
              onPressed: () => context.push(farmEventsPath),
            ),
        ],
      ),
    );
  }
}

/// The dated lines of the event's banner.
class _Schedule extends StatelessWidget {
  const _Schedule({required this.event, required this.i18n});

  final EventEntry event;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return EventSection(
      title: i18n.t('events.detail.schedule'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, node) in event.timeline.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 138,
                  child: Text(
                    formatEventDateTime(node.at),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: RdColors.text2,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Expanded(child: Text(node.title, style: RdText.body)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Said where the stages of a first run's record open the stage page: the
/// region's stage table has them as the rerun left them, often with other
/// drops. Null when nothing has to be said.
String? _rerunPagesNote(
  EventEntry event,
  Iterable<String> stageIds,
  EventsLookup lookup,
  NexusI18n i18n,
) {
  return event.stageSource == EventStageSource.record &&
          stageIds.any(lookup.stageIds.contains)
      ? i18n.t('events.detail.stages.rerunPages')
      : null;
}

/// The zones with their unlock text and opening time, and a tile per stage.
class _Zones extends StatelessWidget {
  const _Zones({
    required this.event,
    required this.costs,
    required this.lookup,
    required this.autochessId,
    required this.i18n,
  });

  final EventEntry event;
  final EventStageCosts costs;
  final EventsLookup lookup;

  /// The Stronghold Protocol season the event is, which has the maps the
  /// stage table lacks.
  final String? autochessId;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    // Some records file every stage under one zone and leave the others
    // empty: nothing to list there.
    final zones = [
      for (final zone in event.zones)
        if (zone.stages.isNotEmpty) zone,
    ];
    final notes = [
      if (event.stageSource == EventStageSource.record)
        i18n.t('events.detail.stages.fromRecord'),
      if (event.stageSource == EventStageSource.rerun)
        i18n.t('events.detail.stages.fromRerun'),
      if (_rerunPagesNote(
        event,
        [
          for (final zone in zones)
            for (final stage in zone.stages) stage.stageId,
        ],
        lookup,
        i18n,
      )
          case final note?)
        note,
      if (costs.note case final note?)
        i18n.t('events.detail.stages.cost.${note.name}'),
      if (costs.recordDifferences.isNotEmpty)
        i18n.t('events.detail.stages.cost.differs', {
          'stages': [
            for (final (:stage, :cost) in costs.recordDifferences)
              '${eventStageLabel(stage)} $cost',
          ].join(', '),
        }),
    ];
    return EventSection(
      title: i18n.t('events.detail.stages'),
      trailing: RdPill(label: '${event.stageCount}'),
      note: notes.isEmpty ? null : notes.join('\n'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, zone) in zones.indexed) ...[
            if (index > 0) const SizedBox(height: 16),
            _zone(zone, index, isOnly: zones.length == 1),
          ],
        ],
      ),
    );
  }

  Widget _zone(EventZone zone, int index, {required bool isOnly}) {
    final openAt = zone.openAt;
    final unlock = zone.unlockText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // The only zone of an event needs a heading only when it has a name.
        if (zone.name != null || !isOnly) ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                zone.name ??
                    i18n.t('events.detail.zone.unnamed', {'index': index + 1}),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              // The first zone opens with the event.
              if (openAt != null && openAt > event.startTime)
                RdPill(
                  label: i18n.t(
                    'events.detail.zone.opens',
                    {'date': formatEventDateTime(openAt)},
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (unlock != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.lock_outline,
                  size: 12,
                  color: RdColors.text3,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Tooltip(
                  message: i18n.t('events.detail.zone.unlock'),
                  child: Text(unlock, style: RdText.small),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final stage in zone.stages)
              EventStageTile(
                stage: stage,
                i18n: i18n,
                target: lookup.stageIds.contains(stage.stageId)
                    ? StagesScreen.detailPath(stage.stageId)
                    : switch (autochessId) {
                        final id? => autochessMapPath(id, stage.stageId),
                        null => null,
                      },
                cost: costs.costOf(stage),
                note: stage.openAt == null
                    ? null
                    : i18n.t(
                        'events.detail.stage.opens',
                        {'date': formatEventShortDate(stage.openAt!)},
                      ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The tier 3+ materials with the stages that drop them.
class _Drops extends StatelessWidget {
  const _Drops({
    required this.event,
    required this.lookup,
    required this.i18n,
  });

  final EventEntry event;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final stages = {
      for (final zone in event.zones)
        for (final stage in zone.stages) stage.stageId: stage,
    };
    return EventSection(
      title: i18n.t('events.detail.drops'),
      trailing: RdPill(label: '${event.drops.length}'),
      note: [
        event.stageSource == EventStageSource.record
            ? i18n.t('events.detail.drops.noteRecord')
            : i18n.t('events.detail.drops.note'),
        if (_rerunPagesNote(
          event,
          [for (final drop in event.drops) ...drop.stageIds],
          lookup,
          i18n,
        )
            case final note?)
          note,
      ].join('\n'),
      child: RdAutoGrid(
        minTileWidth: 320,
        gap: 10,
        children: [
          for (final drop in event.drops) _row(drop, stages),
        ],
      ),
    );
  }

  /// A material, then the stages it drops in.
  Widget _row(EventDrop drop, Map<String, EventStage> stages) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        EventItemChip(itemId: drop.itemId, lookup: lookup, i18n: i18n),
        if (drop.isRare)
          RdPill(
            label: i18n.t('stages.drop.SPECIAL'),
            color: RdColors.warningFill,
            textColor: RdColors.warningText,
          ),
        const Icon(Icons.arrow_right_alt, size: 16, color: RdColors.text3),
        for (final id in drop.stageIds)
          if (stages[id] case final stage?)
            EventStageTile(
              stage: stage,
              i18n: i18n,
              target: lookup.stageIds.contains(id)
                  ? StagesScreen.detailPath(id)
                  : null,
            ),
      ],
    );
  }
}

/// What a sign-in gives over all its days.
class _SignIn extends StatelessWidget {
  const _SignIn({
    required this.signIn,
    required this.lookup,
    required this.i18n,
  });

  final EventSignIn signIn;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final orundum = signIn.orundum;
    return EventSection(
      title: i18n.t('events.detail.signIn'),
      trailing: RdPill(
        label: i18n.t('events.detail.signIn.days', {'count': signIn.days}),
      ),
      note: orundum > 0
          ? i18n.t(
              'events.detail.signIn.orundum',
              {'count': formatWholeNumber(orundum)},
            )
          : null,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final reward in signIn.totals)
            EventRewardChip(reward: reward, lookup: lookup, i18n: i18n),
        ],
      ),
    );
  }
}

/// The operators and outfits the event gives.
class _Operators extends StatelessWidget {
  const _Operators({
    required this.event,
    required this.lookup,
    required this.i18n,
  });

  final EventEntry event;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return EventSection(
      title: i18n.t('events.detail.operators'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final operator in event.operators)
            EventOperatorChip(
              operatorId: operator.id,
              name: operator.name ??
                  lookup.operators[operator.id]?.name ??
                  operator.id,
              isOutfit: operator.isOutfit,
              linked: lookup.operators.containsKey(operator.id),
              i18n: i18n,
            ),
        ],
      ),
    );
  }
}

/// The items that exist only for this event.
class _Currencies extends StatelessWidget {
  const _Currencies({
    required this.event,
    required this.lookup,
    required this.i18n,
  });

  final EventEntry event;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return EventSection(
      title: i18n.t('events.detail.currencies'),
      trailing: RdPill(label: '${event.currencies.length}'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final currency in event.currencies)
            EventItemChip(
              itemId: currency.itemId,
              name: currency.name,
              iconId: currency.iconId,
              lookup: lookup,
              i18n: i18n,
            ),
        ],
      ),
    );
  }
}

/// The star rewards of the permanent record.
class _Trail extends StatelessWidget {
  const _Trail({
    required this.retro,
    required this.lookup,
    required this.i18n,
  });

  final EventRetro retro;
  final EventsLookup lookup;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final trailStart = retro.trailStartTime;
    return EventSection(
      title: i18n.t('events.detail.trail'),
      note: trailStart == null
          ? null
          : i18n.t(
              'events.detail.trail.since',
              {'date': formatEventDate(trailStart)},
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, step) in retro.trail.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Text(
                    '★ ${step.stars}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RdColors.rarity,
                    ),
                  ),
                ),
                Flexible(
                  child: EventRewardChip(
                    reward: step.reward,
                    lookup: lookup,
                    i18n: i18n,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The missions with their rewards, from the mission pack: the first few,
/// and the rest on request.
class _Missions extends ConsumerStatefulWidget {
  const _Missions({required this.event});

  final EventEntry event;

  /// Missions shown before "show all".
  static const preview = 8;

  @override
  ConsumerState<_Missions> createState() => _MissionsState();
}

class _MissionsState extends ConsumerState<_Missions> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final async = ref.watch(eventMissionsProvider);
    final event = widget.event;
    return EventSection(
      title: i18n.t('events.detail.missions'),
      trailing: RdPill(label: '${event.missionCount}'),
      child: async.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n, layout: RdStateLayout.left),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          layout: RdStateLayout.left,
          onRetry: () => ref.invalidate(eventMissionsOfProvider),
        ),
        data: (data) {
          final missions = data.missions[event.id] ?? const <EventMission>[];
          if (missions.isEmpty) {
            // The two packs are published together but cached apart.
            return Text(
              i18n.t('events.detail.missions.none'),
              style: RdText.muted,
            );
          }
          final shown = _all || missions.length <= _Missions.preview
              ? missions
              : missions.sublist(0, _Missions.preview);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, mission) in shown.indexed) ...[
                if (index > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: SizedBox(
                      height: 1,
                      child: ColoredBox(color: RdColors.line),
                    ),
                  ),
                _mission(mission, data.names, lookup, i18n),
              ],
              if (missions.length > _Missions.preview) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RdButton(
                    label: _all
                        ? i18n.t('events.detail.missions.less')
                        : i18n.t(
                            'events.detail.missions.all',
                            {'count': missions.length},
                          ),
                    variant: RdButtonVariant.ghost,
                    height: 40,
                    onPressed: () => setState(() => _all = !_all),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _mission(
    EventMission mission,
    Map<String, String> names,
    EventsLookup lookup,
    NexusI18n i18n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          mission.description,
          style: const TextStyle(
            fontSize: 13,
            height: 1.45,
            color: RdColors.text,
          ),
        ),
        if (mission.rewards.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final reward in mission.rewards)
                EventRewardChip(
                  reward: reward,
                  lookup: lookup,
                  i18n: i18n,
                  names: names,
                  dense: true,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What the source region's event list says of an event this region does
/// not have yet.
class _UpcomingBody extends ConsumerWidget {
  const _UpcomingBody({required this.event});

  final UpcomingEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    // Nothing is said of the archive or the stages while they load: the page
    // stands without them.
    final stories = ref.watch(storiesDataProvider).valueOrNull;
    final zones = [
      for (final group in ref.watch(stagesAheadProvider).valueOrNull?.groups ??
          const <StageGroup>[])
        if (group.ahead?.event?.id == event.id) ...group.zones,
    ];
    final compact = context.rdLayout == RdLayout.compact;
    final source = event.unreleasedSource.toUpperCase();
    final estimate = event.estimatedStartTime;
    final facts = <Widget>[
      _Fact(
        label:
            i18n.t('events.upcoming.detail.sourcePeriod', {'source': source}),
        child: _factText(
          formatEventPeriod(
            i18n,
            event.sourceStartTime,
            event.sourceEndTime,
            permanent: event.isPermanent,
          ),
        ),
      ),
      _Fact(
        label: i18n.t('events.upcoming.detail.estimate'),
        child: _factText(
          estimate == null
              ? i18n.t('events.upcoming.noEstimate')
              : i18n.t(
                  'events.upcoming.estimate',
                  {'month': formatEventMonth(i18n, estimate)},
                ),
          color: estimate == null ? null : RdColors.estimate,
        ),
      ),
      _Fact(
        label: i18n.t('events.detail.stages'),
        child: _factText(
          event.hasStages
              ? i18n.t('events.upcoming.detail.hasStages')
              : i18n.t('events.upcoming.detail.noStages'),
        ),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdCard(
          padding: EdgeInsets.all(compact ? 14 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  UnreleasedBadge(
                    label: unreleasedLabel(i18n, event.unreleasedSource),
                  ),
                  EventKindPill(kind: event.kind, i18n: i18n),
                  if (event.isRerun) RdPill(label: i18n.t('events.rerun')),
                ],
              ),
              const SizedBox(height: 12),
              RdNotice(
                text: i18n.t('events.upcoming.detail.note', {'source': source}),
              ),
              const SizedBox(height: 12),
              for (final (index, fact) in facts.indexed) ...[
                if (index > 0) SizedBox(height: compact ? 10 : 6),
                fact,
              ],
              _ToolLinks(
                eventId: event.id,
                storySetId: stories?.set(event.id)?.id,
                isFarmed: event.farmStages.isNotEmpty,
                i18n: i18n,
              ),
            ],
          ),
        ),
        if (zones.isNotEmpty) ...[
          _gap,
          _UpcomingStages(zones: zones, i18n: i18n),
        ],
        if (event.operatorIds.isNotEmpty) ...[
          _gap,
          EventSection(
            title: i18n.t('events.detail.operators'),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final id in event.operatorIds)
                  EventOperatorChip(
                    operatorId: id,
                    name: lookup.operators[id]?.name ?? id,
                    linked: lookup.operators.containsKey(id),
                    i18n: i18n,
                  ),
              ],
            ),
          ),
        ],
        if (EventMedalsSection.maybeOf(ref, event.id) case final medals?) ...[
          _gap,
          medals,
        ],
      ],
    );
  }
}

/// The stages an upcoming event has in its source region, each opening its
/// page. As with a released event, Challenge Mode is left to that page.
class _UpcomingStages extends StatelessWidget {
  const _UpcomingStages({required this.zones, required this.i18n});

  /// Never empty.
  final List<StageZone> zones;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final byZone = [
      for (final zone in zones)
        (
          name: zone.name,
          stages: [
            for (final stage in zone.stages)
              if (!stage.isChallengeMode) stage,
          ],
        ),
    ];
    return EventSection(
      key: const Key('event-upcoming-stages'),
      title: i18n.t('events.detail.stages'),
      trailing: RdPill(
        label: '${byZone.fold(0, (sum, zone) => sum + zone.stages.length)}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (index, zone) in byZone.indexed) ...[
            if (index > 0) const SizedBox(height: 16),
            if (zone.name.isNotEmpty) ...[
              Text(
                zone.name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final stage in zone.stages)
                  EventStageTile(
                    stage: EventStage(
                      stageId: stage.stageId,
                      code: stage.code,
                    ),
                    i18n: i18n,
                    target: StagesScreen.detailPath(stage.stageId),
                    cost: stage.apCost > 0 ? stage.apCost : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
