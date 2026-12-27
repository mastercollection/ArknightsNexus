import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/operator_lookup.dart';
import '../shared/operator_search.dart';
import 'plan_labels.dart';

/// Lets the plan page refresh or close the open picker.
class PlanPickerController {
  PlanPickerController(this.context, this.refresh);

  final BuildContext context;
  final VoidCallback refresh;
}

/// Opens the operator picker: a centred dialog on PC/tablet, a bottom sheet
/// on phones. Completes when it closes.
Future<void> showPlanOperatorPicker({
  required BuildContext context,
  required ValueChanged<PlanPickerController> onAttach,
  required String Function() query,
  required ValueChanged<String> onQueryChanged,
  required List<OperatorSummary> Function() operators,
  required Future<void> Function(String operatorId) onAdd,
}) {
  final height = MediaQuery.sizeOf(context).height;
  final compact = context.rdLayout == RdLayout.compact;
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    dialogAlignment: Alignment.topCenter,
    dialogPadding: const EdgeInsets.fromLTRB(16, 72, 16, 24),
    dialogMaxHeight: math.min(640.0, height - 72 - 24),
    builder: (_) => PlanOperatorPicker(
      compact: compact,
      onAttach: onAttach,
      query: query,
      onQueryChanged: onQueryChanged,
      operators: operators,
      onAdd: onAdd,
    ),
  );
}

/// Picker body: eyebrow + title + close, search, and the addable operators.
/// Tapping a row adds the operator and keeps the picker open (the row then
/// leaves the list), as in the Vue drawer.
class PlanOperatorPicker extends ConsumerStatefulWidget {
  const PlanOperatorPicker({
    required this.compact,
    required this.onAttach,
    required this.query,
    required this.onQueryChanged,
    required this.operators,
    required this.onAdd,
    super.key,
  });

  final bool compact;
  final ValueChanged<PlanPickerController> onAttach;
  final String Function() query;
  final ValueChanged<String> onQueryChanged;
  final List<OperatorSummary> Function() operators;
  final Future<void> Function(String operatorId) onAdd;

  @override
  ConsumerState<PlanOperatorPicker> createState() => _PlanOperatorPickerState();
}

class _PlanOperatorPickerState extends ConsumerState<PlanOperatorPicker> {
  late final _controller = TextEditingController(text: widget.query());

  @override
  void initState() {
    super.initState();
    widget.onAttach(PlanPickerController(context, _refresh));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // The search widens when the skill and talent names arrive.
    ref.watch(operatorSearchNamesProvider);
    final operators = widget.operators();
    final formIds = {
      for (final form in ref.watch(operatorFormsProvider).valueOrNull?.forms ??
          const <OperatorForm>[])
        form.operator.id,
    };
    final compact = widget.compact;
    final closeLabel = i18n.t('common.close');

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  i18n.t('planPage.picker.title'),
                  style: TextStyle(
                    fontSize: compact ? 18 : 20,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final search = RdSearchField(
      controller: _controller,
      hintText: i18n.t('rd.plan.picker.search'),
      height: compact ? 44 : 46,
      onChanged: (value) {
        widget.onQueryChanged(value);
        setState(() {});
      },
    );

    final Widget list = operators.isEmpty
        ? RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            surface: RdStateSurface.inset,
            title: i18n.t('planPage.picker.emptyTitle'),
            message: i18n.t('planPage.picker.emptyDescription'),
          )
        : ListView.separated(
            shrinkWrap: !compact,
            padding: EdgeInsets.zero,
            itemCount: operators.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final operator = operators[index];
              return _PickerRow(
                operator: operator,
                portraitId: formIds.contains(operator.id)
                    ? planFormPortraitId(operator.id)
                    : operator.id,
                unreleasedLabel: switch (operator.unreleasedSource) {
                  final source? => unreleasedLabel(i18n, source),
                  null => null,
                },
                professionLabel: i18n.profession(operator.profession),
                addLabel: i18n.t('planPage.picker.add'),
                semanticLabel: i18n.t('rd.plan.addNamedToPlan', {
                  'name': operator.name,
                }),
                compact: compact,
                onTap: () async {
                  await widget.onAdd(operator.id);
                  _refresh();
                },
              );
            },
          );

    return RdSheetFrame(
      header: header,
      closeLabel: closeLabel,
      closeKey: const Key('plan-picker-close'),
      color: RdColors.sheet,
      sheetHeight: math.min(600.0, MediaQuery.sizeOf(context).height * 0.88),
      dialogPadding: const EdgeInsets.all(20),
      headerGap: compact ? 12 : 14,
      scrollable: false,
      child: Column(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          SizedBox(height: compact ? 12 : 14),
          if (operators.isEmpty)
            list
          else if (compact)
            Expanded(child: list)
          else
            Flexible(child: list),
        ],
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.operator,
    required this.portraitId,
    required this.unreleasedLabel,
    required this.professionLabel,
    required this.addLabel,
    required this.semanticLabel,
    required this.compact,
    required this.onTap,
  });

  final OperatorSummary operator;
  final String portraitId;

  /// Badge text of an operator the region has not released.
  final String? unreleasedLabel;
  final String professionLabel;
  final String addLabel;
  final String semanticLabel;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.inner);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: RdColors.sheetOption,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.white8),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 60 : 0),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: compact ? 8 : 10,
              ),
              child: Row(
                children: [
                  RdPortrait(
                    charId: portraitId,
                    name: operator.name,
                    size: 44,
                    radius: RdRadii.control,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                operator.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: RdColors.text,
                                ),
                              ),
                            ),
                            if (unreleasedLabel case final label?) ...[
                              const SizedBox(width: 6),
                              UnreleasedBadge(
                                key: ValueKey(
                                  'plan-picker-unreleased-${operator.id}',
                                ),
                                label: label,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          professionLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: RdColors.secondary2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: RdColors.chipOnFill,
                      borderRadius: BorderRadius.circular(RdRadii.chip),
                      border: Border.all(color: RdColors.linkBorder),
                    ),
                    child: Text(
                      addLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: RdColors.linkText,
                      ),
                    ),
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

/// `pickerOperators`: not yet in the plan and matching the query
/// ([operatorMatchesQuery]: the name, the code name, the class and, with
/// [names], the skills and talents).
List<OperatorSummary> filterPlanPickerOperators({
  required List<OperatorSummary> operators,
  required List<String> selectedIds,
  required String query,
  required NexusI18n i18n,
  Map<String, OperatorSearchNames> names = const {},
}) {
  final needle = operatorSearchNeedle(query);
  return operators
      .where(
        (operator) =>
            !selectedIds.contains(operator.id) &&
            operatorMatchesQuery(
              operator,
              needle,
              i18n,
              names: names[operator.id],
            ),
      )
      .toList();
}
