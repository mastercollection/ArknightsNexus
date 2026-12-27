/// The data of the `crisis_history` pack: the seasons of the Contingency
/// Contract with their maps and medals. Texts are plain, times epoch seconds.
///
/// No table has the contracts of a season, what they scored, or a name for a
/// map; the maps themselves are known only from the medals that ask for a
/// result on them.
library;

final class CrisisHistoryData {
  const CrisisHistoryData({this.seasons = const [], this.ratings = const []});

  /// Newest first.
  final List<ContractSeason> seasons;

  /// The ratings of the [ContractSeriesKind.scored] seasons, the lowest
  /// first.
  final List<ContractRating> ratings;

  ContractSeason? season(String id) =>
      seasons.where((season) => season.id == id).firstOrNull;

  /// The season [map] comes back from: the first one that has it as a map of
  /// its own. Null for a map that does not come back, and for one that no
  /// season has as its own (`level_crisis_v2_01-04_b`).
  ContractSeason? originOf(ContractMap map) => !map.returns
      ? null
      : seasons
          .where(
            (season) => season.maps.any(
              (own) => !own.returns && own.fileName == map.fileName,
            ),
          )
          .lastOrNull;

  factory CrisisHistoryData.fromJson(Map<String, Object?> json) =>
      CrisisHistoryData(
        seasons: _list(json['seasons'], ContractSeason.fromJson),
        ratings: _list(json['ratings'], ContractRating.fromJson),
      );

  Map<String, Object?> toJson() => {
        'seasons': [for (final season in seasons) season.toJson()],
        if (ratings.isNotEmpty)
          'ratings': [for (final rating in ratings) rating.toJson()],
      };
}

/// The two forms the mode has had.
enum ContractSeriesKind {
  /// Seasons #0 to #12: contracts add up to a risk level.
  risk,

  /// The seasons that count anew from #1: the result is a score.
  scored;

  static ContractSeriesKind parse(Object? name) =>
      values.where((kind) => kind.name == name).firstOrNull ?? risk;
}

final class ContractSeason {
  const ContractSeason({
    required this.id,
    required this.kind,
    required this.number,
    required this.name,
    this.start = 0,
    this.end = 0,
    this.maps = const [],
    this.medals = const [],
  });

  /// `rune_season_1_1`, `crisis_v2_season_1_1`.
  final String id;
  final ContractSeriesKind kind;

  /// Counted within its [kind].
  final int number;
  final String name;

  /// In the pack's region; the regions differ.
  final int start;

  /// Its last second.
  final int end;

  /// The main one first. Empty for a season without medals (#0).
  final List<ContractMap> maps;

  /// In the game's order, each advanced one after the medal it betters.
  final List<ContractMedal> medals;

  /// `#5`, as the game writes it.
  String get code => '#$number';

  ContractMap? map(String id) => maps.where((map) => map.id == id).firstOrNull;

  factory ContractSeason.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return ContractSeason(
      id: map['id']! as String,
      kind: ContractSeriesKind.parse(map['kind']),
      number: map['n'] as int? ?? 0,
      name: map['name'] as String? ?? '',
      start: map['start'] as int? ?? 0,
      end: map['end'] as int? ?? 0,
      maps: _list(map['maps'], ContractMap.fromJson),
      medals: _list(map['medals'], ContractMedal.fromJson),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'n': number,
        'name': name,
        if (start != 0) 'start': start,
        if (end != 0) 'end': end,
        if (maps.isNotEmpty) 'maps': [for (final map in maps) map.toJson()],
        if (medals.isNotEmpty) 'medals': [for (final m in medals) m.toJson()],
      };
}

final class ContractMap {
  const ContractMap({required this.id, this.isMain = false});

  /// The map a medal names as [name]: `level_rune_14-01`,
  /// `level_crisis_v2_05-01`, or without `level_`, as the later seasons also
  /// write it.
  factory ContractMap.named(String name, {bool isMain = false}) => ContractMap(
        id: name.startsWith(_filePrefix) ? name : '$_filePrefix$name',
        isMain: isMain,
      );

  /// With the `_b` of a map that comes back.
  final String id;

  /// Open for the whole season; the others took turns.
  final bool isMain;

  static const _filePrefix = 'level_';
  static const _laterPrefix = 'level_crisis_v2_';
  static const _returnSuffix = '_b';

  static final _code = RegExp(r'\d+-\d+');

  /// Whether the season brings an earlier map back.
  bool get returns => id.endsWith(_returnSuffix);

  /// The level file. No region has one, or a picture, with the ending `_b`.
  String get fileName =>
      returns ? id.substring(0, id.length - _returnSuffix.length) : id;

  /// Which kind of seasons it was made for.
  ContractSeriesKind get kind =>
      _isLater ? ContractSeriesKind.scored : ContractSeriesKind.risk;

  bool get _isLater => id.startsWith(_laterPrefix);

  /// Upstream level id, as the tables write such ids.
  String get levelId =>
      _isLater ? 'Obt/Crisis/V2/$fileName' : 'Obt/Rune/$fileName';

  /// `05-01`: all there is to call it by.
  String get code => _code.firstMatch(id)?[0] ?? id;

  /// The map's picture. Those of the later seasons are stored without
  /// `level_`.
  String get previewId =>
      _isLater ? fileName.substring(_filePrefix.length) : fileName;

  factory ContractMap.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return ContractMap(id: map['id']! as String, isMain: map['main'] == true);
  }

  Map<String, Object?> toJson() => {'id': id, if (isMain) 'main': true};
}

final class ContractMedal {
  const ContractMedal({
    required this.id,
    required this.name,
    this.obtain = '',
    this.description = '',
    this.riskLevel,
    this.needs = 0,
    this.advanced = false,
  });

  final String id;
  final String name;

  /// The game's words on how to get it; empty for the medal that comes with
  /// the others.
  final String obtain;
  final String description;

  /// The risk level it asks for on a map, which [obtain] may only give as a
  /// rating. Only in seasons of [ContractSeriesKind.risk].
  final int? riskLevel;

  /// How many medals have to be there first.
  final int needs;

  /// The better version of the medal before it, whose name it has.
  final bool advanced;

  factory ContractMedal.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return ContractMedal(
      id: map['id']! as String,
      name: map['name'] as String? ?? '',
      obtain: map['obtain'] as String? ?? '',
      description: map['desc'] as String? ?? '',
      riskLevel: map['risk'] as int?,
      needs: map['needs'] as int? ?? 0,
      advanced: map['advanced'] == true,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (description.isNotEmpty) 'desc': description,
        if (riskLevel != null) 'risk': riskLevel,
        if (needs != 0) 'needs': needs,
        if (advanced) 'advanced': true,
      };
}

/// A rating and the score it starts at.
final class ContractRating {
  const ContractRating({required this.name, required this.from});

  /// `D` to `SSS`.
  final String name;

  /// Below zero for the lowest, which is what a negative score gives.
  final int from;

  factory ContractRating.fromJson(Object? json) {
    final map = json! as Map<String, Object?>;
    return ContractRating(
      name: map['name']! as String,
      from: map['from']! as int,
    );
  }

  Map<String, Object?> toJson() => {'name': name, 'from': from};
}

List<T> _list<T>(Object? json, T Function(Object? entry) read) =>
    json is List ? [for (final entry in json) read(entry)] : const [];
