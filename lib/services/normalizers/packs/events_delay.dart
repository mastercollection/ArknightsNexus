import '../../../raw_models/events_activity_table.dart';

/// How many of the newest events the delay is the median of, and how many it
/// needs at least.
const _sample = 12;
const _minimum = 3;

/// How much later than the region of [source] the region of [own] usually
/// gets an event, in seconds: the median over the newest stage events both
/// had. Null with too few to go by.
///
/// Every pack that estimates a date uses this one number, so an event and the
/// banner that opens with it are expected in the same month.
int? usualEventDelay(
  RawEventsActivityTable own,
  RawEventsActivityTable source,
) {
  final shared = [
    for (final info in source.basicInfo.values)
      if (info.hasStage)
        if (own.basicInfo[info.id] case final here?)
          (at: info.startTime, delay: here.startTime - info.startTime),
  ]..sort((a, b) => a.at.compareTo(b.at));
  if (shared.length < _minimum) {
    return null;
  }
  final delays = [
    for (final event in shared.skip(
      shared.length > _sample ? shared.length - _sample : 0,
    ))
      event.delay,
  ]..sort();
  final middle = delays.length ~/ 2;
  final median = delays.length.isOdd
      ? delays[middle]
      : (delays[middle - 1] + delays[middle]) ~/ 2;
  return median < 0 ? null : median;
}
