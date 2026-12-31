import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';

/// When [bond] is on, in our words.
String autochessBondCondition(NexusI18n i18n, AutochessBond bond) {
  final from = bond.counts.firstOrNull ?? 0;
  final until = bond.counts.elementAtOrNull(1);
  final rule = switch (bond.rule) {
    AutochessBondRule.atLeast =>
      i18n.t('autochess.bond.rule.atLeast', {'count': from}),
    AutochessBondRule.goldenAtLeast =>
      i18n.t('autochess.bond.rule.goldenAtLeast', {'count': from}),
    AutochessBondRule.below when until == from + 1 =>
      i18n.t('autochess.bond.rule.exactly', {'count': from}),
    AutochessBondRule.below when until != null =>
      i18n.t('autochess.bond.rule.below', {'from': from, 'until': until}),
    AutochessBondRule.below ||
    AutochessBondRule.other =>
      i18n.t('autochess.bond.rule.other'),
  };
  if (bond.rule == AutochessBondRule.other) {
    return rule;
  }
  return i18n.t('autochess.bond.condition', {
    'scope': i18n.t('autochess.bond.scope.${bond.scope.name}'),
    'rule': rule,
  });
}

/// A step of [bond]: `6명`, `중첩 40`. Null for a kind of step the app does
/// not know.
String? autochessBondStep(NexusI18n i18n, AutochessBond bond, int count) =>
    switch (bond.phases?.kind) {
      AutochessPhaseKind.people
          when bond.rule == AutochessBondRule.goldenAtLeast =>
        i18n.t('autochess.bond.step.golden', {'count': count}),
      AutochessPhaseKind.people =>
        i18n.t('autochess.bond.step.people', {'count': count}),
      AutochessPhaseKind.stacks =>
        i18n.t('autochess.bond.step.stacks', {'count': count}),
      _ => null,
    };

/// The steps of [bond] on one line; empty where only its text names them.
String autochessBondSteps(NexusI18n i18n, AutochessBond bond) => [
      for (final count in bond.phases?.counts ?? const <int>[])
        if (autochessBondStep(i18n, bond, count) case final step?) step,
    ].join(' → ');

/// How often [skill] can be used; null where the table sets no number.
String? autochessSkillUses(NexusI18n i18n, AutochessBandSkill skill) =>
    skill.uses <= 0
        ? null
        : switch (skill.limit) {
            'ROUND_RESET' =>
              i18n.t('autochess.skill.perRound', {'count': skill.uses}),
            'ALL_LIMIT' =>
              i18n.t('autochess.skill.perRun', {'count': skill.uses}),
            'COOLDOWN' =>
              i18n.t('autochess.skill.cooldown', {'count': skill.uses}),
            _ => null,
          };

String autochessModeTypeLabel(NexusI18n i18n, AutochessModeType type) =>
    i18n.t('autochess.mode.type.${type.name}');

/// The modes of [season] in groups that a list can name with one label:
/// neighbours of one type that no strategy tells apart.
List<List<AutochessMode>> autochessModeGroups(AutochessSeason season) =>
    _runsOf(season.modes, (first, second) {
      bool has(AutochessBand band, AutochessMode mode) =>
          band.modeIds.contains(mode.id);
      return season.bands
          .every((band) => has(band, first) == has(band, second));
    });

/// [modes] of [season] on one line, neighbours of one type together.
String autochessModeNames(
  NexusI18n i18n,
  AutochessSeason season,
  Iterable<AutochessMode> modes,
) {
  final ids = {for (final mode in modes) mode.id};
  return [
    for (final run in _runsOf(
      season.modes,
      (first, second) => ids.contains(first.id) == ids.contains(second.id),
    ))
      if (ids.contains(run.first.id)) autochessModeRunLabel(i18n, season, run),
  ].join(', ');
}

/// The type alone when [run] is all of it, else the first and the last name.
/// The type goes before a name that a mode of another type has as well.
String autochessModeRunLabel(
  NexusI18n i18n,
  AutochessSeason season,
  List<AutochessMode> run,
) {
  final type = run.first.type;
  final isPlayed =
      type == AutochessModeType.single || type == AutochessModeType.multi;
  if (isPlayed &&
      run.length > 1 &&
      season.modes.where((mode) => mode.type == type).length == run.length) {
    return autochessModeTypeLabel(i18n, type);
  }
  final names = {run.first.name, run.last.name}.join(' – ');
  final isShared = season.modes.any(
    (mode) => mode.type != type && run.any((own) => own.name == mode.name),
  );
  return isPlayed && isShared
      ? '${autochessModeTypeLabel(i18n, type)} · $names'
      : names;
}

/// [modes] cut where the type changes or [isAlike] does not hold for two
/// neighbours.
List<List<AutochessMode>> _runsOf(
  List<AutochessMode> modes,
  bool Function(AutochessMode first, AutochessMode second) isAlike,
) {
  final runs = <List<AutochessMode>>[];
  for (final mode in modes) {
    final last = runs.lastOrNull?.last;
    if (last != null && last.type == mode.type && isAlike(last, mode)) {
      runs.last.add(mode);
    } else {
      runs.add([mode]);
    }
  }
  return runs;
}

/// A line of the table's effects without the dot some languages start it
/// with.
String autochessEffectLine(String line) =>
    line.replaceFirst(RegExp(r'^[·・•]\s*'), '');
