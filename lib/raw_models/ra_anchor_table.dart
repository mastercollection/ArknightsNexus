import 'raw_helpers.dart';

/// `sandbox_perm_table.json` as far as Relaunch Anchor reads it: the block of
/// the season, which only some regions have, and the season's items, which
/// every region has.
class RawRaAnchorTable {
  const RawRaAnchorTable({required this.items, required this.block});

  /// The items of all seasons, by id.
  final Map<String, RawRaAnchorRow> items;

  /// Null where the table has no block for the season.
  final RawRaAnchorBlock? block;

  factory RawRaAnchorTable.fromJson(Map<String, Object?> json) {
    final block = rawMap(
      rawMap(rawMap(json['detail'])['SANDBOX_V3'])['sandbox_2'],
    );
    return RawRaAnchorTable(
      items: rawMapOf(json['itemData'], RawRaAnchorRow.new),
      block: block.isEmpty ? null : RawRaAnchorBlock(block),
    );
  }
}

/// The season's block: some fifty tables of its own, half of which the guide
/// reads. They are read by name and field instead of each through a class:
/// their rows are flat, and all share the same gaps (an empty list written as
/// `{}`, nulls, tables that are a list in one place and a map in another).
class RawRaAnchorBlock {
  const RawRaAnchorBlock(this._json);

  final Map<String, Object?> _json;

  /// The table [name] by id, in its order; empty when it is missing.
  Map<String, RawRaAnchorRow> table(String name) =>
      rawMapOf(_json[name], RawRaAnchorRow.new);

  /// The table [name] of rows without ids.
  List<RawRaAnchorRow> rows(String name) =>
      rawListOf(_json[name], RawRaAnchorRow.new);

  /// The table [name] whose entries are lists of rows.
  Map<String, List<RawRaAnchorRow>> rowsById(String name) => {
        for (final MapEntry(:key, :value) in rawMap(_json[name]).entries)
          key: rawListOf(value, RawRaAnchorRow.new),
      };

  /// The table [name] whose entries are lists of ids.
  Map<String, List<String>> idsById(String name) => {
        for (final MapEntry(:key, :value) in rawMap(_json[name]).entries)
          key: rawStringList(value),
      };

  /// The object [name].
  RawRaAnchorRow row(String name) => RawRaAnchorRow(rawMap(_json[name]));
}

/// One row; a missing or odd field reads as empty.
class RawRaAnchorRow {
  const RawRaAnchorRow(this._json);

  final Map<String, Object?> _json;

  /// Empty for null, too.
  String string(String key) => rawString(_json, key);

  /// Null when it is empty.
  String? id(String key) {
    final value = string(key);
    return value.isEmpty ? null : value;
  }

  int integer(String key) => rawInt(_json, key);

  double decimal(String key) => rawDouble(_json, key);

  bool flag(String key) => _json[key] == true;

  List<String> strings(String key) => rawStringList(_json[key]);

  List<int> integers(String key) => [
        for (final value in _list(key))
          if (value is num) value.toInt(),
      ];

  /// The object under [key], empty when there is none.
  RawRaAnchorRow row(String key) => RawRaAnchorRow(rawMap(_json[key]));

  List<RawRaAnchorRow> rows(String key) =>
      rawListOf(_json[key], RawRaAnchorRow.new);

  /// The rows under the keys of the object [key], in their order.
  Map<String, RawRaAnchorRow> table(String key) =>
      rawMapOf(_json[key], RawRaAnchorRow.new);

  /// The lists of rows under the keys of the object [key].
  List<List<RawRaAnchorRow>> rowLists(String key) => [
        for (final value in rawMap(_json[key]).values)
          rawListOf(value, RawRaAnchorRow.new),
      ];

  /// The numbers under the keys of the object [key]: item ids and how many.
  Map<String, num> numbers(String key) => {
        for (final MapEntry(:key, :value) in rawMap(_json[key]).entries)
          if (value is num) key: value,
      };

  List<Object?> _list(String key) =>
      _json[key] is List ? _json[key]! as List<Object?> : const [];
}
