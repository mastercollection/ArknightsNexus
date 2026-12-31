import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/medals.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/medal_table.dart';
import '../../../raw_models/medals_activity_table.dart';
import '../../../raw_models/medals_medal_periods.dart';
import '../game_text.dart';

/// The medals of the game; see [MedalsData].
const medalsPack = MedalsPackSpec();

const _medalTable = 'medal_table.json';
const _activityTable = 'activity_table.json';

final class MedalsPackSpec extends PackSpec<MedalsData> {
  const MedalsPackSpec();

  @override
  String get id => 'medals';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_medalTable, _activityTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, MedalsData> normalize(PackInput input) {
    final own = _Book.of(input.tables);
    if (own.table.medals.isEmpty) {
      throw const ParseFailure(
        'medal_table.json has no medals',
        source: _medalTable,
      );
    }
    final merger = _Merger(own);
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      merger.add(_Book.of(source.tables), region.value);
    }
    return {'': merger.data()};
  }

  @override
  Map<String, Object?> encode(MedalsData data) => data.toJson();

  @override
  MedalsData decode(Map<String, Object?> json) => MedalsData.fromJson(json);
}

/// The medal book of one region.
class _Book {
  _Book({required this.table, required this.closures, required this.events});

  factory _Book.of(Map<String, Map<String, Object?>> tables) {
    final medalTable = tables[_medalTable] ?? const {};
    return _Book(
      table: RawMedalTable.fromJson(medalTable),
      closures: rawMedalClosures(medalTable),
      events: rawMedalEvents(tables[_activityTable] ?? const {}),
    );
  }

  final RawMedalTable table;
  final Map<String, List<RawMedalClosure>> closures;
  final List<RawMedalEvent> events;

  late final byId = {for (final medal in table.medals) medal.id: medal};

  /// The pages in the book's order.
  late final types = table.types.entries.toList()
    ..sort((a, b) => a.value.sortId.compareTo(b.value.sortId));

  late final sets = [
    for (final MapEntry(key: typeId, value: type) in types)
      for (final group in type.groups) (typeId: typeId, group: group),
  ];

  /// The advanced medals by the one they better. No set lists them.
  late final _advancedOf = _byOrigin();

  Map<String, List<RawMedal>> _byOrigin() {
    final result = <String, List<RawMedal>>{};
    for (final medal in table.medals) {
      if (_id(medal.originMedalId) case final origin?) {
        (result[origin] ??= []).add(medal);
      }
    }
    return result;
  }

  /// [medalIds] with each advanced medal behind the one it betters.
  List<String> withAdvanced(Iterable<String> medalIds) => {
        for (final id in medalIds) ...[
          id,
          for (final medal in _advancedOf[id] ?? const <RawMedal>[]) medal.id,
        ],
      }.where(byId.containsKey).toList();

  /// Every medal once, page by page in the order of their slots.
  late final List<RawMedal> inOrder = _inOrder();

  List<RawMedal> _inOrder() {
    final places = {
      for (final (index, MapEntry(key: id)) in types.indexed) id: index,
    };
    final sorted = [
      for (final (index, medal) in table.medals.indexed)
        if (!byId.containsKey(_id(medal.originMedalId)))
          (
            place: places[medal.type] ?? places.length,
            index: index,
            medal: medal,
          ),
    ]..sort((a, b) {
        for (final order in [
          a.place.compareTo(b.place),
          a.medal.slotId.compareTo(b.medal.slotId),
        ]) {
          if (order != 0) {
            return order;
          }
        }
        return a.index.compareTo(b.index);
      });
    return [
      for (final id in withAdvanced(sorted.map((entry) => entry.medal.id)))
        byId[id]!,
    ];
  }
}

class _Merger {
  _Merger(this._own) {
    _addTypes(_own, null);
    // The newest sets first: their numbers only grow.
    _addSets(
      _own,
      null,
      [..._own.sets]..sort((a, b) => b.group.sortId.compareTo(a.group.sortId)),
    );
    _addEvents(_own, null);
    _addMedals(_own, null);
  }

  final _Book _own;
  final _types = <String, MedalType>{};
  final _sets = <String, MedalSet>{};
  final _events = <String, MedalEvent>{};
  final _medals = <String, Medal>{};

  /// Set id to event ids, and the same for the medals of no set.
  final _eventsOfSet = <String, List<String>>{};
  final _eventsOfMedal = <String, List<String>>{};

  /// What only [book] has, from the region [source].
  void add(_Book book, String source) {
    for (final (typeId: _, :group) in book.sets) {
      if (_sets[group.id] case final known?) {
        // A medal the region ahead added to a set both have.
        _sets[group.id] = _copy(
          known,
          medalIds: {
            ...known.medalIds,
            ...book.withAdvanced(group.medalIds),
          }.toList(),
        );
      }
    }
    _addSets(
      book,
      source,
      [
        for (final set in book.sets)
          if (!_sets.containsKey(set.group.id)) set,
      ]..sort((a, b) => a.group.sortId.compareTo(b.group.sortId)),
    );
    _addEvents(book, source);
    _addMedals(book, source);
  }

  MedalsData data() => MedalsData(
        types: _types.values.toList(),
        sets: [
          for (final set in _sets.values)
            _copy(set, eventIds: _eventsOfSet[set.id]),
        ],
        events: _events.values.toList(),
        medals: _medals.values.toList(),
      );

  static MedalSet _copy(
    MedalSet set, {
    List<String>? medalIds,
    List<String>? eventIds,
  }) =>
      MedalSet(
        id: set.id,
        typeId: set.typeId,
        name: set.name,
        description: set.description,
        medalIds: medalIds ?? set.medalIds,
        eventIds: eventIds ?? set.eventIds,
        unreleasedSource: set.unreleasedSource,
      );

  void _addTypes(_Book book, String? source) {
    for (final MapEntry(key: id, value: type) in book.types) {
      _types.putIfAbsent(id, () => _type(id, type.name, source));
    }
  }

  static MedalType _type(String id, String name, String? source) {
    final text = _text(name);
    return MedalType(
      id: id,
      name: text.isEmpty ? id : text,
      unreleasedSource: source,
    );
  }

  void _addSets(
    _Book book,
    String? source,
    Iterable<({String typeId, RawMedalGroup group})> sets,
  ) {
    final typeOf = _typeFinder(book, source);
    for (final (:typeId, :group) in sets) {
      final medalIds = book.withAdvanced(group.medalIds);
      final first = medalIds.isEmpty ? null : book.byId[medalIds.first];
      _sets[group.id] = MedalSet(
        id: group.id,
        typeId: source == null || first == null ? typeId : typeOf(first),
        name: _text(group.name),
        description: _text(group.description),
        medalIds: medalIds,
        unreleasedSource: source,
      );
    }
  }

  void _addEvents(_Book book, String? source) {
    final events = [
      for (final event in book.events)
        if (!_events.containsKey(event.id)) event,
    ]..sort((a, b) => b.startTime.compareTo(a.startTime));
    for (final event in events) {
      _events[event.id] = MedalEvent(
        id: event.id,
        name: _text(event.name),
        startTime: event.startTime,
        isRerun: event.isReplicate,
        unreleasedSource: source,
      );
      if (event.groupId case final groupId?) {
        (_eventsOfSet[groupId] ??= []).add(event.id);
      }
      for (final id in book.withAdvanced(event.ungroupedMedalIds)) {
        (_eventsOfMedal[id] ??= []).add(event.id);
      }
    }
  }

  void _addMedals(_Book book, String? source) {
    final setOf = {
      for (final set in _sets.values)
        for (final id in set.medalIds) id: set.id,
    };
    final typeOf = _typeFinder(book, source);
    for (final raw in book.inOrder) {
      if (_medals.containsKey(raw.id)) {
        continue;
      }
      final typeId = source == null ? raw.type : typeOf(raw);
      // A page no list of pages has.
      _types.putIfAbsent(
        typeId,
        () => _type(typeId, book.table.types[typeId]?.name ?? '', source),
      );
      final isStory =
          raw.template == 'CharStoryUnlock' && raw.params.length > 1;
      _medals[raw.id] = Medal(
        id: raw.id,
        name: _text(raw.name),
        typeId: typeId,
        setId: setOf[raw.id],
        rank: _rank(raw.rarity),
        condition: _text(raw.obtain),
        description: _text(raw.description),
        requiredIds: [
          for (final id in raw.preMedalIds)
            if (book.byId.containsKey(id)) id,
        ],
        advancedId: _known(book, raw.advancedMedalId),
        originId: _known(book, raw.originMedalId),
        isHidden: raw.isHidden,
        periods: source == null ? _periods(book.closures[raw.id]) : null,
        eventIds: _eventsOfMedal[raw.id] ?? const [],
        operatorId: isStory ? raw.params[0] : null,
        storySetId: isStory ? raw.params[1] : null,
        unreleasedSource: source,
      );
    }
  }

  static String? _known(_Book book, String? id) =>
      book.byId.containsKey(id) ? id : null;

  /// The page of this region's book that a medal of [book] belongs on.
  ///
  /// The regions divide the book differently: CN files the Annihilation
  /// medals of the others' `campMedal` under `affairsMedal` with the subtype
  /// `towerMedal`, and those of the Stationary Security Service with the
  /// subtype `campMedal`. So the ids say nothing; what tells is where the
  /// region has the medals both have. A medal without such company stays on
  /// its own page.
  String Function(RawMedal medal) _typeFinder(_Book book, String? source) {
    if (source == null) {
      return (medal) => medal.type;
    }
    final votes = <(String, String?), Map<String, int>>{};
    for (final medal in book.table.medals) {
      if (_own.byId[medal.id] case final own?) {
        (votes[(medal.type, medal.subType)] ??= {})
            .update(own.type, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    return (medal) {
      final pages = votes[(medal.type, medal.subType)];
      if (pages == null) {
        return medal.type;
      }
      return pages.entries.reduce((a, b) => b.value > a.value ? b : a).key;
    };
  }
}

/// `T2D5` is an advanced medal of the second grade.
final _grade = RegExp(r'^T(\d)');

int _rank(String rarity) => int.parse(_grade.firstMatch(rarity)?[1] ?? '0');

/// The tables write a date that never comes as one in 2099.
const _never = 4000000000;

/// The times between [closures]; null when there are none.
List<MedalPeriod>? _periods(List<RawMedalClosure>? closures) {
  final sorted = [
    for (final closure in closures ?? const <RawMedalClosure>[])
      if (closure.start < _never) closure,
  ]..sort((a, b) => a.start.compareTo(b.start));
  if (sorted.isEmpty) {
    return null;
  }
  final periods = <MedalPeriod>[];
  // -1: from the beginning. Null: closed for good.
  int? open = -1;
  for (final closure in sorted) {
    if (open == null) {
      break;
    }
    if (closure.start > open) {
      periods.add(
        MedalPeriod(start: open < 0 ? null : open, end: closure.start),
      );
    }
    if (closure.end < 0 || closure.end >= _never) {
      open = null;
    } else if (closure.end > open) {
      open = closure.end;
    }
  }
  if (open != null) {
    periods.add(MedalPeriod(start: open < 0 ? null : open));
  }
  return periods;
}

String? _id(String? id) => id == null || id.isEmpty ? null : id;

/// The marks of the game's own markup, and only those: the names of events
/// and enemies stand in angle brackets too (`<Lone Trail> 이벤트`) and are
/// text to read.
final _marks = RegExp(r'<[@$][^<>]*>|</>');

String _text(String text) => gameText(text).replaceAll(_marks, '').trim();
