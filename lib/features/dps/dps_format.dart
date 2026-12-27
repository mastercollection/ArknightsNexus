import 'package:intl/intl.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_curve.dart';
import '../../services/dps/dps_engine.dart';
import '../../services/dps/dps_loadout.dart';
import '../../services/dps/dps_rules.dart';
import '../../services/dps/talent_rules.dart';
import 'dps_controller.dart';

final _whole = NumberFormat('#,##0', 'en_US');
final _tenths = NumberFormat('#,##0.0', 'en_US');
final _short = NumberFormat('#,##0.##', 'en_US');

/// `1,234`, and `5.3` where the rounding would show.
String formatDps(double value) =>
    value < 10 ? _tenths.format(value) : _whole.format(value);

/// `1.25`, `30`: at most two decimals.
String formatDpsShort(num value) => _short.format(value);

String dpsMetricLabel(
  NexusI18n i18n,
  DpsMetric metric, [
  DpsMode mode = DpsMode.damage,
]) =>
    i18n.t('${_metricKey(mode)}.${metric.name}');

String dpsMetricHint(NexusI18n i18n, DpsMetric metric, DpsMode mode) =>
    i18n.t('${_metricKey(mode)}.${metric.name}.hint');

String _metricKey(DpsMode mode) => switch (mode) {
      DpsMode.damage => 'dps.metric',
      DpsMode.healing => 'dps.heal.metric',
    };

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

/// The skill of a row, or its summon with their number: `Mon3tr x1`.
String dpsRowName(NexusI18n i18n, DpsRow row) => switch (row.token) {
      null => dpsSkillName(i18n, row.detail, row.skill),
      final token => i18n.t(
          'dps.summon.row',
          {'name': token.detail.name, 'count': row.count},
        ),
    };

/// `Mastery · ATK +8%`: a counted talent or module effect.
String dpsBonusText(NexusI18n i18n, DpsBonus bonus) {
  final value = bonus.value;
  String signed(double value) =>
      '${value < 0 ? '-' : '+'}${formatDpsShort(value.abs())}';
  final text = switch (bonus.kind) {
    DpsBonusKind.atk => '${signed(value * 100)}%',
    DpsBonusKind.speed || DpsBonusKind.interval => signed(value),
    DpsBonusKind.ignoredShare => '${formatDpsShort(value * 100)}%',
    _ => formatDpsShort(value),
  };
  return '${bonus.name ?? i18n.t('dps.module')} · '
      '${i18n.t('dps.bonus.${bonus.kind.name}', {'value': text})}';
}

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

/// The attack behind the numbers, without and with the skill, and the
/// talents and module effects in it.
List<(String, String)> dpsWorkings(NexusI18n i18n, DpsProfile profile) {
  String attack(double attack, double interval, DpsDamage damage) => [
        i18n.t('dps.detail.attack', {'value': _whole.format(attack)}),
        i18n.t('dps.detail.interval', {'value': formatDpsShort(interval)}),
        i18n.t('dps.damage.${damage.name}'),
      ].join(' · ');

  String percent(double share) => '${formatDpsShort(share * 100)}%';
  // What a bard gives every second does not come with its attacks.
  String restores(double attack, double share) => [
        i18n.t('dps.detail.attack', {'value': _whole.format(attack)}),
        i18n.t('dps.detail.aura', {'value': percent(share)}),
      ].join(' · ');
  final aura = profile.auraShare;
  final share = profile.healShare;
  final seconds = profile.seconds;
  final shots = profile.shots;
  return [
    if (profile.attacksNormally)
      (
        i18n.t('dps.detail.normal'),
        [
          attack(profile.attack, profile.interval, profile.normalDamage),
          if (share != null)
            i18n.t('dps.detail.healShare', {'value': percent(share)}),
        ].join(' · '),
      )
    else if (aura != null)
      (
        i18n.t('dps.detail.normal'),
        restores(profile.attack, aura),
      ),
    if (profile.form case final form?)
      (
        i18n.t('dps.detail.skill'),
        [
          if (form == DpsForm.instant)
            i18n.t('dps.detail.instant')
          else ...[
            if (profile.skillAuraShare case final aura?)
              restores(profile.skillAttack, aura)
            else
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
    if (profile.bonuses.isNotEmpty)
      (
        i18n.t('dps.detail.bonuses'),
        [
          for (final bonus in profile.bonuses) dpsBonusText(i18n, bonus),
        ].join(', '),
      ),
  ];
}
