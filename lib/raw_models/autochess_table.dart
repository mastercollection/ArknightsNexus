import 'raw_helpers.dart';

/// `activity_table.json` as far as the Stronghold Protocol reads it: the data
/// of each season and what all seasons share.
class RawAutochessTable {
  const RawAutochessTable({
    required this.seasons,
    required this.shared,
    required this.activities,
  });

  /// The seasons the table has data of, by activity id. The rounds of a
  /// season that stays are versions of one activity; this is the latest.
  final Map<String, RawAutochessBlock> seasons;

  /// `autoChessData`: names, enemy types and hints.
  final RawAutochessBlock shared;

  /// `basicInfo`: name and dates of every activity, by id.
  final Map<String, RawAutochessRow> activities;

  factory RawAutochessTable.fromJson(Map<String, Object?> json) {
    final activity = rawMap(json['activity']);
    final shared = rawMap(json['autoChessData']);
    final versions = rawMap(shared['versionInfoDict']);
    return RawAutochessTable(
      seasons: {
        for (final MapEntry(:key, :value)
            in rawMap(activity['AUTOCHESS_SEASON']).entries)
          if (rawMap(value).isNotEmpty) key: RawAutochessBlock(rawMap(value)),
        for (final MapEntry(:key, :value)
            in rawMap(activity['AUTOCHESS']).entries)
          if (_latest(rawMap(value), versions) case final block?)
            key: RawAutochessBlock(block),
      },
      shared: RawAutochessBlock(shared),
      activities: rawMapOf(json['basicInfo'], RawAutochessRow.new),
    );
  }

  /// The version of a season that started last, by the dates in [versions].
  static Map<String, Object?>? _latest(
    Map<String, Object?> season,
    Map<String, Object?> versions,
  ) {
    Map<String, Object?>? latest;
    var latestStart = -1;
    for (final MapEntry(:key, :value) in season.entries) {
      final block = rawMap(value);
      final start = rawInt(rawMap(versions[key]), 'startTime');
      if (block.isNotEmpty && start > latestStart) {
        latest = block;
        latestStart = start;
      }
    }
    return latest;
  }
}

/// A block of some thirty small tables, read by name and field: their rows
/// are flat and all share the same gaps (an empty list written as `{}`,
/// nulls, tables that are a list in one season and a map in another).
class RawAutochessBlock {
  const RawAutochessBlock(this._json);

  final Map<String, Object?> _json;

  /// The table [name] by id, in its order; empty when it is missing.
  Map<String, RawAutochessRow> table(String name) =>
      rawMapOf(_json[name], RawAutochessRow.new);

  /// The table [name] of rows without ids.
  List<RawAutochessRow> rows(String name) =>
      rawListOf(_json[name], RawAutochessRow.new);

  /// The table [name] whose entries are lists of rows.
  Map<String, List<RawAutochessRow>> rowsById(String name) => {
        for (final MapEntry(:key, :value) in rawMap(_json[name]).entries)
          key: rawListOf(value, RawAutochessRow.new),
      };

  /// The object [name].
  RawAutochessRow row(String name) => RawAutochessRow(rawMap(_json[name]));
}

/// One row; a missing or odd field reads as empty.
class RawAutochessRow {
  const RawAutochessRow(this._json);

  final Map<String, Object?> _json;

  Iterable<String> get keys => _json.keys;

  /// Empty for null, too.
  String string(String key) => rawString(_json, key);

  /// Null when it is empty.
  String? id(String key) {
    final value = string(key);
    return value.isEmpty ? null : value;
  }

  int integer(String key) => rawInt(_json, key);

  /// Null when it is no number.
  int? optInteger(String key) => optDecimal(key)?.toInt();

  double decimal(String key) => rawDouble(_json, key);

  double? optDecimal(String key) => rawOptDouble(_json, key);

  /// The number of a `PHASE_2`.
  int phase(String key) => rawPhaseValue(_json[key]);

  bool flag(String key) => _json[key] == true;

  List<String> strings(String key) => rawStringList(_json[key]);

  /// The numbers of the list [key], also when it has them as strings.
  List<int> integers(String key) => [
        for (final value in strings(key))
          if (num.tryParse(value) case final number?) number.toInt(),
      ];

  RawAutochessRow row(String key) => RawAutochessRow(rawMap(_json[key]));

  List<RawAutochessRow> rows(String key) =>
      rawListOf(_json[key], RawAutochessRow.new);

  /// The rows under the keys of the object [key], in their order.
  Map<String, RawAutochessRow> table(String key) =>
      rawMapOf(_json[key], RawAutochessRow.new);

  /// The lists of rows under the keys of the object [key].
  Map<String, List<RawAutochessRow>> rowsById(String key) => {
        for (final MapEntry(:key, :value) in rawMap(_json[key]).entries)
          key: rawListOf(value, RawAutochessRow.new),
      };

  /// The numbers under the keys of the object [key].
  Map<String, num> numbers(String key) => {
        for (final MapEntry(:key, :value) in rawMap(_json[key]).entries)
          if (value is num) key: value,
      };
}

/// The names the season's tables do not have themselves, from the other
/// tables of one region.
class RawAutochessNames {
  RawAutochessNames({
    required Map<String, Object?> characters,
    required Map<String, Object?> patches,
    required Map<String, Object?> items,
    required Map<String, Object?> stages,
  })  : _characters = characters,
        _patches = rawMap(patches['patchChars']),
        _items = rawMap(items['items']),
        _stages = rawMap(stages['stages']);

  final Map<String, Object?> _characters;
  final Map<String, Object?> _patches;
  final Map<String, Object?> _items;
  final Map<String, Object?> _stages;

  /// The operator, form of one, or device [id].
  RawAutochessRow? character(String id) =>
      _row(_characters[id] ?? _patches[id]);

  RawAutochessRow? item(String id) => _row(_items[id]);

  RawAutochessRow? stage(String id) => _row(_stages[id]);

  RawAutochessRow? _row(Object? value) {
    final row = rawMap(value);
    return row.isEmpty ? null : RawAutochessRow(row);
  }
}
