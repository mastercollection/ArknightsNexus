import 'package:flutter/widgets.dart' show TextStyle;

import '../../domain/operator.dart';
import '../../domain/user_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/redesign/rd_widgets.dart';

/// `E1 Lv.35`: how a state is written in a route.
String planStateLabel(UserPlanOperatorState state) =>
    'E${state.elite} Lv.${state.level}';

/// What [state] has of everything a plan raises: `E2 Lv.60 · 스킬 7 ·
/// M3/M0/M0 · 모듈 3`. Untrained parts are left out. The elite phase, the
/// level and the skill level of a form are its base operator's, so a form
/// has only its masteries, which it always shows, and its modules.
String planStateSummary(
  NexusI18n i18n,
  PlanCostService costService,
  OperatorDetail detail,
  UserPlanOperatorState state, {
  required bool target,
}) {
  final form = isPlanForm(detail);
  final skills = costService.readSkillState(detail, state);
  final modules = [
    for (final module in detail.modules)
      if (state.module(module.uniEquipId) case final entry?)
        if ((target ? entry.targetStage : entry.currentStage) case final stage
            when stage > 0)
          stage,
  ];
  return [
    if (!form) planStateLabel(state),
    if (!form && skills.level > 1)
      i18n.t('rd.plan.import.skill', {'level': skills.level}),
    if (skills.hasMastery || form && skills.masteries.isNotEmpty)
      [for (final rank in skills.masteries) 'M$rank'].join('/'),
    if (modules.isNotEmpty)
      i18n.t('rd.plan.import.module', {'stage': modules.join('/')}),
  ].join(' · ');
}

/// The route of [plan] in one line: elite and level; for a form its class,
/// as it has the name of its base operator, with masteries and modules.
String planRouteLabel(
  NexusI18n i18n,
  PlanCostService costService,
  OperatorDetail detail,
  UserPlanOperator plan,
) {
  if (!isPlanForm(detail)) {
    return i18n.t('planPage.summary.routeLabel', {
      'current': planStateLabel(plan.current),
      'target': planStateLabel(plan.target),
    });
  }
  String side(UserPlanOperatorState state, {required bool target}) =>
      planStateSummary(i18n, costService, detail, state, target: target);
  return [
    i18n.profession(detail.profession),
    i18n.t('planPage.summary.routeLabel', {
      'current': side(plan.current, target: false),
      'target': side(plan.target, target: true),
    }),
  ].join(' · ');
}

/// How [planRouteLabel] is set: figures in the figure font, the words of a
/// form's route in the text font.
TextStyle planRouteStyle(OperatorDetail detail, {required double fontSize}) =>
    isPlanForm(detail)
        ? TextStyle(fontSize: fontSize, color: RdColors.secondary2)
        : RdText.mono(fontSize: fontSize, color: RdColors.secondary2);

/// The picture of [detail] (`RdPortrait.charId`).
String planPortraitId(OperatorDetail detail) =>
    isPlanForm(detail) ? planFormPortraitId(detail.id) : detail.id;

/// The picture of the form [formId]. A form has the art of elite 2 alone,
/// and the image source files not every form under its bare id as well.
String planFormPortraitId(String formId) => '${formId}_2';

/// The name for a screen reader and wherever a form stands without its
/// class: `아미야 (가드)`.
String planOperatorName(NexusI18n i18n, OperatorDetail detail) =>
    isPlanForm(detail)
        ? '${detail.name} (${i18n.profession(detail.profession)})'
        : detail.name;
