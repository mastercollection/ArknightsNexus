import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/packs/events.dart';
import 'package:arknight_nexus/features/events/events_format.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/event_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The pack's seconds for a time on this device, so the texts do not depend
/// on the zone the tests run in.
int _seconds(int year, int month, int day, [int hour = 0, int minute = 0]) =>
    EventService.epochSecondsOf(DateTime(year, month, day, hour, minute));

void main() {
  test('dates are written in the device\'s time', () {
    final at = _seconds(2026, 4, 14, 11, 5);

    expect(formatEventDate(at), '2026-04-14');
    expect(formatEventDateTime(at), '2026-04-14 11:05');
    expect(formatEventShortDate(at), '04-14');
  });

  test('a range within a year names the year once', () {
    expect(
      formatEventDateRange(_seconds(2026, 4, 14), _seconds(2026, 5, 5)),
      '2026-04-14 – 05-05',
    );
    expect(
      formatEventDateRange(_seconds(2026, 12, 26), _seconds(2027, 1, 5)),
      '2026-12-26 – 2027-01-05',
    );
    expect(
      formatEventDateTimeRange(
        _seconds(2026, 4, 14, 16),
        _seconds(2026, 5, 5, 3, 59),
      ),
      '2026-04-14 16:00 – 2026-05-05 03:59',
    );
  });

  test('a mode that stays has a start and no end', () {
    const i18n = NexusI18n(RegionCode.kr);
    final start = _seconds(2026, 11, 8, 17);
    EventEntry entry(int end) => EventEntry(
          id: 'act3autochess',
          name: '',
          kind: EventKind.special,
          type: 'AUTOCHESS',
          startTime: start,
          endTime: end,
        );

    expect(
      formatEventDates(i18n, entry(_seconds(2026, 11, 20))),
      '2026-11-08 – 11-20',
    );
    expect(formatEventDates(i18n, entry(4092580799)), '2026-11-08부터 상시');
    final period = formatEventPeriod(i18n, start, 4092580799, permanent: true);
    expect(period, startsWith('2026-11-08 17:00'));
    expect(period, isNot(contains('2099')));
  });

  test('a month is written the way the locale writes one', () {
    final at = _seconds(2027, 1, 20);

    expect(formatEventMonth(const NexusI18n(RegionCode.kr), at), '2027년 1월');
    expect(formatEventMonth(const NexusI18n(RegionCode.jp), at), '2027年1月');
    expect(formatEventMonth(const NexusI18n(RegionCode.en), at), 'Jan 2027');
  });

  test('every kind has a name in every locale', () {
    for (final region in RegionCode.values) {
      final i18n = NexusI18n(region);
      final names = {
        for (final kind in EventKind.values) eventKindLabel(i18n, kind),
      };
      expect(names, hasLength(EventKind.values.length), reason: region.value);
      expect(names.any((name) => name.startsWith('events.')), isFalse);
    }
  });
}
