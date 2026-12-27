import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/building_formula.dart';
import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../farm/farm_format.dart';
import '../farm/farm_providers.dart';
import '../farm/farm_sources_sheet.dart';
import '../farm/farm_widgets.dart';
import 'plan_farm_route.dart';
import 'plan_widgets.dart';

/// How many materials the list shows before "show more".
const _shownRows = 6;

/// The farming card of a plan: for every material it lacks the open stage
/// with the least Sanity, the runs of the supply stages, and the upper bound
/// of the Sanity in total. Without drop statistics only the supply stages.
class PlanFarmSection extends ConsumerStatefulWidget {
  const PlanFarmSection({
    required this.breakdown,
    required this.farming,
    required this.itemsById,
    required this.formulas,
    super.key,
  });

  final PlanCostBreakdown breakdown;

  /// The estimate that needs no drop statistics.
  final PlanFarmingEstimate farming;
  final Map<String, ItemEntry> itemsById;
  final BuildingFormulaBundle formulas;

  @override
  ConsumerState<PlanFarmSection> createState() => _PlanFarmSectionState();
}

class _PlanFarmSectionState extends ConsumerState<PlanFarmSection> {
  late final AppLifecycleListener _lifecycle;
  bool _showAll = false;

  ({PlanFarmSection widget, FarmData? data, PlanFarmRoute route})? _memo;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => refreshFarmDataIfStale(ref),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Computed again only when the plan, the inventory or the stages change.
  PlanFarmRoute _route(FarmData? data) {
    final memo = _memo;
    if (memo != null &&
        identical(memo.widget.breakdown, widget.breakdown) &&
        identical(memo.widget.itemsById, widget.itemsById) &&
        identical(memo.widget.formulas, widget.formulas) &&
        identical(memo.data, data)) {
      return memo.route;
    }
    final route = PlanFarmRoute.of(
      ref.read(planCostServiceProvider),
      breakdown: widget.breakdown,
      itemsById: widget.itemsById,
      formulas: widget.formulas,
      table: data?.table,
    );
    _memo = (widget: widget, data: data, route: route);
    return route;
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final farm = ref.watch(farmDataProvider);
    final data = farm.valueOrNull;
    final route = _route(data);
    final matrix = data?.table.matrix;
    final expLabel = i18n.t('rd.plan.exp');
    final lmdLabel = i18n.t('rd.plan.lmd');

    final Widget content;
    if (matrix == null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlanFarmingRows(
            boxed: true,
            farming: widget.farming,
            i18n: i18n,
            expLabel: expLabel,
            lmdLabel: lmdLabel,
          ),
          if (farm.isLoading) ...[
            const SizedBox(height: 10),
            FarmNote(
              key: const Key('plan-farm-loading'),
              icon: Icons.hourglass_empty,
              text: i18n.t('rd.plan.route.loading'),
            ),
          ] else if (data != null) ...[
            const SizedBox(height: 10),
            FarmNote(
              key: const Key('plan-farm-no-matrix'),
              icon: Icons.cloud_off_outlined,
              text: i18n.t('rd.plan.route.noMatrix'),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdButton(
                key: const Key('plan-farm-retry'),
                label: i18n.t('kit.retry'),
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => ref.invalidate(farmDataOfProvider),
              ),
            ),
          ],
        ],
      );
    } else if (route.isEmpty) {
      content = Text(
        i18n.t('rd.plan.farming.covered'),
        key: const Key('plan-farming-covered'),
        style: const TextStyle(fontSize: 12, color: RdColors.success),
      );
    } else {
      final rows = _showAll || route.rows.length <= _shownRows + 1
          ? route.rows
          : route.rows.take(_shownRows).toList();
      final hidden = route.rows.length - rows.length;
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final row in rows) ...[
            _RouteRow(i18n: i18n, row: row),
            const SizedBox(height: 8),
          ],
          if (hidden > 0 || _showAll) ...[
            RdButton(
              key: const Key('plan-farm-more'),
              label: _showAll
                  ? i18n.t('rd.plan.route.less')
                  : i18n.t('rd.plan.route.more', {'count': hidden}),
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => setState(() => _showAll = !_showAll),
            ),
            const SizedBox(height: 8),
          ],
          for (final (label, stage) in [
            (expLabel, route.supply.exp),
            (lmdLabel, route.supply.lmd),
          ])
            if (stage.runs > 0) ...[
              PlanFarmingRow(
                boxed: true,
                label: label,
                code: stage.code,
                chip: [
                  i18n.t('planPage.summary.runs', {
                    'count': formatPlanNumber(stage.runs),
                  }),
                  i18n.t('rd.plan.route.sanity', {
                    'count': formatPlanNumber(stage.sanity),
                  }),
                ].join(' · '),
              ),
              const SizedBox(height: 8),
            ],
          if (route.sanity > 0)
            KeyedSubtree(
              key: const Key('plan-farm-total'),
              child: PlanFarmingRow(
                boxed: true,
                gold: true,
                label: i18n.t('rd.plan.route.total'),
                chip: i18n.t('rd.plan.route.sanity', {
                  'count': formatPlanNumber(route.sanity),
                }),
              ),
            ),
          if (route.gaps.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(i18n.t('rd.plan.route.gaps'), style: RdText.caption),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final gap in route.gaps) _GapChip(i18n: i18n, gap: gap),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Text(i18n.t('rd.plan.route.note'), style: RdText.small),
          const SizedBox(height: 4),
          FarmAttribution(i18n: i18n, matrix: matrix),
        ],
      );
    }

    return Column(
      key: const Key('plan-farm-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdHeading(
          i18n.t('planPage.summary.farmingTitle'),
          description: i18n.t(
            matrix == null
                ? 'rd.plan.farming.description'
                : 'rd.plan.route.description',
          ),
          descriptionStyle: RdText.caption,
        ),
        const SizedBox(height: 10),
        content,
      ],
    );
  }
}

/// A material, its stage, and what the missing amount takes there. Opens the
/// material's sources.
class _RouteRow extends StatelessWidget {
  const _RouteRow({required this.i18n, required this.row});

  final NexusI18n i18n;
  final PlanFarmRow row;

  @override
  Widget build(BuildContext context) {
    final item = row.item;
    final stage = row.stage;
    final schedule = stage.schedule;
    final closesAt = stage.closesAt;
    final openDays = schedule == null
        ? ''
        : [
            for (var day = 1; day <= 7; day++)
              if (schedule.days.contains(day)) farmDayLabel(i18n, day),
          ].join(' ');
    final notes = [
      if (closesAt != null)
        i18n.t('rd.plan.route.until', {'time': formatFarmTime(closesAt)}),
      if (openDays.isNotEmpty) i18n.t('farm.schedule.days', {'days': openDays}),
    ];
    return Semantics(
      button: true,
      hint: i18n.t('farm.sources.open', {'name': item.name}),
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        child: InkWell(
          key: ValueKey('plan-farm-${item.itemId}'),
          borderRadius: BorderRadius.circular(RdRadii.inner),
          onTap: () => showFarmSourcesSheet(
            context,
            itemId: item.itemId,
            need: row.need,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                ExcludeSemantics(child: PlanItemThumb(item: item, size: 40)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: RdColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            i18n.t('planPage.summary.shortageOnly', {
                              'shortage': formatPlanNumber(row.short),
                            }),
                            style: const TextStyle(
                              fontSize: 12,
                              color: PlanColors.shortage,
                            ),
                          ),
                          if (schedule != null)
                            FarmOpenTodayPill(i18n: i18n, schedule: schedule),
                          for (final note in notes)
                            Text(note, style: RdText.small),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      stage.stage.code,
                      style: RdText.mono(
                        fontSize: 13,
                        color: RdColors.accentText,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      i18n.t('rd.plan.route.sanity', {
                        'count': formatPlanNumber(row.sanity.ceil()),
                      }),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: RdColors.warningText,
                      ),
                    ),
                    Text(
                      i18n.t('rd.plan.route.runs', {
                        'count': formatPlanNumber(row.runs),
                      }),
                      style: RdText.small,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GapChip extends StatelessWidget {
  const _GapChip({required this.i18n, required this.gap});

  final NexusI18n i18n;
  final PlanFarmGap gap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      hint: i18n.t('farm.sources.open', {'name': gap.item.name}),
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        child: InkWell(
          key: ValueKey('plan-gap-${gap.item.itemId}'),
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: () => showFarmSourcesSheet(
            context,
            itemId: gap.item.itemId,
            need: gap.need,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: PlanItemThumb(item: gap.item, size: 28),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${gap.item.name} ×${formatPlanNumber(gap.short)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: RdColors.text2),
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
