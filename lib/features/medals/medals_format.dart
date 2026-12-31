import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/medal_service.dart';
import '../events/events_format.dart' show formatEventDateTime;
import 'medals_catalog.dart';

/// `T3`: the grade as the table names it. The advanced versions, `T2D5`
/// there, have a word instead.
String medalGradeLabel(NexusI18n i18n, MedalGrade grade) => switch (grade) {
      MedalGrade.first => 'T1',
      MedalGrade.second => 'T2',
      MedalGrade.third => 'T3',
      MedalGrade.advanced => i18n.t('medals.grade.advanced'),
    };

/// What it takes to get [medal]: the text of the table, or for a medal that
/// stands for a whole set how many it takes.
String medalConditionText(NexusI18n i18n, Medal medal) {
  if (medal.condition.isNotEmpty) {
    return medal.condition;
  }
  return medal.requiredIds.isEmpty
      ? i18n.t('medals.condition.unknown')
      : i18n.t('medals.condition.set', {'count': medal.requiredIds.length});
}

/// How many of [medals] the region has, then how many it does not have yet:
/// those are never part of its count. A set only a region ahead has says so
/// itself and is counted as it is ([isAhead]).
String medalCountText(
  NexusI18n i18n,
  Iterable<Medal> medals, {
  bool isAhead = false,
}) {
  final own = medals.where((medal) => !medal.isUnreleased).length;
  final ahead = medals.length - own;
  if (isAhead || ahead == 0) {
    return '${medals.length}';
  }
  return [
    if (own > 0) '$own',
    i18n.t('medals.countAhead', {'count': ahead}),
  ].join(' · ');
}

/// Whether [medal] can be earned; null for one without a limit.
String? medalTimingText(NexusI18n i18n, Medal medal, int now) {
  if (medal.periods == null) {
    return null;
  }
  final (:status, :date) = medalTimingAt(medal, now);
  String dated(String key) =>
      i18n.t('medals.period.$key', {'date': formatEventDateTime(date!)});
  return switch (status) {
    MedalStatus.unlimited => i18n.t('medals.period.open'),
    MedalStatus.running => dated('running'),
    MedalStatus.waiting => dated('waiting'),
    MedalStatus.over =>
      date == null ? i18n.t('medals.period.overUnknown') : dated('over'),
  };
}

/// `2025-11-13 16:00 – 2025-12-04 03:59`, or the one end that is known.
String medalPeriodText(NexusI18n i18n, MedalPeriod period) =>
    switch ((period.start, period.end)) {
      (final start?, final end?) =>
        '${formatEventDateTime(start)} – ${formatEventDateTime(end)}',
      (final start?, null) => i18n.t(
          'medals.period.since',
          {'date': formatEventDateTime(start)},
        ),
      (null, final end?) => i18n.t(
          'medals.period.until',
          {'date': formatEventDateTime(end)},
        ),
      (null, null) => i18n.t('medals.period.open'),
    };
