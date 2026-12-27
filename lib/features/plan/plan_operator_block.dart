import 'package:flutter/material.dart';

import '../../domain/item.dart';
import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'plan_ahead.dart';
import 'plan_labels.dart';
import 'plan_tracks.dart';
import 'plan_widgets.dart';

export 'plan_labels.dart' show planStateLabel;

/// One planned operator of the plan page: a row with its route that opens
/// into step buttons in game order.
///
/// A tap on a step makes it the end of the target; the steps the current
/// state has are checked. What is already trained sits behind "I already
/// have progress", as the same rows for the current state.
class PlanOperatorBlock extends StatelessWidget {
  const PlanOperatorBlock({
    required this.i18n,
    required this.costService,
    required this.detail,
    required this.plan,
    required this.itemsById,
    required this.expanded,
    required this.progressOpen,
    required this.onToggle,
    required this.onToggleProgress,
    required this.onChanged,
    required this.onOpenDetail,
    this.onUseAccount,
    this.showsModule,
    super.key,
  });

  final NexusI18n i18n;
  final PlanCostService costService;
  final OperatorDetail detail;

  /// Resolved against [detail].
  final UserPlanOperator plan;
  final Map<String, ItemEntry> itemsById;
  final bool expanded;
  final bool progressOpen;
  final VoidCallback onToggle;
  final VoidCallback onToggleProgress;
  final ValueChanged<UserPlanOperator> onChanged;
  final VoidCallback onOpenDetail;

  /// Takes the current state from the game account; null when the account
  /// does not have the operator.
  final VoidCallback? onUseAccount;

  /// Whether the plan offers a module ([PlanAheadModules]); all when null.
  final bool Function(OperatorModule module)? showsModule;

  bool _shows(PlanTrack track) =>
      track.kind != PlanTrackKind.module ||
      (showsModule?.call(detail.modules[track.index]) ?? true);

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Material(
      color: RdColors.inner,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.card),
        side: BorderSide(
          color: expanded ? RdColors.accentLine : RdColors.line2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(compact),
          if (expanded)
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 16,
                4,
                compact ? 12 : 16,
                compact ? 12 : 16,
              ),
              child: _editor(compact),
            ),
        ],
      ),
    );
  }

  Widget _header(bool compact) {
    final source = detail.unreleasedSource;
    final name = planOperatorName(i18n, detail);
    final spoken =
        source == null ? name : '$name (${unreleasedLabel(i18n, source)})';
    final route = planRouteLabel(i18n, costService, detail, plan);
    return Semantics(
      button: true,
      expanded: expanded,
      label: i18n.t(
        expanded ? 'rd.plan.edit.close' : 'rd.plan.edit.open',
        {'name': spoken},
      ),
      value: route,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('plan-operator-${detail.id}'),
        onTap: onToggle,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: 8,
          ),
          child: Row(
            children: [
              RdPortrait(
                charId: detail.id,
                name: detail.name,
                size: 44,
                radius: RdRadii.control,
              ),
              const SizedBox(width: 12),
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
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: RdColors.text,
                            ),
                          ),
                        ),
                        if (source != null) ...[
                          const SizedBox(width: 6),
                          UnreleasedBadge(
                            key: ValueKey('plan-unreleased-${detail.id}'),
                            label: source.toUpperCase(),
                            small: true,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      route,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          RdText.mono(fontSize: 12, color: RdColors.secondary2),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                expanded ? Icons.expand_less : Icons.expand_more,
                color: RdColors.text2,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _editor(bool compact) {
    final editor = PlanStepEditor(costService, detail, plan);
    final missing = editor.missingLevel;
    final costs = costService.calculatePlanCostsWithItems(
      detail,
      plan,
      itemsById,
    );
    final lmd = costs.materials
            .where((material) => material.id == lmdItemId)
            .firstOrNull
            ?.count ??
        0;
    final issues = planIssueMessages(i18n, costs.issues);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tracks(editor, compact, current: false),
        if (missing != null) ...[
          const SizedBox(height: 10),
          RdNotice(
            key: ValueKey('plan-missing-level-${detail.id}'),
            tone: RdNoticeTone.warn,
            text: i18n.t('rd.plan.edit.missingLevel', {
              'elite': missing.elite,
              'level': missing.level,
            }),
          ),
        ],
        if (costs.ahead.missing > 0) ...[
          const SizedBox(height: 10),
          RdNotice(
            key: ValueKey('plan-block-missing-${detail.id}'),
            tone: RdNoticeTone.warn,
            text: i18n.t('rd.plan.ahead.missing', {
              'count': costs.ahead.missing,
            }),
          ),
        ],
        const SizedBox(height: 12),
        _progress(editor, compact),
        if (issues.isNotEmpty) ...[
          const SizedBox(height: 10),
          PlanValidationBox(messages: issues),
        ],
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${i18n.t('rd.plan.exp')} '),
                  TextSpan(
                    text: formatPlanNumber(costs.exp),
                    style: RdText.mono(fontSize: 13),
                  ),
                  TextSpan(text: '  ·  ${i18n.t('rd.plan.lmd')} '),
                  TextSpan(
                    text: formatPlanNumber(lmd),
                    style: RdText.mono(fontSize: 13),
                  ),
                ],
              ),
              key: ValueKey('plan-block-cost-${detail.id}'),
              style: RdText.caption,
            ),
            RdButton(
              key: ValueKey('plan-open-detail-${detail.id}'),
              label: i18n.t('rd.plan.edit.full'),
              variant: RdButtonVariant.tonal,
              height: compact ? 44 : 38,
              onPressed: onOpenDetail,
            ),
          ],
        ),
      ],
    );
  }

  Widget _progress(PlanStepEditor editor, bool compact) {
    final onUseAccount = this.onUseAccount;
    final missing = editor.missingCurrentLevel;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(RdRadii.inner),
        border: Border.all(color: RdColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: progressOpen,
            child: InkWell(
              key: ValueKey('plan-progress-${detail.id}'),
              borderRadius: BorderRadius.circular(RdRadii.inner),
              onTap: onToggleProgress,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 44 : 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          i18n.t('rd.plan.edit.progress'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: RdColors.text,
                          ),
                        ),
                      ),
                      Text(
                        isPlanForm(detail)
                            ? planStateSummary(
                                i18n,
                                costService,
                                detail,
                                plan.current,
                                target: false,
                              )
                            : planStateLabel(plan.current),
                        style: RdText.mono(fontSize: 12, color: RdColors.text2),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        progressOpen ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: RdColors.text2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (progressOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    i18n.t('rd.plan.edit.progressHint'),
                    style: RdText.caption,
                  ),
                  if (onUseAccount != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: RdButton(
                        key: ValueKey('plan-use-account-${detail.id}'),
                        label: i18n.t('rd.plan.edit.fromAccount'),
                        icon: Icons.person_outline,
                        height: compact ? 44 : 38,
                        onPressed: onUseAccount,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  _tracks(editor, compact, current: true),
                  if (missing != null) ...[
                    const SizedBox(height: 10),
                    RdNotice(
                      key: ValueKey('plan-missing-current-${detail.id}'),
                      tone: RdNoticeTone.warn,
                      text: i18n.t('rd.plan.edit.missingCurrentLevel', {
                        'elite': missing.elite,
                        'level': missing.level,
                      }),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _tracks(
    PlanStepEditor editor,
    bool compact, {
    required bool current,
  }) {
    final gap = SizedBox(height: compact ? 10 : 8);
    final state = current ? plan.current : plan.target;
    final side = i18n.t(current ? 'rd.plan.current' : 'rd.plan.target');
    final levelLabel = i18n.t(
      current ? 'rd.plan.edit.currentLevel' : 'rd.plan.edit.targetLevel',
      {'elite': state.elite},
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, track)
            in planTracksOf(costService, detail).where(_shows).indexed) ...[
          if (index > 0) gap,
          _TrackRow(
            label: _trackLabel(track),
            badge: switch (track.kind) {
              PlanTrackKind.module =>
                detail.modules[track.index].unreleasedSource,
              _ => null,
            },
            compact: compact,
            // Three steps leave room for the label beside them.
            stacked: compact && track.steps.length > 3,
            children: [
              for (final step in track.steps)
                _StepButton(
                  key: ValueKey(_stepKey(step, current: current)),
                  i18n: i18n,
                  step: step,
                  state: _stateOf(editor, step, current: current),
                  height: compact ? 44 : 36,
                  semanticLabel: _spokenStep(track, step),
                  onTap: () => onChanged(
                    current
                        ? editor.tapCurrent(track, step)
                        : editor.tapTarget(track, step),
                  ),
                ),
            ],
          ),
          if (track.kind == PlanTrackKind.level) ...[
            gap,
            _TrackRow(
              label: levelLabel,
              compact: compact,
              children: [
                PlanLevelStepper(
                  inputKey: ValueKey(
                    'plan-block-${current ? 'current' : 'target'}-level-'
                    '${detail.id}',
                  ),
                  value: state.level,
                  min: current ? 1 : editor.minTargetLevel,
                  max: costService.getEliteLevelCap(detail, state.elite),
                  fieldLabel: levelLabel,
                  decreaseLabel: i18n.t('rd.plan.levelDecrease', {
                    'side': side,
                  }),
                  increaseLabel: i18n.t('rd.plan.levelIncrease', {
                    'side': side,
                  }),
                  onChanged: (level) => onChanged(
                    current
                        ? editor.setCurrentLevel(level)
                        : editor.setTargetLevel(level),
                  ),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  /// In the rows of the current state a step is reached or it is not.
  PlanStepState _stateOf(
    PlanStepEditor editor,
    PlanStep step, {
    required bool current,
  }) {
    final state = editor.stateOf(step);
    return current && state == PlanStepState.planned
        ? PlanStepState.open
        : state;
  }

  String _stepKey(PlanStep step, {required bool current}) => [
        current ? 'plan-now' : 'plan-step',
        detail.id,
        step.kind.name,
        if (step.kind == PlanTrackKind.level) step.elite else step.index,
        step.value,
      ].join('-');

  String _trackLabel(PlanTrack track) => switch (track.kind) {
        PlanTrackKind.level => i18n.t('rd.plan.edit.levelTrack'),
        PlanTrackKind.skill => i18n.t('rd.plan.skills.level'),
        PlanTrackKind.mastery => detail.skills[track.index].name,
        PlanTrackKind.module => detail.modules[track.index].uniEquipName,
      };

  String _spokenStep(PlanTrack track, PlanStep step) => switch (step.kind) {
        PlanTrackKind.level => step.isPromotion
            ? i18n.t('rd.plan.step.promotion', {'elite': step.elite})
            : i18n.t('rd.plan.step.level', {
                'elite': step.elite,
                'level': step.value,
              }),
        PlanTrackKind.skill =>
          i18n.t('rd.plan.step.skill', {'level': step.value}),
        PlanTrackKind.mastery => '${_trackLabel(track)} '
            '${i18n.t('rd.plan.masteryRank', {'rank': step.value})}',
        PlanTrackKind.module => [
            _trackLabel(track),
            if (detail.modules[track.index].unreleasedSource case final source?)
              '(${unreleasedLabel(i18n, source)})',
            'Stage ${step.value}',
          ].join(' '),
      };
}

/// A label with controls that share the width evenly.
class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.label,
    required this.compact,
    required this.children,
    this.stacked = false,
    this.badge,
  });

  final String label;

  /// The region a module comes from that the selected one lacks.
  final String? badge;
  final bool compact;

  /// The label above the controls instead of beside them.
  final bool stacked;
  final List<Widget> children;

  /// So wide a step gets on PC, where the row would stretch it.
  static const _maxStepWidth = 92.0;

  @override
  Widget build(BuildContext context) {
    Widget text = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 12, height: 1.3, color: RdColors.text2),
    );
    if (badge case final source?) {
      text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          text,
          const SizedBox(height: 2),
          UnreleasedBadge(label: source.toUpperCase(), small: true),
        ],
      );
    }
    Widget controls = Row(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) SizedBox(width: compact ? 4 : 6),
          Expanded(child: child),
        ],
      ],
    );
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [text, const SizedBox(height: 4), controls],
      );
    }
    if (!compact) {
      final width =
          children.length == 1 ? 280 : _maxStepWidth * children.length;
      controls = Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width.toDouble()),
          child: controls,
        ),
      );
    }
    return Row(
      children: [
        SizedBox(width: compact ? 92 : 148, child: text),
        const SizedBox(width: 10),
        Expanded(child: controls),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.i18n,
    required this.step,
    required this.state,
    required this.height,
    required this.semanticLabel,
    required this.onTap,
    super.key,
  });

  final NexusI18n i18n;
  final PlanStep step;
  final PlanStepState state;
  final double height;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color border, Color color, String spoken) =
        switch (state) {
      PlanStepState.done => (
          RdColors.successFill,
          Colors.transparent,
          RdColors.success,
          'rd.plan.step.done',
        ),
      PlanStepState.planned => (
          RdColors.accentSoft,
          RdColors.accentLine,
          RdColors.accentText,
          'rd.plan.step.planned',
        ),
      PlanStepState.open => (
          RdColors.surface2,
          RdColors.border,
          RdColors.text2,
          'rd.plan.step.open',
        ),
    };
    final style = RdText.mono(fontSize: 12, color: color);
    final Widget label = switch (step.kind) {
      PlanTrackKind.level when step.isPromotion =>
        RdEliteIcon(step.elite, size: 22, excludeSemantics: true),
      PlanTrackKind.level => Text('Lv.${step.value}', style: style),
      PlanTrackKind.skill => Text('${step.value}', style: style),
      PlanTrackKind.mastery =>
        RdMasteryIcon(7 + step.value, size: 22, fallbackStyle: style),
      PlanTrackKind.module => Text('Stage ${step.value}', style: style),
    };
    return Semantics(
      button: true,
      selected: state != PlanStepState.open,
      label: semanticLabel,
      value: i18n.t(spoken),
      excludeSemantics: true,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          side: BorderSide(color: border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: onTap,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state == PlanStepState.done) ...[
                        Icon(Icons.check, size: 14, color: color),
                        const SizedBox(width: 2),
                      ],
                      label,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
