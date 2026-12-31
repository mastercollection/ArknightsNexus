import '../../../../domain/packs/rogue_mechanics.dart';
import '../../../../raw_models/raw_helpers.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_theme.dart';

typedef RogueRow = Map<String, Object?>;

/// Reads the parts of a theme that are its own. They are read row by row and
/// not into raw models: each has a shape no other theme uses, and one
/// normalizer reads it.
extension RogueRows on RogueTheme {
  /// The part at [path] of `modules.<theme>`.
  Object? module(String part, String table) => rawMap(raw.modules[part])[table];

  /// The item of [id] if it has a name.
  RawRogueItem? named(String id) => switch (raw.items[id]) {
        final item? when item.name.trim().isNotEmpty => item,
        _ => null,
      };
}

/// The rows of [value], which is a list or a map by id.
List<RogueRow> rogueRows(Object? value) => value is List
    ? rawListOf(value, (row) => row)
    : [for (final row in rawMap(value).values) rawMap(row)];

/// [rows] by the value of [key], in the order it first comes up.
Map<String, List<RogueRow>> rogueRowsBy(List<RogueRow> rows, String key) {
  final groups = <String, List<RogueRow>>{};
  for (final row in rows) {
    (groups[rogueString(row, key)] ??= []).add(row);
  }
  return groups;
}

/// What an item is and does, for the kinds that have nothing else.
RogueMechanic rogueItemEntry(
  RawRogueItem item, {
  String group = '',
  Map<String, String> facts = const {},
}) =>
    RogueMechanic(
      id: item.id,
      name: rogueName(item.name),
      group: group,
      effect: item.usage,
      text: item.description,
      facts: facts,
    );

/// [name] without markup: some names end in an empty colour tag.
String rogueName(String name) => name.replaceAll(_colorTag, '').trim();

final _colorTag = RegExp('</?color[^>]*>');

/// What comes in steps: one entry per value of [by], and a step per level.
/// The steps mostly share their flavour text, which then is the entry's.
List<RogueMechanic> rogueSteppedEntries(
  List<RogueRow> rows, {
  required String by,
}) =>
    [
      for (final MapEntry(key: id, value: steps)
          in rogueRowsBy(rows, by).entries)
        RogueMechanic(
          id: id,
          name: rogueName(rogueString(steps.first, 'name')),
          text: rogueString(steps.first, 'desc'),
          levels: [
            // Several rows of one level are the ways it can turn out.
            for (final MapEntry(key: level, value: ways)
                in rogueRowsBy(steps, 'levelName').entries)
              RogueMechanicLevel(
                label: level,
                effect: {
                  for (final way in ways) rogueString(way, 'functionDesc'),
                }.join('\n'),
                text: switch (rogueString(ways.first, 'desc')) {
                  final text when text != rogueString(steps.first, 'desc') =>
                    text,
                  _ => '',
                },
              ),
          ],
        ),
    ];

/// The rows that have an `outerName`: variations, rejections and the like.
List<RogueMechanic> rogueVariationEntries(
  Object? table, {
  bool byArea = false,
}) =>
    [
      for (final row in rogueRows(table))
        RogueMechanic(
          id: rogueString(row, 'id'),
          name: rogueName(
            [
              rogueString(row, 'innerName'),
              rogueString(row, 'outerName'),
              rogueString(row, 'name'),
            ].firstWhere((name) => name.isNotEmpty, orElse: () => ''),
          ),
          group: switch (rogueString(row, 'type')) {
            final area when byArea && area.isNotEmpty => '@area.$area',
            _ => '',
          },
          effect: rogueString(row, 'functionDesc'),
          text: rogueString(row, 'desc'),
        ),
    ];

/// A section, unless the theme has nothing for it.
List<RogueMechanicSection> rogueSection(
  String id,
  Iterable<RogueMechanic> entries, {
  String text = '',
}) {
  final shown = [
    for (final entry in entries)
      if (entry.effect.isNotEmpty ||
          entry.text.isNotEmpty ||
          entry.levels.isNotEmpty)
        entry,
  ];
  return [
    if (shown.isNotEmpty)
      RogueMechanicSection(id: id, entries: shown, text: text),
  ];
}

/// [rows] without those that say the same as one before.
List<T> rogueDistinct<T>(Iterable<T> rows, Object Function(T row) key) {
  final seen = <Object>{};
  return [
    for (final row in rows)
      if (seen.add(key(row))) row,
  ];
}
