import 'package:intl/intl.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_curve.dart';
import '../../services/dps/dps_engine.dart';
import '../../services/dps/dps_loadout.dart';
import '../../services/dps/dps_rules.dart';
import 'dps_controller.dart';

final _whole = NumberFormat('#,##0', 'en_US');
final _tenths = NumberFormat('#,##0.0', 'en_US');
final _short = NumberFormat('#,##0.##', 'en_US');

/// `1,234`, and `5.3` where the rounding would show.
String formatDps(double value) =>
    value < 10 ? _tenths.format(value) : _whole.format(value);

/// `1.25`, `30`: at most two decimals.
String formatDpsShort(num value) => _short.format(value);

String dpsMetricLabel(NexusI18n i18n, DpsMetric metric) =>
    i18n.t('dps.metric.${metric.name}');

/// The stat an axis stands for, named as the enemy pages do.
String dpsAxisLabel(NexusI18n i18n, DpsAxis axis) => i18n.t(
      switch (axis) {
        DpsAxis.defense => 'stages.col.def',
        DpsAxis.resistance => 'stages.col.res',
      },
    );

/// A row's number of [metric]; a dash when there is none.
String dpsValueText(NexusI18n i18n, DpsRow row, DpsMetric metric) {
  final value = row.numbers.of(metric);
  if (value == null) {
    return '-';
  }
  if (!metric.lowerIsBetter) {
    return formatDps(value);
  }
  // An instant skill is counted in uses, everything else in attacks.
  final unit =
      metric == DpsMetric.skillKill && row.profile.form == DpsForm.instant
          ? 'use'
          : 'attack';
  return i18n.t(
    value == 1 ? 'dps.value.$unit' : 'dps.value.${unit}s',
    {'count': _whole.format(value)},
  );
}

/// The operator's name, with its place among several of the same operator.
String dpsOperatorName(OperatorDetail detail, int copy) =>
    copy == 0 ? detail.name : '${detail.name} #$copy';

/// `X3` for the third stage of an X module.
String dpsModuleShort(OperatorModule module, int stage) {
  final type = module.typeIcon.trim().toUpperCase();
  return '${type.split('-').last}$stage';
}

/// `E2 90 · X3 · Pot. 1`.
String dpsBuildText(
  NexusI18n i18n,
  OperatorDetail detail,
  DpsLoadout loadout,
) {
  final module = loadout.moduleIn(detail);
  return [
    '${i18n.t('operatorDetail.labels.eliteShort', {'elite': loadout.elite})} '
        '${loadout.level}',
    if (module != null) dpsModuleShort(module, loadout.moduleStage),
    i18n.t('account.operator.potential', {'value': loadout.potential}),
  ].join(' · ');
}

/// `Lv.7`, or `M3` for the third mastery above it.
String dpsSkillRank(NexusI18n i18n, int level) => level > dpsMaxSkillLevel
    ? 'M${level - dpsMaxSkillLevel}'
    : i18n.t('operatorDetail.labels.conditionLevel', {'level': level});

/// `S3 Judgement`.
String dpsSkillName(NexusI18n i18n, OperatorDetail detail, int? skill) =>
    skill == null
        ? i18n.t('dps.row.noSkill')
        : 'S${skill + 1} ${detail.skills[skill].name}';

/// What a partly modelled row leaves out, in one line.
String dpsGapsText(NexusI18n i18n, DpsProfile profile) => i18n.t(
      'dps.row.leftOut',
      {
        'parts': [
          for (final gap in DpsGap.values)
            if (profile.gaps.contains(gap))
              gap == DpsGap.other && profile.unknownKeys.isNotEmpty
                  ? i18n.t(
                      'dps.gap.otherKeys',
                      {'keys': profile.unknownKeys.join(', ')},
                    )
                  : i18n.t('dps.gap.${gap.name}'),
        ].join(', '),
      },
    );

/// The attack behind the numbers, without and with the skill.
List<(String, String)> dpsWorkings(NexusI18n i18n, DpsProfile profile) {
  String attack(double attack, double interval, DpsDamage damage) => [
        i18n.t('dps.detail.attack', {'value': _whole.format(attack)}),
        i18n.t('dps.detail.interval', {'value': formatDpsShort(interval)}),
        i18n.t('dps.damage.${damage.name}'),
      ].join(' · ');

  final seconds = profile.seconds;
  final shots = profile.shots;
  return [
    if (profile.attacksNormally)
      (
        i18n.t('dps.detail.normal'),
        attack(profile.attack, profile.interval, profile.normalDamage),
      ),
    if (profile.form case final form?)
      (
        i18n.t('dps.detail.skill'),
        [
          if (form == DpsForm.instant)
            i18n.t('dps.detail.instant')
          else ...[
            attack(
              profile.skillAttack,
              profile.skillInterval,
              profile.skillDamage,
            ),
            if (shots != null)
              i18n.t('dps.detail.shots', {'value': formatDpsShort(shots)}),
            if (seconds != null)
              i18n.t('dps.detail.seconds', {'value': formatDpsShort(seconds)})
            else if (form == DpsForm.lasting)
              i18n.t('dps.detail.lasting'),
          ],
          i18n.t(
            'dps.detail.sp.${profile.recovery.name}',
            {'value': profile.spCost},
          ),
        ].join(' · '),
      ),
  ];
}
