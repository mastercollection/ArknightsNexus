import 'package:flutter/material.dart';

import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedContentDescription, unreleasedLabel;
import 'plan_widgets.dart';

/// Which modules of a region ahead a page offers. They are there while the
/// user wants to see unreleased content; one that is planned is there in any
/// case, as its cost is too. It then stays for as long as the page is open:
/// a target taken back by mistake can be set again.
class PlanAheadModules {
  final _planned = <String>{};

  bool shows(
    OperatorModule module,
    UserPlanOperator plan, {
    required bool includeUnreleased,
  }) {
    if (module.unreleasedSource == null || includeUnreleased) {
      return true;
    }
    final id = module.uniEquipId;
    if ((plan.target.module(id)?.targetStage ?? 0) > 0 ||
        (plan.current.module(id)?.currentStage ?? 0) > 0) {
      _planned.add(id);
    }
    return _planned.contains(id);
  }
}

/// The regions the modules come from that [entries] still raise and the
/// selected region lacks.
List<String> planAheadSources(Iterable<PlanCostEntry> entries) => {
      for (final PlanCostEntry(:detail, :plan) in entries)
        for (final module in detail.modules)
          if (module.unreleasedSource case final source?)
            if ((plan.target.module(module.uniEquipId)?.targetStage ?? 0) >
                (plan.current.module(module.uniEquipId)?.currentStage ?? 0))
              source,
    }.toList();

/// What of a plan's cost is for modules the region has not released, and how
/// many of them the numbers lack because their data could not be loaded.
/// Nothing when neither is the case.
class PlanAheadNotice extends StatelessWidget {
  const PlanAheadNotice({
    required this.i18n,
    required this.ahead,
    required this.sources,
    this.onRetry,
    super.key,
  });

  final NexusI18n i18n;
  final PlanAheadCosts ahead;

  /// [planAheadSources] of the same plan.
  final List<String> sources;
  final VoidCallback? onRetry;

  static bool isNeeded(PlanAheadCosts ahead) =>
      ahead.modules > 0 || ahead.missing > 0;

  @override
  Widget build(BuildContext context) {
    final onRetry = this.onRetry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ahead.modules > 0)
          RdInset(
            key: const Key('plan-ahead-included'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final source in sources)
                      UnreleasedBadge(
                        label: unreleasedLabel(i18n, source),
                        tooltip: unreleasedContentDescription(i18n, source),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  i18n.t('rd.plan.ahead.included', {'count': ahead.modules}),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final material in ahead.materials)
                      RdPill(
                        color: RdColors.surface2,
                        label: '${material.name} ×'
                            '${formatPlanNumber(material.count)}',
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  i18n.t('rd.plan.ahead.basis', {
                    'source': sources
                        .map((source) => source.toUpperCase())
                        .join(' · '),
                  }),
                  style: RdText.caption,
                ),
              ],
            ),
          ),
        if (ahead.modules > 0 && ahead.missing > 0) const SizedBox(height: 10),
        if (ahead.missing > 0)
          PlanRetryNotice(
            key: const Key('plan-ahead-missing'),
            text: i18n.t('rd.plan.ahead.missing', {'count': ahead.missing}),
            retryLabel: i18n.t('kit.retry'),
            onRetry: onRetry,
          ),
      ],
    );
  }
}

/// A warning that something is missing, with the way to load it again.
class PlanRetryNotice extends StatelessWidget {
  const PlanRetryNotice({
    required this.text,
    required this.retryLabel,
    required this.onRetry,
    super.key,
  });

  final String text;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdNotice(tone: RdNoticeTone.warn, text: text),
        if (onRetry != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              key: const Key('plan-packs-retry'),
              label: retryLabel,
              variant: RdButtonVariant.tonal,
              height: context.rdLayout == RdLayout.compact ? 44 : 38,
              onPressed: onRetry,
            ),
          ),
        ],
      ],
    );
  }
}
