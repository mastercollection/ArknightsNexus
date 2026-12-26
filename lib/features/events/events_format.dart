import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';

String _two(int value) => value.toString().padLeft(2, '0');

/// `2026-04-14`, in the device's time zone.
String formatEventDate(int epochSeconds) {
  final time = EventService.dateTimeOf(epochSeconds);
  return '${time.year}-${_two(time.month)}-${_two(time.day)}';
}

/// `2026-04-14 16:00`, in the device's time zone.
String formatEventDateTime(int epochSeconds) {
  final time = EventService.dateTimeOf(epochSeconds);
  return '${formatEventDate(epochSeconds)} '
      '${_two(time.hour)}:${_two(time.minute)}';
}

/// `04-14`, in the device's time zone.
String formatEventShortDate(int epochSeconds) {
  final time = EventService.dateTimeOf(epochSeconds);
  return '${_two(time.month)}-${_two(time.day)}';
}

/// `2026-04-14 16:00 – 2026-05-04 03:59`.
String formatEventDateTimeRange(int startSeconds, int endSeconds) =>
    '${formatEventDateTime(startSeconds)} – '
    '${formatEventDateTime(endSeconds)}';

/// `2026-04-14 – 05-04`; the end keeps its year when it differs.
String formatEventDateRange(int startSeconds, int endSeconds) {
  final start = EventService.dateTimeOf(startSeconds);
  final end = EventService.dateTimeOf(endSeconds);
  final endText = start.year == end.year
      ? '${_two(end.month)}-${_two(end.day)}'
      : formatEventDate(endSeconds);
  return '${formatEventDate(startSeconds)} – $endText';
}

/// The dates of [event] on one line: [formatEventDateRange], or only the
/// start of a mode that stays.
String formatEventDates(NexusI18n i18n, EventEntry event) => event.isPermanent
    ? i18n.t(
        'events.dates.permanent',
        {'date': formatEventDate(event.startTime)},
      )
    : formatEventDateRange(event.startTime, event.endTime);

/// [formatEventDateTimeRange], or for a [permanent] mode its start and why no
/// end is shown.
String formatEventPeriod(
  NexusI18n i18n,
  int startSeconds,
  int endSeconds, {
  required bool permanent,
}) =>
    permanent
        ? i18n.t(
            'events.detail.period.permanent',
            {'date': formatEventDateTime(startSeconds)},
          )
        : formatEventDateTimeRange(startSeconds, endSeconds);

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The month of [epochSeconds] the way the locale writes one (`2027년 1월`,
/// `Jan 2027`).
String formatEventMonth(NexusI18n i18n, int epochSeconds) {
  final time = EventService.dateTimeOf(epochSeconds);
  return i18n.t('events.month', {
    'year': time.year,
    'month': time.month,
    'name': _monthNames[time.month - 1],
  });
}

String eventKindLabel(NexusI18n i18n, EventKind kind) =>
    i18n.t('events.kind.${kind.name}');
