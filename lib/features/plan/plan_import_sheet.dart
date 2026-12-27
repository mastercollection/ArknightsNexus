import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'plan_import.dart';
import 'plan_labels.dart';

/// Shows what a shared plan holds before anything is changed. Completes with
/// how to take it over, null when the user cancels. [hasPlan] is whether
/// there is a plan to replace or merge with.
Future<PlanImportMode?> showPlanImportSheet(
  BuildContext context, {
  required PlanImport import,
  required bool hasPlan,
}) {
  return showRdSheet<PlanImportMode>(
    context: context,
    maxWidth: 560,
    dialogMaxHeight: 680,
    builder: (_) => PlanImportSheet(import: import, hasPlan: hasPlan),
  );
}

class PlanImportSheet extends ConsumerWidget {
  const PlanImportSheet({
    required this.import,
    required this.hasPlan,
    super.key,
  });

  final PlanImport import;
  final bool hasPlan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final costService = ref.watch(planCostServiceProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final height = compact ? 48.0 : 40.0;
    final rows = import.rows;

    RdButton button(
      String key,
      String label,
      RdButtonVariant variant,
      PlanImportMode? mode,
    ) =>
        RdButton(
          key: Key('plan-import-$key'),
          label: label,
          variant: variant,
          height: height,
          expand: true,
          onPressed: () => Navigator.of(context).pop(mode),
        );
    final cancel = button(
      'cancel',
      i18n.t('rd.plan.bulk.cancel'),
      RdButtonVariant.ghost,
      null,
    );
    final actions = [
      cancel,
      if (rows.isNotEmpty)
        if (hasPlan) ...[
          button(
            'replace',
            i18n.t('rd.plan.import.replace'),
            RdButtonVariant.danger,
            PlanImportMode.replace,
          ),
          button(
            'merge',
            i18n.t('rd.plan.import.merge'),
            RdButtonVariant.primary,
            PlanImportMode.merge,
          ),
        ] else
          button(
            'merge',
            i18n.t('rd.plan.import.add'),
            RdButtonVariant.primary,
            PlanImportMode.merge,
          ),
    ];

    return RdSheetFrame(
      title: i18n.t('rd.plan.import.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      closeKey: const Key('plan-import-close'),
      scrollable: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [
                if (rows.isEmpty)
                  RdStatePanel(
                    kind: RdStateKind.empty,
                    layout: RdStateLayout.left,
                    surface: RdStateSurface.inset,
                    title: i18n.t('rd.plan.import.none'),
                  )
                else
                  Text(
                    i18n.t('rd.plan.totals.operators', {'count': rows.length}),
                    style: RdText.caption,
                  ),
                for (final (key, count) in [
                  ('unknownOperators', import.unknownOperators),
                  ('unknownModules', import.unknownModules),
                  ('failedOperators', import.failedOperators),
                ])
                  if (count > 0) ...[
                    const SizedBox(height: 8),
                    RdNotice(
                      key: Key('plan-import-$key'),
                      tone: RdNoticeTone.warn,
                      text: i18n.t('rd.plan.import.$key', {'count': count}),
                    ),
                  ],
                for (final row in rows) ...[
                  const SizedBox(height: 8),
                  _ImportRow(i18n: i18n, costService: costService, row: row),
                ],
              ],
            ),
          ),
          if (rows.isNotEmpty && hasPlan) ...[
            const SizedBox(height: 12),
            Text(i18n.t('rd.plan.import.hint'), style: RdText.caption),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (index, action) in actions.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(child: action),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ImportRow extends StatelessWidget {
  const _ImportRow({
    required this.i18n,
    required this.costService,
    required this.row,
  });

  final NexusI18n i18n;
  final PlanCostService costService;
  final PlanImportRow row;

  @override
  Widget build(BuildContext context) {
    final detail = row.detail;
    final summary = [
      if (isPlanForm(detail)) i18n.profession(detail.profession),
      planStateSummary(i18n, costService, detail, row.target, target: true),
    ].join(' · ');
    final sources = {
      for (final module in detail.modules)
        if (module.unreleasedSource case final source?)
          if ((row.target.module(module.uniEquipId)?.targetStage ?? 0) > 0)
            source,
    };
    return RdInset(
      key: ValueKey('plan-import-row-${detail.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          RdPortrait(
            charId: planPortraitId(detail),
            name: detail.name,
            size: 40,
            radius: RdRadii.control,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        detail.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: RdColors.text,
                        ),
                      ),
                    ),
                    if (detail.unreleasedSource case final source?) ...[
                      const SizedBox(width: 6),
                      UnreleasedBadge(
                        label: unreleasedLabel(i18n, source),
                        small: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(summary, style: RdText.caption),
                if (sources.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final source in sources)
                        UnreleasedBadge(
                          label: i18n.t(
                            'rd.plan.ahead.module',
                            {'label': unreleasedLabel(i18n, source)},
                          ),
                          small: true,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (row.planned) ...[
            const SizedBox(width: 8),
            RdPill(label: i18n.t('rd.plan.import.planned'), fontSize: 11),
          ],
        ],
      ),
    );
  }
}
