import 'raw_helpers.dart';

/// What the gacha pack reads of `checkin_table.json`.
class RawGachaCheckinTable {
  const RawGachaCheckinTable({this.months = const [], this.cards = const []});

  /// `groups`: the sign-in list of every month.
  final List<RawGachaCheckin> months;

  /// `monthlySubItem`: what the monthly card gives a day, by period.
  final List<RawGachaCheckin> cards;

  factory RawGachaCheckinTable.fromJson(Map<String, Object?> json) {
    return RawGachaCheckinTable(
      months: rawMapOf(
        json['groups'],
        (entry) => RawGachaCheckin(
          startTime: rawInt(entry, 'signStartTime'),
          items: _counts(entry['items'], 'itemId'),
        ),
      ).values.toList(),
      cards: [
        for (final periods in rawMap(json['monthlySubItem']).values)
          ...rawListOf(
            periods,
            (entry) => RawGachaCheckin(
              startTime: rawInt(entry, 'startTime'),
              items: _counts(entry['items'], 'id'),
            ),
          ),
      ],
    );
  }

  static Map<String, int> _counts(Object? items, String idKey) {
    final counts = <String, int>{};
    for (final entry in rawListOf(items, (entry) => entry)) {
      final id = rawString(entry, idKey);
      counts[id] = (counts[id] ?? 0) + rawInt(entry, 'count');
    }
    return counts;
  }
}

/// Rewards from [startTime] (seconds since 1970) on.
class RawGachaCheckin {
  const RawGachaCheckin({required this.startTime, this.items = const {}});

  final int startTime;

  /// Item id to its number over the whole list.
  final Map<String, int> items;
}
