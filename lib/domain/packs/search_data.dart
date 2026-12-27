/// The data of the `search_index` pack: of each tool with its own packs, what
/// the search of the app finds in it and says about it.
///
/// Each list is made from the tool's full data (`SearchMedals.of` and the
/// like), by the site generator for the pack and by the app where the pack is
/// not there, so both ways find the same. What is a word of the app (a kind,
/// a label) is left as data; the app puts it into the reader's language.
///
/// The rows are written as JSON lists without the nulls at their end: with
/// seven thousand of them the names of the fields would be half the file.
library;

import 'autochess.dart';
import 'crisis.dart';
import 'crisis_history.dart';
import 'gallery.dart';
import 'medals.dart';
import 'ra_anchor.dart';
import 'ra_sand.dart';
import 'rogue.dart';
import 'rogue_guide.dart';
import 'tower.dart';

/// What is found in the tools of one region. A null part is not in the pack
/// because its data could not be made: the app then asks the tool's own pack.
final class SearchData {
  const SearchData({
    this.rogue,
    this.medals,
    this.anchor,
    this.sand,
    this.autochess,
    this.gallery,
    this.matrix,
    this.contracts,
    this.towers,
  });

  /// The newest theme first.
  final List<SearchTheme>? rogue;
  final SearchMedals? medals;
  final SearchRaAnchor? anchor;
  final SearchRaSand? sand;
  final List<SearchAutochessSeason>? autochess;

  /// In the gallery's order.
  final List<SearchGalleryStory>? gallery;

  /// The seasons of the Holographic Combat Matrix.
  final List<SearchMatrixSeason>? matrix;

  /// The seasons of the Contingency Contract.
  final List<SearchContractSeason>? contracts;

  /// In the table's order.
  final List<SearchTower>? towers;

  bool get isEmpty =>
      rogue == null &&
      medals == null &&
      anchor == null &&
      sand == null &&
      autochess == null &&
      gallery == null &&
      matrix == null &&
      contracts == null &&
      towers == null;

  factory SearchData.fromJson(Map<String, Object?> json) => SearchData(
        rogue: _optRows(json['rogue'], SearchTheme._fromRow),
        medals: switch (json['medals']) {
          final Map map => SearchMedals._fromJson(map),
          _ => null,
        },
        anchor: switch (json['anchor']) {
          final Map map => SearchRaAnchor._fromJson(map),
          _ => null,
        },
        sand: switch (json['sand']) {
          final Map map => SearchRaSand._fromJson(map),
          _ => null,
        },
        autochess: _optRows(json['autochess'], SearchAutochessSeason._fromRow),
        gallery: _optRows(json['gallery'], SearchGalleryStory._fromRow),
        matrix: _optRows(json['matrix'], SearchMatrixSeason._fromRow),
        contracts: _optRows(json['contracts'], SearchContractSeason._fromRow),
        towers: _optRows(json['towers'], SearchTower._fromRow),
      );

  Map<String, Object?> toJson() => {
        if (rogue case final rogue?)
          'rogue': [for (final theme in rogue) theme._toRow()],
        if (medals case final medals?) 'medals': medals._toJson(),
        if (anchor case final anchor?) 'anchor': anchor._toJson(),
        if (sand case final sand?) 'sand': sand._toJson(),
        if (autochess case final autochess?)
          'autochess': [for (final season in autochess) season._toRow()],
        if (gallery case final gallery?)
          'gallery': [for (final story in gallery) story._toRow()],
        if (matrix case final matrix?)
          'matrix': [for (final season in matrix) season._toRow()],
        if (contracts case final contracts?)
          'contracts': [for (final season in contracts) season._toRow()],
        if (towers case final towers?)
          'towers': [for (final tower in towers) tower._toRow()],
      };
}

/// An entry found by its name alone.
final class SearchName {
  const SearchName(this.id, this.name, {this.unreleasedSource});

  final String id;
  final String name;

  /// The region ahead the entry was taken from; null for one the region has.
  final String? unreleasedSource;

  factory SearchName._fromRow(List<Object?> row) => SearchName(
        _text(row, 0),
        _text(row, 1),
        unreleasedSource: _optText(row, 2),
      );

  List<Object?> _toRow() => _row([id, name, unreleasedSource]);
}

/// A theme of Integrated Strategies.
final class SearchTheme {
  const SearchTheme({
    required this.id,
    required this.name,
    this.operations = const [],
    this.relics = const [],
  });

  /// [guide] is null while the theme's guide could not be loaded: the theme
  /// itself is still found.
  factory SearchTheme.of(RogueTopic topic, RogueGuide? guide) => SearchTheme(
        id: topic.id,
        name: topic.name,
        operations: [
          for (final operation in guide?.operations ?? const <RogueOperation>[])
            SearchName(
              operation.id,
              operation.name,
              unreleasedSource: operation.unreleasedSource,
            ),
        ],
        relics: [
          for (final relic in guide?.relics ?? const <RogueRelic>[])
            SearchName(
              relic.id,
              relic.name,
              unreleasedSource: relic.unreleasedSource,
            ),
        ],
      );

  final String id;
  final String name;
  final List<SearchName> operations;
  final List<SearchName> relics;

  factory SearchTheme._fromRow(List<Object?> row) => SearchTheme(
        id: _text(row, 0),
        name: _text(row, 1),
        operations: _rows(row[2], SearchName._fromRow),
        relics: _rows(row[3], SearchName._fromRow),
      );

  List<Object?> _toRow() => [
        id,
        name,
        [for (final operation in operations) operation._toRow()],
        [for (final relic in relics) relic._toRow()],
      ];
}

/// The sets and the medals of the codex.
final class SearchMedals {
  const SearchMedals({this.sets = const [], this.medals = const []});

  factory SearchMedals.of(MedalsData data) => SearchMedals(
        sets: [
          for (final set in data.sets)
            SearchMedalSet(
              id: set.id,
              name: set.name,
              count: set.medalIds.length,
              unreleasedSource: set.unreleasedSource,
            ),
        ],
        medals: [
          for (final medal in data.medals)
            if (data.set(medal.setId)?.name case final setName)
              SearchMedal(
                id: medal.id,
                name: medal.name,
                setName: setName,
                typeName:
                    setName == null ? data.type(medal.typeId)?.name : null,
                isAdvanced: medal.isAdvanced,
                isHidden: medal.isHidden,
                unreleasedSource: medal.unreleasedSource,
              ),
        ],
      );

  final List<SearchMedalSet> sets;
  final List<SearchMedal> medals;

  factory SearchMedals._fromJson(Map<Object?, Object?> json) => SearchMedals(
        sets: _rows(json['sets'], SearchMedalSet._fromRow),
        medals: _rows(json['medals'], SearchMedal._fromRow),
      );

  Map<String, Object?> _toJson() => {
        'sets': [for (final set in sets) set._toRow()],
        'medals': [for (final medal in medals) medal._toRow()],
      };
}

final class SearchMedalSet {
  const SearchMedalSet({
    required this.id,
    required this.name,
    required this.count,
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// How many medals it has.
  final int count;
  final String? unreleasedSource;

  factory SearchMedalSet._fromRow(List<Object?> row) => SearchMedalSet(
        id: _text(row, 0),
        name: _text(row, 1),
        count: _number(row, 2),
        unreleasedSource: _optText(row, 3),
      );

  List<Object?> _toRow() => _row([id, name, count, unreleasedSource]);
}

final class SearchMedal {
  const SearchMedal({
    required this.id,
    required this.name,
    this.setName,
    this.typeName,
    this.isAdvanced = false,
    this.isHidden = false,
    this.unreleasedSource,
  });

  final String id;
  final String name;

  /// The medal is found by it too.
  final String? setName;

  /// The page of the book, for a medal of no set.
  final String? typeName;
  final bool isAdvanced;

  /// Held back until the user uncovers it.
  final bool isHidden;
  final String? unreleasedSource;

  factory SearchMedal._fromRow(List<Object?> row) => SearchMedal(
        id: _text(row, 0),
        name: _text(row, 1),
        setName: _optText(row, 2),
        typeName: _optText(row, 3),
        isAdvanced: _flag(row, 4),
        isHidden: _flag(row, 5),
        unreleasedSource: _optText(row, 6),
      );

  List<Object?> _toRow() => _row([
        id,
        name,
        setName,
        typeName,
        isAdvanced ? 1 : null,
        isHidden ? 1 : null,
        unreleasedSource,
      ]);
}

/// The season "Relaunch Anchor" of Reclamation Algorithm.
final class SearchRaAnchor {
  const SearchRaAnchor({
    required this.textRegion,
    this.items = const [],
    this.events = const [],
    this.enemyStages = const {},
  });

  /// The levels of a base building that share a name are one item, the first
  /// of them: its page leads to the others. The scenes of one title are one
  /// event.
  factory SearchRaAnchor.of(
    RaAnchorGuide guide, {
    Map<String, List<String>> enemyStages = const {},
  }) {
    final itemNames = {for (final item in guide.items) item.id: item.name};
    final repeated = <String>{};
    for (final chain in RaAnchorBuildings(guide.baseBuildings).chains) {
      final names = <String>{};
      for (final building in chain) {
        if (!names.add(itemNames[building.itemId] ?? building.itemId)) {
          repeated.add(building.itemId);
        }
      }
    }
    return SearchRaAnchor(
      textRegion: guide.textRegion,
      items: [
        for (final item in guide.items)
          if (!repeated.contains(item.id))
            SearchRaAnchorItem(
              id: item.id,
              name: item.name,
              type: item.type,
              trapId: item.trapId,
            ),
      ],
      events: [
        for (final MapEntry(key: title, value: scenes)
            in guide.scenesByTitle().entries)
          SearchName(scenes.first.id, title),
      ],
      enemyStages: enemyStages,
    );
  }

  /// `RegionCode.value` of the language of the [events].
  final String textRegion;
  final List<SearchRaAnchorItem> items;

  /// By the title, each with the id of its first scene.
  final List<SearchName> events;

  /// The enemies by id, each with the codes of its stages. Their names are in
  /// the region's snapshot.
  final Map<String, List<String>> enemyStages;

  /// [enemyStages] of [stages] with the ids of the enemies of each.
  static Map<String, List<String>> enemyStagesOf(
    Iterable<(RaAnchorStage, Iterable<String>)> stages,
  ) {
    final codes = <String, List<String>>{};
    for (final (stage, enemyIds) in stages) {
      for (final enemyId in enemyIds) {
        (codes[enemyId] ??= []).add(stage.code);
      }
    }
    return codes;
  }

  factory SearchRaAnchor._fromJson(Map<Object?, Object?> json) =>
      SearchRaAnchor(
        textRegion: json['textRegion'] as String? ?? '',
        items: _rows(json['items'], SearchRaAnchorItem._fromRow),
        events: _rows(json['events'], SearchName._fromRow),
        enemyStages: {
          for (final MapEntry(key: id, value: codes)
              in (json['enemies'] as Map? ?? const {}).entries)
            id as String: [for (final code in codes as List) code as String],
        },
      );

  Map<String, Object?> _toJson() => {
        'textRegion': textRegion,
        'items': [for (final item in items) item._toRow()],
        'events': [for (final event in events) event._toRow()],
        'enemies': enemyStages,
      };
}

final class SearchRaAnchorItem {
  const SearchRaAnchorItem({
    required this.id,
    required this.name,
    required this.type,
    this.trapId,
  });

  final String id;
  final String name;

  /// [RaAnchorItem.type].
  final String type;

  /// The device whose picture it has.
  final String? trapId;

  factory SearchRaAnchorItem._fromRow(List<Object?> row) => SearchRaAnchorItem(
        id: _text(row, 0),
        name: _text(row, 1),
        type: _text(row, 2),
        trapId: _optText(row, 3),
      );

  List<Object?> _toRow() => _row([id, name, type, trapId]);
}

/// The season "Tales Within the Sand" of Reclamation Algorithm.
final class SearchRaSand {
  const SearchRaSand({
    this.items = const [],
    this.enemyIds = const [],
    this.events = const [],
  });

  /// What a part that is null has is left out; the enemies need both
  /// [catalogue] and [regions].
  factory SearchRaSand.of({
    RaSandCatalogue? catalogue,
    RaSandRegions? regions,
    RaSandEvents? events,
  }) {
    final rare = {
      for (final animal in catalogue?.livestock ?? const <RaSandLivestock>[])
        if (animal.rareItemId.isNotEmpty) animal.rareItemId,
    };
    return SearchRaSand(
      items: [
        for (final item in catalogue?.items ?? const <RaSandItem>[])
          SearchRaSandItem(
            id: item.id,
            name: item.name,
            type: item.type,
            trapId: catalogue?.craft(item.id)?.trapId ?? '',
            isRare: rare.contains(item.id),
          ),
      ],
      enemyIds: catalogue == null || regions == null
          ? const []
          : [...raSandFoeIds(catalogue, regions)],
      events: [
        for (final encounter in events?.encounters ?? const <RaSandEncounter>[])
          SearchRaSandEvent(
            id: encounter.id,
            title: encounter.title,
            typeName: encounter.typeName,
          ),
      ],
    );
  }

  final List<SearchRaSandItem> items;

  /// Their names are in the region's snapshot.
  final List<String> enemyIds;
  final List<SearchRaSandEvent> events;

  factory SearchRaSand._fromJson(Map<Object?, Object?> json) => SearchRaSand(
        items: _rows(json['items'], SearchRaSandItem._fromRow),
        enemyIds: [
          for (final id in json['enemies'] as List? ?? const []) id as String,
        ],
        events: _rows(json['events'], SearchRaSandEvent._fromRow),
      );

  Map<String, Object?> _toJson() => {
        'items': [for (final item in items) item._toRow()],
        'enemies': enemyIds,
        'events': [for (final event in events) event._toRow()],
      };
}

final class SearchRaSandItem {
  const SearchRaSandItem({
    required this.id,
    required this.name,
    required this.type,
    this.trapId = '',
    this.isRare = false,
  });

  final String id;
  final String name;
  final RaSandItemType type;

  /// The device whose picture it has; empty without one.
  final String trapId;

  /// The rare one of two animals, which has the name of the common one.
  final bool isRare;

  factory SearchRaSandItem._fromRow(List<Object?> row) => SearchRaSandItem(
        id: _text(row, 0),
        name: _text(row, 1),
        type: RaSandItemType.values.asNameMap()[_text(row, 2)] ??
            RaSandItemType.other,
        trapId: _text(row, 3),
        isRare: _flag(row, 4),
      );

  List<Object?> _toRow() => _row([
        id,
        name,
        type.name,
        trapId.isEmpty ? null : trapId,
        isRare ? 1 : null,
      ]);
}

final class SearchRaSandEvent {
  const SearchRaSandEvent({
    required this.id,
    required this.title,
    this.typeName = '',
  });

  final String id;
  final String title;

  /// [RaSandEncounter.typeName].
  final String typeName;

  factory SearchRaSandEvent._fromRow(List<Object?> row) => SearchRaSandEvent(
        id: _text(row, 0),
        title: _text(row, 1),
        typeName: _text(row, 2),
      );

  List<Object?> _toRow() =>
      _row([id, title, typeName.isEmpty ? null : typeName]);
}

/// A season of the Stronghold Protocol. Its entries are as unreleased as it
/// is.
final class SearchAutochessSeason {
  const SearchAutochessSeason({
    required this.info,
    this.bonds = const [],
    this.bands = const [],
    this.items = const [],
  });

  factory SearchAutochessSeason.of(AutochessSeason season) =>
      SearchAutochessSeason(
        info: season.info,
        bonds: [
          for (final bond in season.bonds) SearchName(bond.id, bond.name),
        ],
        bands: [
          for (final band in season.bands) SearchName(band.id, band.name),
        ],
        items: [
          for (final item in season.items) SearchName(item.id, item.name),
        ],
      );

  final AutochessSeasonInfo info;
  final List<SearchName> bonds;
  final List<SearchName> bands;
  final List<SearchName> items;

  factory SearchAutochessSeason._fromRow(List<Object?> row) =>
      SearchAutochessSeason(
        info: AutochessSeasonInfo.fromJson((row[0]! as Map).cast()),
        bonds: _rows(row[1], SearchName._fromRow),
        bands: _rows(row[2], SearchName._fromRow),
        items: _rows(row[3], SearchName._fromRow),
      );

  List<Object?> _toRow() => [
        info.toJson(),
        for (final names in [bonds, bands, items])
          [for (final name in names) name._toRow()],
      ];
}

/// A story of the illustration gallery.
final class SearchGalleryStory {
  const SearchGalleryStory({
    required this.id,
    required this.name,
    required this.lineName,
    required this.count,
    this.chapter,
    this.unreleasedSource,
  });

  static List<SearchGalleryStory> listOf(GalleryData data) => [
        for (final line in data.lines)
          for (final group in line.groups)
            SearchGalleryStory(
              id: group.id,
              name: group.name,
              lineName: line.name,
              count: group.illustrations.length,
              chapter: group.chapter,
              unreleasedSource: group.unreleasedSource,
            ),
      ];

  final String id;
  final String name;
  final String lineName;

  /// How many illustrations it has.
  final int count;

  /// Number of the main story's chapter; null for other stories.
  final int? chapter;
  final String? unreleasedSource;

  factory SearchGalleryStory._fromRow(List<Object?> row) => SearchGalleryStory(
        id: _text(row, 0),
        name: _text(row, 1),
        lineName: _text(row, 2),
        count: _number(row, 3),
        chapter: row.elementAtOrNull(4) as int?,
        unreleasedSource: _optText(row, 5),
      );

  List<Object?> _toRow() =>
      _row([id, name, lineName, count, chapter, unreleasedSource]);
}

/// A season of the Holographic Combat Matrix.
final class SearchMatrixSeason {
  const SearchMatrixSeason({
    required this.id,
    required this.number,
    this.start = 0,
    this.source,
    this.unreleased = false,
    this.stageTitles = const [],
  });

  static List<SearchMatrixSeason> listOf(CrisisData data) => [
        for (final season in data.seasons)
          SearchMatrixSeason(
            id: season.id,
            number: season.number,
            start: season.start,
            source: season.source,
            unreleased: season.unreleased,
            stageTitles: [for (final stage in season.stages) stage.title],
          ),
      ];

  final String id;
  final int number;

  /// Epoch seconds; 0 when not known.
  final int start;

  /// [HologramSeason.source] and [HologramSeason.unreleased].
  final String? source;
  final bool unreleased;
  final List<String> stageTitles;

  factory SearchMatrixSeason._fromRow(List<Object?> row) => SearchMatrixSeason(
        id: _text(row, 0),
        number: _number(row, 1),
        start: _number(row, 2),
        stageTitles: [for (final title in row[3]! as List) title as String],
        source: _optText(row, 4),
        unreleased: _flag(row, 5),
      );

  List<Object?> _toRow() =>
      _row([id, number, start, stageTitles, source, unreleased ? 1 : null]);
}

/// A season of the Contingency Contract.
final class SearchContractSeason {
  const SearchContractSeason({
    required this.id,
    required this.name,
    required this.code,
    this.start = 0,
  });

  static List<SearchContractSeason> listOf(CrisisHistoryData data) => [
        for (final season in data.seasons)
          SearchContractSeason(
            id: season.id,
            name: season.name,
            code: season.code,
            start: season.start,
          ),
      ];

  final String id;
  final String name;

  /// [ContractSeason.code].
  final String code;

  /// Epoch seconds; 0 when not known.
  final int start;

  factory SearchContractSeason._fromRow(List<Object?> row) =>
      SearchContractSeason(
        id: _text(row, 0),
        name: _text(row, 1),
        code: _text(row, 2),
        start: _number(row, 3),
      );

  List<Object?> _toRow() => [id, name, code, start];
}

/// An area of Stationary Security Service.
final class SearchTower {
  const SearchTower({
    required this.id,
    required this.name,
    this.bossName,
    this.client = '',
    this.isTraining = false,
    this.unreleasedSource,
  });

  static List<SearchTower> listOf(TowerData data) => [
        for (final tower in data.towers)
          SearchTower(
            id: tower.id,
            name: tower.name,
            bossName: tower.bossName,
            client: tower.client,
            isTraining: tower.isTraining,
            unreleasedSource: tower.unreleasedSource,
          ),
      ];

  final String id;
  final String name;
  final String? bossName;

  /// Who asked for the service; empty when nobody did.
  final String client;
  final bool isTraining;
  final String? unreleasedSource;

  factory SearchTower._fromRow(List<Object?> row) => SearchTower(
        id: _text(row, 0),
        name: _text(row, 1),
        bossName: _optText(row, 2),
        client: _text(row, 3),
        isTraining: _flag(row, 4),
        unreleasedSource: _optText(row, 5),
      );

  List<Object?> _toRow() => _row([
        id,
        name,
        bossName,
        client.isEmpty ? null : client,
        isTraining ? 1 : null,
        unreleasedSource,
      ]);
}

/// [values] without the nulls at their end.
List<Object?> _row(List<Object?> values) =>
    values.sublist(0, values.lastIndexWhere((value) => value != null) + 1);

List<T> _rows<T>(Object? json, T Function(List<Object?> row) parse) => [
      for (final row in json as List? ?? const []) parse((row as List).cast()),
    ];

List<T>? _optRows<T>(Object? json, T Function(List<Object?> row) parse) =>
    json == null ? null : _rows(json, parse);

String? _optText(List<Object?> row, int index) =>
    row.elementAtOrNull(index) as String?;

String _text(List<Object?> row, int index) => _optText(row, index) ?? '';

int _number(List<Object?> row, int index) =>
    (row.elementAtOrNull(index) as num?)?.toInt() ?? 0;

bool _flag(List<Object?> row, int index) => row.elementAtOrNull(index) == 1;
