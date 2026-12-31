import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../events/events_providers.dart';
import '../events/events_tool.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import '../tools/tool_registry.dart';
import 'farm_event_plan.dart';
import 'farm_format.dart';
import 'farm_providers.dart';
import 'farm_widgets.dart';

/// How many drops a card lists before it folds the rest: a side story has
/// three, a main story episode about twenty.
const farmEventDropLimit = 6;

const _captionStyle = TextStyle(fontSize: 12, color: RdColors.text3);

/// The events worth farming, one card each: what runs now, what is
/// announced and what a region ahead already had.
class FarmEventsView extends ConsumerStatefulWidget {
  const FarmEventsView({
    required this.shortage,
    required this.onOpenStage,
    required this.onOpenSources,
    required this.onResetFilters,
    super.key,
  });

  final PlanShortage? shortage;
  final FarmStageOpener onOpenStage;
  final FarmItemOpener onOpenSources;
  final VoidCallback onResetFilters;

  @override
  ConsumerState<FarmEventsView> createState() => _FarmEventsViewState();
}

class _FarmEventsViewState extends ConsumerState<FarmEventsView> {
  static const _minCardWidth = 400.0;
  static const _gap = 12.0;

  final _expanded = <String>{};

  /// The events the search, the switch for needed materials and the
  /// preference for unreleased content leave, with the drops they leave.
  List<(FarmEvent, List<FarmEventDrop>)> _filter(
    FarmEventPlan plan,
    FarmFilters filters,
    bool includeUnreleased,
  ) {
    final needle = filters.query.trim().toLowerCase();
    bool names(String? text) =>
        text != null && text.toLowerCase().contains(needle);

    return [
      for (final event in plan.events)
        if (includeUnreleased || event.phase != FarmEventPhase.upcoming)
          if ([
            for (final drop in event.drops)
              if ((needle.isEmpty ||
                      names(event.name) ||
                      names(event.originalName) ||
                      names(drop.code) ||
                      filters.matchesName(drop.material)) &&
                  filters.passesNeeded(drop.material, widget.shortage))
                drop,
          ]
              case final drops when drops.isNotEmpty)
            (event, drops),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final state = ref.watch(farmEventPlanProvider).orLoading;
    final plan = state.valueOrNull;
    if (plan == null) {
      return Align(
        alignment: Alignment.topCenter,
        child: state.isLoading
            ? RdToolLoading(i18n: i18n, label: i18n.t('farm.events.loading'))
            : state.hasError
                ? ToolFailureView(
                    i18n: i18n,
                    error: state.error!,
                    onRetry: () {
                      ref.invalidate(eventsDataOfProvider);
                      ref.invalidate(regionSnapshotOfProvider);
                    },
                  )
                : RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('farm.noData.title'),
                    message: i18n.t('farm.noData.body'),
                    action: RdButton(
                      label: i18n.t('kit.retry'),
                      variant: RdButtonVariant.tonal,
                      onPressed: () => ref.invalidate(regionSnapshotOfProvider),
                    ),
                  ),
      );
    }

    final filters = ref.watch(farmFiltersProvider);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final shown = _filter(plan, filters, includeUnreleased);
    final all = _filter(plan, const FarmFilters(), includeUnreleased);
    final matrix = ref.watch(farmDataProvider).valueOrNull?.table.matrix;
    final aheadState = ref.watch(farmAheadMatrixProvider).orLoading;
    final ahead = aheadState.valueOrNull;
    final eventsAvailable = ref.watch(nexusToolsProvider).any(
          (tool) => tool.id == eventsTool.id && tool.available,
        );

    final measured = [for (final (_, drops) in shown) ...drops]
        .where((drop) => drop.measure != null);
    final fromAhead = measured.any((drop) => drop.measure!.ahead);

    final top = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(i18n.t('farm.events.scope'), style: RdText.small),
          if (measured.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(i18n.t('farm.estimate'), style: RdText.small),
          ],
          // The permanent stages compared with come from the user's own
          // statistics server, whatever measured the event.
          if (matrix != null && shown.isNotEmpty) ...[
            const SizedBox(height: 2),
            FarmAttribution(i18n: i18n, matrix: matrix),
          ],
          if (ahead != null && fromAhead && ahead.server != matrix?.server) ...[
            const SizedBox(height: 2),
            FarmAttribution(i18n: i18n, matrix: ahead),
          ],
        ],
      ),
      if (all.isNotEmpty && aheadState.isLoading && ahead == null)
        FarmNote(
          key: const Key('farm-ahead-loading'),
          icon: Icons.downloading_outlined,
          text: i18n.t('farm.events.aheadLoading'),
        )
      else if (all.isNotEmpty && ahead == null)
        Row(
          key: const Key('farm-ahead-error'),
          children: [
            Expanded(
              child: FarmNote(
                icon: Icons.cloud_off_outlined,
                text: i18n.t('farm.events.aheadError'),
                detail: switch (aheadState.error) {
                  final AppFailure failure => failureText(i18n, failure),
                  _ => null,
                },
              ),
            ),
            const SizedBox(width: 8),
            RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () => ref.invalidate(farmAheadMatrixProvider),
            ),
          ],
        ),
      if (farmNeededSwitchShown(widget.shortage, filters))
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FarmNeededSwitch(i18n: i18n),
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = rdAutoColumns(
          constraints.maxWidth,
          _minCardWidth,
          gap: _gap,
          max: 3,
        );
        final rows = <Widget>[...top];
        for (final phase in FarmEventPhase.values) {
          final events = [
            for (final entry in shown)
              if (entry.$1.phase == phase) entry,
          ];
          if (events.isEmpty) {
            continue;
          }
          rows.add(
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: RdHeading(
                i18n.t('farm.events.${phase.name}'),
                description: phase == FarmEventPhase.upcoming
                    ? i18n.t('farm.events.upcomingNote')
                    : null,
                descriptionStyle: RdText.small,
              ),
            ),
          );
          for (var start = 0; start < events.length; start += columns) {
            rows.add(
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) const SizedBox(width: _gap),
                    Expanded(
                      child: start + i < events.length
                          ? _card(i18n, events[start + i], eventsAvailable)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            );
          }
        }
        if (shown.isEmpty) {
          rows.add(
            RdStatePanel(
              key: const Key('farm-events-empty'),
              kind: RdStateKind.empty,
              title: i18n.t('farm.events.empty.title'),
              message: i18n.t(
                all.isEmpty
                    ? 'farm.events.empty.none'
                    : filters.neededOnly
                        ? 'farm.empty.needed'
                        : 'farm.empty.body',
              ),
              action: all.isEmpty
                  ? null
                  : RdButton(
                      label: i18n.t('kit.filter.reset'),
                      variant: RdButtonVariant.tonal,
                      onPressed: widget.onResetFilters,
                    ),
            ),
          );
        }
        return ListView.builder(
          key: const Key('farm-events-list'),
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: rows.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
            child: rows[index],
          ),
        );
      },
    );
  }

  Widget _card(
    NexusI18n i18n,
    (FarmEvent, List<FarmEventDrop>) entry,
    bool eventsAvailable,
  ) {
    final (event, drops) = entry;
    return FarmEventCard(
      key: ValueKey('farm-event-${event.id}'),
      i18n: i18n,
      event: event,
      drops: drops,
      shortage: widget.shortage,
      expanded: _expanded.contains(event.id),
      onToggle: () => setState(() {
        if (!_expanded.remove(event.id)) {
          _expanded.add(event.id);
        }
      }),
      onOpenEvent:
          eventsAvailable ? () => context.push(eventPath(event.id)) : null,
      onOpenStage: widget.onOpenStage,
      onOpenSources: widget.onOpenSources,
      now: ref.watch(farmClockProvider),
    );
  }
}

/// One event: its name, when it runs and what its stages drop.
class FarmEventCard extends StatelessWidget {
  const FarmEventCard({
    required this.i18n,
    required this.event,
    required this.drops,
    required this.shortage,
    required this.expanded,
    required this.onToggle,
    required this.onOpenEvent,
    required this.onOpenStage,
    required this.onOpenSources,
    required this.now,
    super.key,
  });

  final NexusI18n i18n;
  final FarmEvent event;

  /// Those of [event] that pass the filters.
  final List<FarmEventDrop> drops;
  final PlanShortage? shortage;
  final bool expanded;
  final VoidCallback onToggle;

  /// Null while the event guide is not available.
  final VoidCallback? onOpenEvent;
  final FarmStageOpener onOpenStage;
  final FarmItemOpener onOpenSources;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final folded = drops.length > farmEventDropLimit;
    final shown = folded && !expanded ? drops.take(farmEventDropLimit) : drops;
    return RdCard.tile(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Divider(height: 1, thickness: 1, color: RdColors.hairline),
          ),
          for (final drop in shown)
            _DropRow(
              key: ValueKey(
                'farm-event-drop-${event.id}-${drop.stageId}-'
                '${drop.material.item.itemId}',
              ),
              i18n: i18n,
              drop: drop,
              shortage: shortage,
              onOpenStage: onOpenStage,
              onOpenSources: onOpenSources,
            ),
          if (folded)
            FarmFooterLink(
              key: ValueKey('farm-event-toggle-${event.id}'),
              label: expanded
                  ? i18n.t('farm.card.less')
                  : i18n.t(
                      'farm.events.more',
                      {'count': drops.length - farmEventDropLimit},
                    ),
              icon: expanded ? Icons.expand_less : Icons.expand_more,
              onTap: onToggle,
            ),
        ],
      ),
    );
  }

  Widget _header() {
    final onOpenEvent = this.onOpenEvent;
    final source = event.unreleasedSource;
    final original = event.originalName;
    final header = Padding(
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  event.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
                if (original != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    i18n.t('farm.events.original', {'name': original}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _captionStyle,
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RdPill(
                      label: eventKindLabel(i18n, event.kind),
                      fontSize: 11,
                    ),
                    if (event.isRerun)
                      RdPill(label: i18n.t('events.rerun'), fontSize: 11),
                    if (source != null)
                      UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                    ..._when(),
                  ],
                ),
              ],
            ),
          ),
          if (onOpenEvent != null) ...[
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, size: 18, color: RdColors.text3),
          ],
        ],
      ),
    );
    if (onOpenEvent == null) {
      return header;
    }
    return Semantics(
      button: true,
      label: i18n.t('events.open', {'name': event.name}),
      child: InkWell(
        key: ValueKey('farm-event-open-${event.id}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: onOpenEvent,
        child: header,
      ),
    );
  }

  List<Widget> _when() {
    final start = event.startTime;
    final end = event.endTime;
    if (start == null || end == null) {
      final estimate = event.estimatedStartTime;
      return [
        Text(
          estimate == null
              ? i18n.t('events.upcoming.noEstimate')
              : i18n.t(
                  'events.upcoming.estimate',
                  {'month': formatEventMonth(i18n, estimate)},
                ),
          style: estimate == null
              ? RdText.small
              : RdText.small.copyWith(color: RdColors.estimate),
        ),
      ];
    }
    final running = event.phase == FarmEventPhase.running;
    return [
      Text(formatEventDateRange(start, end), style: RdText.small),
      RdCountdownChip(
        until: EventService.dateTimeOf(running ? end : start),
        i18n: i18n,
        prefix:
            i18n.t(running ? 'events.status.endsIn' : 'events.status.startsIn'),
        now: now,
      ),
    ];
  }
}

/// A material and the stage that drops it. The row opens the sources of the
/// material, its stage code the stage.
class _DropRow extends StatelessWidget {
  const _DropRow({
    required this.i18n,
    required this.drop,
    required this.shortage,
    required this.onOpenStage,
    required this.onOpenSources,
    super.key,
  });

  final NexusI18n i18n;
  final FarmEventDrop drop;
  final PlanShortage? shortage;
  final FarmStageOpener onOpenStage;
  final FarmItemOpener onOpenSources;

  @override
  Widget build(BuildContext context) {
    final item = drop.material.item;
    final short = farmShortOf(shortage, item.itemId);
    final measure = drop.measure;
    final comparison = _comparison();
    return Semantics(
      button: true,
      label: i18n.t('farm.sources.open', {'name': item.name}),
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => onOpenSources(item.itemId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: ItemIcon(
                  itemId: item.itemId,
                  iconId: item.iconId,
                  name: item.name,
                  size: 40,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: RdColors.text,
                                ),
                              ),
                              FarmTierPill(tier: drop.material.tier),
                              if (short > 0)
                                FarmShortPill(i18n: i18n, count: short),
                              if (drop.isRare)
                                RdPill(
                                  label: i18n.t('farm.events.rare'),
                                  fontSize: 11,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        _figure(),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: _stage()),
                        if (measure != null && measure.ahead) ...[
                          const SizedBox(width: 10),
                          Text(
                            i18n.t('farm.events.ahead'),
                            style: const TextStyle(
                              fontSize: 12,
                              color: RdColors.unreleased,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (measure != null)
                      Text(
                        [
                          i18n.t(
                            'farm.row.dropRate',
                            {'rate': formatDropRate(measure.dropRate)},
                          ),
                          i18n.t(
                            'farm.row.samples',
                            {'count': formatFarmCount(measure.samples)},
                          ),
                        ].join(' · '),
                        style: _captionStyle,
                      ),
                    if (comparison != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        comparison.$1,
                        style: TextStyle(fontSize: 12, color: comparison.$2),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The measured sanity per item; without one, that nothing was measured.
  Widget _figure() {
    final sanity = drop.sanityPerItem;
    if (sanity == null) {
      return Text(
        drop.measure == null ? i18n.t('farm.events.noRate') : '—',
        style: _captionStyle,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: formatSanityPerItem(sanity),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: RdColors.text,
            ),
          ),
          TextSpan(
            text: ' ${i18n.t('farm.row.sanityPerItem')}',
            style: _captionStyle,
          ),
        ],
      ),
      maxLines: 1,
    );
  }

  Widget _stage() {
    final sanity = drop.sanity;
    final word = drop.frequency;
    final details = Text(
      [
        if (sanity != null) i18n.t('farm.row.ap', {'ap': sanity}),
        if (word != null && farmFrequencies.contains(word))
          i18n.t('farm.occ.$word'),
      ].join(' · '),
      style: _captionStyle,
    );
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (drop.stageKnown)
          Semantics(
            button: true,
            label: i18n.t('farm.openStage', {'code': drop.code}),
            child: InkWell(
              key: ValueKey('farm-event-stage-${drop.stageId}'),
              borderRadius: BorderRadius.circular(RdRadii.inner),
              onTap: () => onOpenStage(drop.stageId),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: FarmStageCode(drop.code),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              drop.code,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: RdColors.text2,
              ),
            ),
          ),
        details,
      ],
    );
  }

  /// This stage against the best permanent one, in words; null unless both
  /// were measured.
  (String, Color)? _comparison() {
    final saving = drop.saving;
    if (saving == null) {
      return null;
    }
    final permanent = drop.permanent!;
    if (permanent.stage.stageId == drop.stageId && !permanent.permanentCopy) {
      // An episode's stage stays when the event is over.
      return (i18n.t('farm.events.isBest'), RdColors.success);
    }
    final percent = (saving.abs() * 100).round();
    // An Adverse Environment stage shares its code with the standard one.
    final code = permanent.tough
        ? '${permanent.stage.code} ${i18n.t('farm.badge.tough')}'
        : permanent.stage.code;
    final values = {'code': code, 'percent': percent};
    if (percent == 0) {
      return (i18n.t('farm.events.same', values), RdColors.text2);
    }
    return saving > 0
        ? (i18n.t('farm.events.saves', values), RdColors.success)
        : (i18n.t('farm.events.costs', values), RdColors.warningText);
  }
}
