import '../services/normalizers/game_text.dart';
import 'raw_helpers.dart';

/// One row of a section of `sandbox_perm_table.json`. The season has some
/// forty kinds of rows of a few fields each, so they are read by name here
/// instead of having a class each; a missing or odd field reads as empty.
/// Texts have their real line breaks and no space around them.
extension type RawSandRow(Map<String, Object?> json) {
  String text(String key) => gameText(rawString(json, key)).trim();

  int number(String key, {int orElse = 0}) =>
      rawInt(json, key, defaultValue: orElse);

  bool flag(String key) => json[key] == true;

  List<String> strings(String key) => rawStringList(json[key]);

  List<int> numbers(String key) => switch (json[key]) {
        final List<Object?> values => [
            for (final value in values)
              if (value is num) value.toInt(),
          ],
        _ => const [],
      };

  RawSandRow row(String key) => RawSandRow(rawMap(json[key]));

  /// The rows of a list, or of a map in its order.
  List<RawSandRow> rows(String key) => _rowsOf(json[key]);

  /// The rows of a map by its keys.
  Map<String, RawSandRow> rowsById(String key) => {
        for (final MapEntry(:key, :value) in rawMap(json[key]).entries)
          key: RawSandRow(rawMap(value)),
      };

  /// A map of item ids to numbers.
  Map<String, int> amounts(String key) {
    final map = rawMap(json[key]);
    return {for (final id in map.keys) id: rawInt(map, id)};
  }

  /// What the game's rules say an effect does, in the season's row: the table
  /// has it apart from its owner. Empty for an id without one.
  String effectText(String id) => id.isEmpty
      ? ''
      : RawSandRow(rawMap(rawMap(json['runeDatas'])[id])).text('description');

  /// A map of texts.
  Map<String, String> texts(String key) => {
        for (final MapEntry(:key, :value) in rawMap(json[key]).entries)
          if (value != null) key: gameText('$value').trim(),
      };
}

/// `sandbox_perm_table.json`: the seasons of Reclamation Algorithm. What the
/// guide to Tales Within the Sand reads of it.
class RawSandTable {
  const RawSandTable({required this.items, required this.season});

  /// The template Tales Within the Sand is stored under, and its id there.
  static const template = 'SANDBOX_V2';
  static const topicId = 'sandbox_1';

  /// The items of the season; the table keeps those of all seasons together.
  final List<RawSandRow> items;

  /// The season's own sections; null when the table lacks it.
  final RawSandRow? season;

  factory RawSandTable.fromJson(Map<String, Object?> json) {
    final detail = rawMap(rawMap(rawMap(json['detail'])[template])[topicId]);
    return RawSandTable(
      items: [
        for (final row in _rowsOf(json['itemData']))
          if (row.text('itemId').startsWith('${topicId}_')) row,
      ],
      season: detail.isEmpty ? null : RawSandRow(detail),
    );
  }
}

List<RawSandRow> _rowsOf(Object? value) => [
      for (final entry in switch (value) {
        final Map<Object?, Object?> map => map.values,
        final List<Object?> list => list,
        _ => const <Object?>[],
      })
        RawSandRow(rawMap(entry)),
    ];
