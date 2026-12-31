import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'plan_widgets.dart';

/// EXP and LMD of every elite phase per rarity, highest rarity first,
/// computed from the level tables of the selected region: one operator of
/// each rarity stands for the rest, as the tables and level caps only
/// differ by rarity.
final planCostReferenceOfProvider = FutureProvider.autoDispose
    .family<List<PlanLevelCostReference>, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  final operatorService = ref.watch(operatorServiceProvider);
  final costService = ref.watch(planCostServiceProvider);

  final operators =
      await operatorService.listOperators(OperatorQuery(region: region));
  final byRarity = <int, List<OperatorSummary>>{};
  for (final operator in operators) {
    byRarity.putIfAbsent(operator.rarity, () => []).add(operator);
  }

  final rarities = byRarity.keys.toList()..sort((a, b) => b.compareTo(a));
  final references = <PlanLevelCostReference>[];
  for (final rarity in rarities) {
    // An operator without level data (a detail that cannot be read) is
    // passed over; a few tries are enough.
    for (final candidate in byRarity[rarity]!.take(3)) {
      final detail =
          await operatorService.getOperatorDetail(region, candidate.id);
      if (detail == null) {
        continue;
      }
      final reference = costService.levelCostReference(detail);
      if (reference.phases.isNotEmpty) {
        references.add(reference);
        break;
      }
    }
  }
  return references;
});

/// [planCostReferenceOfProvider] of the selected region.
final planCostReferenceProvider =
    ofSelectedRegionAutoDispose(planCostReferenceOfProvider);

/// Opens the level cost table: a bottom sheet on phones, a dialog on PC.
Future<void> showPlanCostReferenceSheet(BuildContext context) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    builder: (_) => const _PlanCostReferenceSheet(),
  );
}

class _PlanCostReferenceSheet extends ConsumerWidget {
  const _PlanCostReferenceSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(planCostReferenceProvider).orLoading;

    final List<Widget> body = async.when(
      // A static glyph, not a spinner: see the home plan card.
      loading: () => [
        RdStatePanel(
          kind: RdStateKind.loading,
          layout: RdStateLayout.inline,
          leading: const Icon(
            Icons.hourglass_empty_rounded,
            size: 16,
            color: RdColors.accent,
          ),
          title: i18n.t('rd.plan.loading'),
        ),
      ],
      error: (error, _) => [
        RdStatePanel(
          kind: RdStateKind.error,
          layout: RdStateLayout.inline,
          title: i18n.t('rd.plan.reference.errorTitle'),
          message: failureText(i18n, error),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.invalidate(planCostReferenceOfProvider),
          ),
        ),
      ],
      data: (references) => [
        if (references.isEmpty)
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.inline,
            title: i18n.t('rd.plan.reference.empty'),
          )
        else
          for (var i = 0; i < references.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _RarityBlock(reference: references[i], i18n: i18n),
          ],
      ],
    );

    return RdSheetFrame(
      key: const Key('plan-cost-reference-sheet'),
      title: i18n.t('rd.plan.reference.title'),
      closeLabel: i18n.t('common.close'),
      sheetMaxHeightFactor: 0.92,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            i18n.t('rd.plan.reference.description'),
            style: RdText.caption,
          ),
          const SizedBox(height: 12),
          ...body,
          const SizedBox(height: 12),
          Text(
            i18n.t('rd.plan.reference.note'),
            style: const TextStyle(fontSize: 11, color: RdColors.muted),
          ),
        ],
      ),
    );
  }
}

/// One rarity: its stars, the totals, and a row per elite phase.
class _RarityBlock extends StatelessWidget {
  const _RarityBlock({required this.reference, required this.i18n});

  final PlanLevelCostReference reference;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(fontSize: 11, color: RdColors.secondary2);
    final numberStyle = RdText.mono(fontSize: 12, color: RdColors.text);

    Widget number(String text, {TextStyle? style}) => Padding(
          padding: const EdgeInsets.only(left: 6, top: 5, bottom: 5),
          child: Text(
            text,
            textAlign: TextAlign.end,
            style: style ?? numberStyle,
          ),
        );
    Widget header(String text) => Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 4),
          child: Text(text, textAlign: TextAlign.end, style: headerStyle),
        );

    return RdInset(
      key: Key('plan-cost-reference-${reference.rarity}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            label: i18n.t('rd.plan.reference.rarity', {
              'rarity': reference.rarity,
            }),
            child: ExcludeSemantics(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: PlanStars(rarity: reference.rarity, fontSize: 14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Table(
            columnWidths: const {
              0: FlexColumnWidth(1.25),
              1: FlexColumnWidth(),
              2: FlexColumnWidth(),
              3: FlexColumnWidth(),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      i18n.t('rd.plan.reference.phase'),
                      style: headerStyle,
                    ),
                  ),
                  header(i18n.t('rd.plan.exp')),
                  header(i18n.t('rd.plan.reference.levelLmd')),
                  header(i18n.t('rd.plan.reference.promotionLmd')),
                ],
              ),
              for (final phase in reference.phases)
                TableRow(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: RdColors.border)),
                  ),
                  children: [
                    Row(
                      children: [
                        RdEliteIcon(phase.elite, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Lv.1 → ${phase.levelCap}',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.fade,
                            style: numberStyle,
                          ),
                        ),
                      ],
                    ),
                    number(formatPlanNumber(phase.exp)),
                    number(formatPlanNumber(phase.lmd)),
                    number(
                      phase.elite == 0
                          ? '–'
                          : formatPlanNumber(phase.promotionLmd),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            i18n.t('rd.plan.reference.total', {
              'exp': formatPlanNumber(reference.exp),
              'lmd': formatPlanNumber(reference.lmd),
            }),
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: RdColors.accentText,
            ),
          ),
        ],
      ),
    );
  }
}
