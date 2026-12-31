import '../../domain/item.dart';
import '../../domain/packs/item_extras.dart';
import '../../i18n/nexus_i18n.dart';
import '../operators/operators_common.dart' show unreleasedLabel;
import '../shared/number_format.dart';
import 'item_codex.dart';

/// A row that names an item in a section of another item's page.
class ItemRef {
  const ItemRef(this.itemId, {this.note, this.amount, this.count = 1});

  final String itemId;

  /// Under the name; the tier and category without it. Not the region of an
  /// item that is not out here: the row has a badge for it.
  final String? note;

  /// At the end of the row ("×8").
  final String? amount;

  /// How many items this row stands for: those the game tells apart by
  /// nothing but their id.
  final int count;
}

/// What can tell items of one name apart, each as its parts; the same facts
/// in the same order for every item, empty where it has none.
typedef ItemFacts = List<List<String>> Function(ItemEntry item);

/// The [ItemFacts] of the game's data, the most telling first.
ItemFacts itemFactsOf({
  required NexusI18n i18n,
  required ItemCodex codex,
  required ItemEventIndex events,
  ItemExtras? extras,
}) {
  return (item) {
    final contents = extras?.packs[item.itemId];
    final validDays = extras?.validDays[item.itemId];
    final unreleased = item.unreleasedSource;
    return [
      [
        if (unreleased != null) unreleasedLabel(i18n, unreleased),
      ],
      [
        if (events.eventsOf(item.itemId) case final own when own.isNotEmpty)
          own.map((event) => event.name).join(', '),
      ],
      [
        if (contents != null)
          [
            for (final entry in contents.items)
              '${codex.byId[entry.itemId]?.name ?? entry.itemId} '
                  '×${formatWholeNumber(entry.count)}',
            if (contents.otherCount > 0)
              itemOtherRewards(i18n, contents.otherCount),
          ].join(', '),
      ],
      [
        if (validDays != null)
          '${i18n.t('rd.items.label.valid')} '
              '${i18n.t('rd.items.label.validDays', {'count': validDays})}',
      ],
      _sentences(item.usage),
      _sentences(item.description),
      _sentences(item.obtainApproach),
    ];
  };
}

/// "and 2 other rewards": what a pack holds beyond the item table.
String itemOtherRewards(NexusI18n i18n, int count) => i18n.t(
      count == 1 ? 'rd.items.otherRewardsOne' : 'rd.items.otherRewards',
      {'count': count},
    );

/// Rows for [itemIds] in which items of one name can be told apart: each
/// gets the fact that differs as its note, and those without a difference
/// share a row.
///
/// [versionOf] is the item whose page this is when [itemIds] are its other
/// versions: the notes then also tell them from it.
List<ItemRef> itemRefs(
  List<String> itemIds, {
  required ItemCodex codex,
  required ItemFacts factsOf,
  ItemEntry? versionOf,
}) {
  final byName = <String, List<String>>{};
  for (final itemId in itemIds) {
    // The page shows the id of an item the region does not have.
    (byName[codex.byId[itemId]?.name ?? itemId] ??= []).add(itemId);
  }
  return [
    for (final MapEntry(key: name, value: ids) in byName.entries)
      if (versionOf == null && ids.length == 1)
        ItemRef(ids.single)
      else
        ..._variants(
          [
            for (final id in ids)
              if (codex.byId[id] case final item?) item,
          ],
          factsOf,
          besides: versionOf?.name == name ? versionOf : null,
        ),
  ];
}

List<ItemRef> _variants(
  List<ItemEntry> items,
  ItemFacts factsOf, {
  ItemEntry? besides,
}) {
  final rows = <String, _Variant>{};
  for (final item in items) {
    final facts = factsOf(item);
    (rows[_keyOf(facts)] ??= _Variant(item, facts)).count += 1;
  }
  final all = {
    for (final row in rows.values) _keyOf(row.facts): row.facts,
    if (besides != null) _keyOf(factsOf(besides)): factsOf(besides),
  }.values.toList();
  final told = _tellingFacts(all);
  // Names are never cut, the game's texts can be.
  final start = told.every((place) => place >= _textsPlace)
      ? _sharedStart([for (final facts in all) _noteOf(facts, told, all)])
      : 0;
  return [
    for (final row in rows.values)
      ItemRef(
        row.item.itemId,
        note: switch (_noteOf(row.facts, told, all)) {
          // Nothing tells it apart: where it is from.
          '' => _origin(row),
          final note when start > 0 => '…${note.substring(start)}',
          final note => note,
        },
        count: row.count,
      ),
  ];
}

class _Variant {
  _Variant(this.item, this.facts);

  final ItemEntry item;
  final List<List<String>> facts;
  int count = 0;
}

/// The places of the facts that tell [variants] apart: the first that does
/// it alone, or as many as it takes.
List<int> _tellingFacts(List<List<List<String>>> variants) {
  if (variants.length < 2) {
    return const [];
  }
  int kinds(List<int> places) => {
        for (final facts in variants)
          _keyOf([for (final place in places) facts[place]]),
      }.length;
  final places = [for (var i = 0; i < variants.first.length; i++) i];
  for (final place in places) {
    if (kinds([place]) == variants.length) {
      return [place];
    }
  }
  final chosen = <int>[];
  for (final place in places) {
    if (kinds([...chosen, place]) > kinds(chosen)) {
      chosen.add(place);
    }
  }
  return chosen;
}

/// The [places] of [facts] without the sentences every one of [all] has.
String _noteOf(
  List<List<String>> facts,
  List<int> places,
  List<List<List<String>>> all,
) =>
    [
      for (final place in places)
        if (place != _regionPlace)
          [
            for (final part in facts[place])
              if (!all.every((other) => other[place].contains(part))) part,
          ].join(' '),
    ].where((part) => part.isNotEmpty).join(' · ');

String? _origin(_Variant row) {
  final origin =
      row.facts[_eventsPlace].firstOrNull ?? row.item.obtainApproach.trim();
  return origin.isEmpty ? null : origin;
}

/// How much of the [notes] to leave out because all start alike. A row has
/// two lines, and the difference can stand at the end of a long sentence.
int _sharedStart(List<String> notes) {
  final texts = [
    for (final note in notes)
      if (note.isNotEmpty) note,
  ];
  if (texts.length < 2) {
    return 0;
  }
  var length = 0;
  while (texts.every(
    (text) =>
        length < text.length &&
        text.codeUnitAt(length) == texts.first.codeUnitAt(length),
  )) {
    length++;
  }
  if (length < _longStart) {
    return 0;
  }
  // From the start of a word where the language has spaces.
  final space = texts.first.lastIndexOf(' ', length - 1);
  return space < 0 ? length : space + 1;
}

/// A shared start shorter than this stays: it fits a line.
const _longStart = 24;

/// Where [itemFactsOf] has the region an unreleased item comes from.
const _regionPlace = 0;

/// Where [itemFactsOf] has the names of the events.
const _eventsPlace = 1;

/// From where on it has the game's texts.
const _textsPlace = 4;

String _keyOf(List<List<String>> facts) =>
    [for (final parts in facts) parts.join('\n')].join('\u0000');

final _sentenceEnd = RegExp(r'(?<=[。！？\n])|(?<=[.!?])\s+');

List<String> _sentences(String text) => [
      for (final sentence in text.trim().split(_sentenceEnd))
        if (sentence.trim().isNotEmpty) sentence.trim(),
    ];
