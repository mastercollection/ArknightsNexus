import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../core/concurrency/background.dart';
import '../core/errors/app_failure.dart';
import '../core/http/http_client.dart';
import '../core/http/package_http_client.dart';
import '../core/logging/app_logger.dart';
import '../data_sources/region_code.dart';
import '../domain/building_formula.dart';
import '../domain/item.dart';
import '../domain/operator.dart';
import '../domain/packs/events.dart';
import '../domain/penguin_matrix.dart';
import '../domain/region_reference.dart';
import '../domain/stage.dart';
import '../repositories/blob_store.dart';

/// Where materials come from: the Penguin Statistics drop matrix of a
/// server, downloaded whole. [FarmingTable] joins it to a region's stages.
abstract interface class FarmingService {
  /// The drop matrix of [server].
  ///
  /// A copy younger than the service's lifetime is returned as it is; an
  /// older one is downloaded again, and returned all the same when that
  /// fails. [refresh] downloads whatever the age and throws when it fails.
  /// Throws an [AppFailure] when there is nothing to return.
  ///
  /// [closedZones] asks for another, larger matrix, which also has the
  /// stages of events that are over: what a region ahead measured in an
  /// event another region has still to come. A copy of its own.
  Future<PenguinMatrix> matrix(
    PenguinServer server, {
    bool refresh = false,
    bool closedZones = false,
  });
}

/// How long a downloaded matrix is used before the next download. The rates
/// of a stage with thousands of reports barely move in a day.
const farmMatrixMaxAge = Duration(hours: 4);

/// The same for the matrix with closed zones: what was measured in an event
/// that is over does not change any more, and the file is half as large
/// again.
const farmClosedMatrixMaxAge = Duration(days: 1);

/// [FarmingService] with two copies in front of the network: the matrix
/// this session already read, and the one stored in a [BlobStore] (a file on
/// native builds; memory on the web, which the session copy covers anyway).
class CachedFarmingService implements FarmingService {
  CachedFarmingService({
    required NexusHttpClient httpClient,
    required BlobStore store,
    required AppLogger logger,
    DateTime Function() now = DateTime.now,
    this.maxAge = farmMatrixMaxAge,
    this.closedMaxAge = farmClosedMatrixMaxAge,
  })  : _httpClient = httpClient,
        _store = store,
        _logger = logger,
        _now = now;

  static const _endpoint =
      'https://penguin-stats.io/PenguinStats/api/v2/result/matrix';

  /// The request for the whole matrix of [server] (557 KB for KR, 1 MB for
  /// CN when this was written; 1.6 MB for CN with [closedZones]).
  static Uri matrixUri(PenguinServer server, {bool closedZones = false}) =>
      Uri.parse(_endpoint).replace(
        queryParameters: {
          'server': server.value,
          if (closedZones) 'show_closed_zones': 'true',
        },
      );

  /// Blob keys are lower case, so the enum's name and not its `value`.
  static String blobKey(PenguinServer server, {bool closedZones = false}) =>
      'penguin/${server.name}${closedZones ? '_closed' : ''}.json';

  /// How long a downloaded matrix is used before the next download.
  final Duration maxAge;

  /// [maxAge] of a matrix with closed zones.
  final Duration closedMaxAge;

  final NexusHttpClient _httpClient;
  final BlobStore _store;
  final AppLogger _logger;
  final DateTime Function() _now;

  final _session = <_MatrixKey, PenguinMatrix>{};

  /// Running loads, so concurrent callers share one download.
  final _loading = <(_MatrixKey, bool), Future<PenguinMatrix>>{};

  @override
  Future<PenguinMatrix> matrix(
    PenguinServer server, {
    bool refresh = false,
    bool closedZones = false,
  }) {
    final key = (server: server, closedZones: closedZones);
    return _loading[(key, refresh)] ??= _load(key, refresh).whenComplete(() {
      _loading.remove((key, refresh));
    });
  }

  Future<PenguinMatrix> _load(_MatrixKey key, bool refresh) async {
    final known = _session[key] ?? await _readStored(key);
    if (known != null) {
      _session[key] = known;
      if (!refresh && _isFresh(known, key)) {
        return known;
      }
    }
    try {
      final downloaded = await _download(key);
      _session[key] = downloaded;
      await _writeStored(downloaded, key);
      return downloaded;
    } on AppFailure catch (error) {
      if (refresh || known == null) {
        rethrow;
      }
      _logger.warning(
        'Penguin Stats matrix ${_describe(key)} not refreshed; '
        'using the copy of ${known.fetchedAt.toIso8601String()}',
        error,
      );
      return known;
    }
  }

  static String _describe(_MatrixKey key) =>
      'of ${key.server.value}${key.closedZones ? ' with closed zones' : ''}';

  /// A copy from the future (the clock was set back) is not fresh either.
  bool _isFresh(PenguinMatrix matrix, _MatrixKey key) =>
      _now().difference(matrix.fetchedAt).abs() <
      (key.closedZones ? closedMaxAge : maxAge);

  Future<PenguinMatrix> _download(_MatrixKey key) async {
    final uri = matrixUri(key.server, closedZones: key.closedZones);
    final String body;
    try {
      body = await _httpClient.getText(uri);
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw NetworkFailure('Penguin Stats request failed: $error');
    }
    final fetchedAt = _now().toUtc();
    try {
      return await _parseInBackground(body, key.server, fetchedAt);
    } on FormatException catch (error) {
      throw ParseFailure(
        'Penguin Stats matrix ${_describe(key)} could not be read: '
        '${error.message}',
        source: uri.toString(),
      );
    }
  }

  Future<PenguinMatrix?> _readStored(_MatrixKey key) async {
    try {
      final bytes = await _store.read(
        blobKey(key.server, closedZones: key.closedZones),
      );
      if (bytes == null) {
        return null;
      }
      return await _readInBackground(bytes, key.server);
    } catch (error, stackTrace) {
      // A damaged copy is no copy: the download replaces it.
      _logger.warning(
        'Stored Penguin Stats matrix ${_describe(key)} not readable',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<void> _writeStored(PenguinMatrix matrix, _MatrixKey key) async {
    try {
      await _store.write(
        blobKey(key.server, closedZones: key.closedZones),
        utf8.encode(jsonEncode(matrix.toJson())),
      );
    } catch (error, stackTrace) {
      // The session copy still serves; only the next start downloads again.
      _logger.warning(
        'Penguin Stats matrix ${_describe(key)} not stored',
        error,
        stackTrace,
      );
    }
  }
}

typedef _MatrixKey = ({PenguinServer server, bool closedZones});

/// Half a megabyte of JSON and more: parsed off the UI isolate. Declared at
/// the top level so the closures capture only their inputs.
Future<PenguinMatrix> _parseInBackground(
  String body,
  PenguinServer server,
  DateTime fetchedAt,
) {
  return runInBackground(
    () => PenguinMatrix.fromApiBody(body, server: server, fetchedAt: fetchedAt),
  );
}

Future<PenguinMatrix?> _readInBackground(
  Uint8List bytes,
  PenguinServer server,
) {
  return runInBackground(
    () => PenguinMatrix.tryFromJson(jsonDecode(utf8.decode(bytes)), server),
  );
}

/// The hour of a server's day at which the game's day starts: weekly stages
/// change, daily missions reset.
const gameDayStartHour = 4;

/// The fixed UTC offset of a region's server clock. A constant per region:
/// no game table carries it.
Duration serverUtcOffset(RegionCode region) => switch (region) {
      RegionCode.cn || RegionCode.tw => const Duration(hours: 8),
      RegionCode.jp || RegionCode.kr => const Duration(hours: 9),
      RegionCode.en => const Duration(hours: -7),
    };

/// The weekday of the game day [now] falls in on [region]'s server, as
/// `zone_table` numbers them: 1 is Monday, 7 is Sunday. Before
/// [gameDayStartHour] it still is the day before.
int gameWeekday(DateTime now, RegionCode region) {
  return now
      .toUtc()
      .add(serverUtcOffset(region))
      .subtract(const Duration(hours: gameDayStartHour))
      .weekday;
}

/// The first moment after [now] at which [region]'s server starts a game
/// day ([gameDayStartHour] o'clock server time), in UTC.
DateTime nextGameDayStart(DateTime now, RegionCode region) {
  const shift = Duration(hours: gameDayStartHour);
  final offset = serverUtcOffset(region);
  // The server's clock moved back by the start hour: its midnights are the
  // starts of the game days.
  final gameClock = now.toUtc().add(offset).subtract(shift);
  final nextMidnight = DateTime.utc(
    gameClock.year,
    gameClock.month,
    gameClock.day + 1,
  );
  return nextMidnight.add(shift).subtract(offset);
}

/// Kind of a material, derived from the game data like the item list does:
/// the item table has no field for it, so `itemType` and the id families
/// decide.
enum FarmMaterialKind {
  /// LMD.
  currency,

  /// Battle records.
  exp,

  /// Skill summaries (`3301`...`3303`).
  skill,

  /// Module data blocks and their upgrade items (`mod_*`).
  module,

  /// Chips, chip packs, dualchips and the chip catalyst (`32xx`, `32001`).
  chip,

  /// Promotion and skill materials.
  material,

  /// Anything else an item id can name.
  other,
}

final _skillIdPattern = RegExp(r'^33\d\d$');
final _chipIdPattern = RegExp(r'^32\d+$');
final _tierPattern = RegExp(r'(\d+)');

FarmMaterialKind farmMaterialKindOf(ItemEntry item) {
  final id = item.itemId;
  final itemType = item.itemType.toUpperCase();
  if (itemType == 'GOLD') {
    return FarmMaterialKind.currency;
  }
  if (itemType == 'CARD_EXP') {
    return FarmMaterialKind.exp;
  }
  if (item.classifyType.toUpperCase() != 'MATERIAL') {
    return FarmMaterialKind.other;
  }
  if (_skillIdPattern.hasMatch(id)) {
    return FarmMaterialKind.skill;
  }
  if (id.startsWith('mod_')) {
    return FarmMaterialKind.module;
  }
  if (_chipIdPattern.hasMatch(id)) {
    return FarmMaterialKind.chip;
  }
  return FarmMaterialKind.material;
}

/// Tier 1...6 from the rarity (`TIER_4`); 0 when it names none.
int farmTierOf(ItemEntry item) {
  final match = _tierPattern.firstMatch(item.rarity);
  return match == null ? 0 : int.parse(match.group(1)!);
}

/// How [FarmMaterial.ranked] orders stages.
enum FarmSort {
  /// Least sanity per item first.
  sanity,

  /// Most items per clear first.
  dropRate,
}

/// The days a weekly zone is open. Only for a zone that is closed on some
/// days: one that opens every day needs no schedule.
class FarmSchedule {
  const FarmSchedule({
    required this.days,
    required this.openToday,
    this.allDaysUntil,
  });

  /// As the table numbers them: 1 is Monday, 7 is Sunday.
  final List<int> days;

  /// Whether the zone is open on the server's current game day.
  final bool openToday;

  /// End of the running period in which the zone is open every day; null
  /// outside such a period.
  final DateTime? allDaysUntil;
}

/// One stage that drops a material, with what Penguin Statistics measured.
class FarmStageRow {
  const FarmStageRow({
    required this.stage,
    required this.penguinStageId,
    required this.samples,
    required this.quantity,
    this.closesAt,
    this.limited = false,
    this.schedule,
    this.recordCost,
  });

  /// The region's stage the row was joined to.
  final StageSummary stage;

  /// Penguin Statistics' id; ends in [permanentCopySuffix] for the permanent
  /// copy of an event stage.
  final String penguinStageId;

  /// Reported clears.
  final int samples;

  /// Items those clears dropped.
  final int quantity;

  /// When the stage closes: the end of the event it belongs to, or of the
  /// drop period when that names one. Null for a stage that stays, and for
  /// a [limited] one whose event is not known.
  final DateTime? closesAt;

  /// Whether the stage is one of an event, and not its [permanentCopy].
  final bool limited;

  /// Set for a stage of a weekly zone that is closed on some days.
  final FarmSchedule? schedule;

  /// What a [permanentCopy] costs, from the game's own table of the
  /// permanent records (the `events` pack); null while that is not known,
  /// and for any other stage.
  final int? recordCost;

  /// What Penguin Statistics appends to the id of an event stage for the
  /// copy that stays open after the event.
  static const permanentCopySuffix = '_perm';

  /// What it appends for the rerun of an event stage.
  static const rerunSuffix = '_rep';

  /// Items per clear, measured.
  double get dropRate => quantity / samples;

  /// Whether the clears were counted in the permanent copy of an event
  /// stage. [stage] then is the event's own stage: the region's stage list
  /// has no entry for the copy, whose sanity cost ([recordCost]) differs for
  /// a few stages (MN-6 costs 15 in the event and 18 in the copy).
  bool get permanentCopy => penguinStageId.endsWith(permanentCopySuffix);

  /// The sanity cost of the stage the clears were counted in, as far as it
  /// is known: see [eventCost] and [costUnknown].
  int get sanityCost => recordCost ?? stage.apCost;

  /// Whether [sanityCost] is the event's, and the copy may cost another
  /// amount.
  bool get eventCost => permanentCopy && recordCost == null && stage.apCost > 0;

  /// Whether the sanity cost of the stage the clears were counted in is not
  /// known: a permanent copy whose event stage was paid with tickets (OF-F3)
  /// costs sanity, and only [recordCost] says how much.
  bool get costUnknown =>
      permanentCopy && recordCost == null && stage.apCost <= 0;

  /// [sanityCost] over [dropRate]. Null for a stage that costs no sanity
  /// (event stages paid with tickets) and while [costUnknown]. An estimate:
  /// it is as good as the number of [samples], it counts nothing else the
  /// stage drops, and with [eventCost] it rests on the event stage's cost.
  double? get sanityPerItem =>
      sanityCost > 0 ? sanityCost * samples / quantity : null;

  /// Whether the stage stays open. A missing [closesAt] alone does not say
  /// so: Penguin Statistics leaves the end of a period open while it runs.
  bool get permanent => !limited && closesAt == null;

  /// The Adverse Environment variant of a later mainline stage, which
  /// shares its code with the standard one.
  bool get tough => stage.diffGroup == 'TOUGH';
}

/// A weekly stage the game lists a material for, for materials Penguin
/// Statistics has no row of (LMD, or any material while the matrix is
/// missing). Read from the stage's reward list, so without a rate.
class FarmSupply {
  const FarmSupply({required this.stage, this.schedule});

  /// The dearest stage of the zone that gives the material: in every supply
  /// zone the last stage gives the most per sanity.
  final StageSummary stage;
  final FarmSchedule? schedule;
}

/// A stage the game's own item table lists as a source of a material: what
/// is left to show while Penguin Statistics has no row of the material (a
/// new episode, or no matrix at all). Without a rate.
class FarmListedStage {
  const FarmListedStage({required this.stage, required this.frequency});

  final StageSummary stage;

  /// The table's word for how often the stage drops it: `ALWAYS`, `ALMOST`,
  /// `USUAL`, `OFTEN` or `SOMETIMES`.
  final String frequency;
}

class FarmRecipeCost {
  const FarmRecipeCost({required this.itemId, required this.count, this.item});

  final String itemId;
  final int count;

  /// Null when the region's item list lacks the id.
  final ItemEntry? item;
}

/// How the base makes a material.
class FarmRecipe {
  const FarmRecipe({
    required this.roomId,
    required this.count,
    this.roomLevel = 0,
    this.costs = const [],
    this.lmdCost = 0,
    this.byproductRate = 0,
    this.byproductChoices = 0,
  });

  /// `WORKSHOP` or `MANUFACTURE` (a key of `RegionReference.rooms`).
  final String roomId;

  /// The room level the recipe needs; 0 when the table names none.
  final int roomLevel;

  /// How many one craft gives.
  final int count;
  final List<FarmRecipeCost> costs;
  final int lmdCost;

  /// The workshop's base chance of an extra material, before any base
  /// skill; 0 for a recipe without one.
  final double byproductRate;

  /// How many different materials the extra one is drawn from.
  final int byproductChoices;
}

/// Everything known about getting one material.
class FarmMaterial {
  const FarmMaterial({
    required this.item,
    required this.kind,
    required this.tier,
    this.stages = const [],
    this.supply,
    this.listed = const [],
    this.towerStageCount = 0,
    this.recipe,
  });

  final ItemEntry item;
  final FarmMaterialKind kind;
  final int tier;

  /// Stages whose drop period runs now, least sanity per item first. Empty
  /// without a matrix.
  final List<FarmStageRow> stages;
  final FarmSupply? supply;

  /// The permanent stages the game's item table lists for the material,
  /// most frequent drop first. Event stages are left out (the table does not
  /// say whether one is open), and so are the Challenge Mode and six-star
  /// copies of a stage.
  final List<FarmListedStage> listed;

  /// How many Stationary Security Service stages the item table lists for
  /// the material: where the module upgrade items come from.
  final int towerStageCount;
  final FarmRecipe? recipe;

  /// [stages] narrowed and ordered. [minSamples] hides stages with fewer
  /// reported clears; [permanentOnly] hides those whose period ends.
  List<FarmStageRow> ranked({
    FarmSort sort = FarmSort.sanity,
    int minSamples = 0,
    bool permanentOnly = false,
  }) {
    final rows = [
      for (final row in stages)
        if (row.samples >= minSamples && (!permanentOnly || row.permanent)) row,
    ];
    if (sort == FarmSort.dropRate) {
      rows.sort(_byDropRate);
    }
    return rows;
  }
}

int _bySanity(FarmStageRow left, FarmStageRow right) {
  final a = left.sanityPerItem;
  final b = right.sanityPerItem;
  if (a == null || b == null) {
    // Stages without a sanity cost have no place in this order: last.
    if (a != null || b != null) {
      return a == null ? 1 : -1;
    }
  } else if (a != b) {
    return a.compareTo(b);
  }
  return _bySamples(left, right);
}

int _byDropRate(FarmStageRow left, FarmStageRow right) {
  final byRate = right.dropRate.compareTo(left.dropRate);
  return byRate != 0 ? byRate : _bySamples(left, right);
}

int _bySamples(FarmStageRow left, FarmStageRow right) {
  final bySamples = right.samples.compareTo(left.samples);
  return bySamples != 0
      ? bySamples
      : left.penguinStageId.compareTo(right.penguinStageId);
}

/// A region's stages, items and base recipes joined to a drop matrix: for
/// every item, the stages that drop it now with their measured rates, the
/// weekly stage that supplies it and the recipe that makes it.
///
/// Rows of the matrix that name no stage of the region are dropped: Penguin
/// Statistics' pseudo stages (`recruit`, `randomMaterial_*`) and, for a
/// matrix of another server, stages the region does not have yet.
///
/// `events` is the region's `events` pack, null while it is not there. It
/// says which event stages can be entered in the region itself: the
/// statistics may be another server's, which reruns an event that is long
/// over here. Without it the rows of reruns are left out, and those of other
/// event stages count as limited without an end. Its
/// [EventsData.recordCosts] are what the permanent copies of event stages
/// cost where the stage list says something else. Empty means not known (or
/// a pack from before the field): the copies then keep the event's cost,
/// named as such.
class FarmingTable {
  FarmingTable({
    required this.region,
    required List<ItemEntry> items,
    required List<StageSummary> stages,
    BuildingFormulaBundle formulas = const BuildingFormulaBundle(),
    Iterable<OperatorDetail> operators = const [],
    RegionReference reference = const RegionReference(),
    EventsData? events,
    this.matrix,
    required this.now,
  })  : _events = events,
        _recordCosts = events?.recordCosts ?? const {},
        _items = {for (final item in items) item.itemId: item},
        _stages = {for (final stage in stages) stage.stageId: stage},
        _workshop = {
          for (final formula in formulas.workshopFormulas)
            formula.formulaId: formula,
        },
        _manufacture = {
          for (final formula in formulas.manufactFormulas)
            formula.formulaId: formula,
        },
        _reference = reference,
        _weekday = gameWeekday(now, region) {
    _rows = _joinRows();
    _supplyStages = _collectSupplyStages(stages);
    final growth = growthItemIds(operators, items);
    materials = [
      for (final item in items)
        if (growth.contains(item.itemId)) material(item.itemId)!,
    ]..sort((left, right) {
        final bySort = left.item.sortId.compareTo(right.item.sortId);
        return bySort != 0
            ? bySort
            : left.item.itemId.compareTo(right.item.itemId);
      });
  }

  /// The ids of everything operators are raised with: the materials of
  /// promotions, skill levels, masteries and modules of [operators], the
  /// battle records and LMD. Only ids [items] has.
  static Set<String> growthItemIds(
    Iterable<OperatorDetail> operators,
    Iterable<ItemEntry> items,
  ) {
    final used = <String>{};
    void addAll(Iterable<OperatorCost> costs) {
      for (final cost in costs) {
        used.add(cost.id);
      }
    }

    for (final operator in operators) {
      operator.eliteEvolveCosts.forEach(addAll);
      for (final stage in operator.allSkillLevelUpCosts) {
        addAll(stage.costs);
      }
      for (final skill in operator.skills) {
        for (final stage in skill.upgradeCosts) {
          addAll(stage.costs);
        }
      }
      for (final module in operator.modules) {
        module.itemCost?.values.forEach(addAll);
      }
    }
    return {
      for (final item in items)
        if (used.contains(item.itemId) ||
            item.expValue > 0 ||
            item.itemId == lmdItemId)
          item.itemId,
    };
  }

  final RegionCode region;

  /// Null when no matrix could be loaded: the materials then have no stage
  /// rows, only supply stages and recipes.
  final PenguinMatrix? matrix;

  /// The moment "open now" and "open today" refer to.
  final DateTime now;

  /// The first moment after [now] at which a table built from the same data
  /// would read differently: the server's next game day, the start or end of
  /// a drop period of the matrix or of an event with stages, or an edge of
  /// an all-days-open period.
  late final DateTime nextChange = _nextChange();

  /// The materials operators are raised with ([growthItemIds]), in the
  /// depot's order.
  late final List<FarmMaterial> materials;

  final Map<String, ItemEntry> _items;
  final EventsData? _events;
  final Map<String, int> _recordCosts;
  final Map<String, StageSummary> _stages;
  final Map<String, WorkshopFormula> _workshop;
  final Map<String, ManufacturingFormula> _manufacture;
  final RegionReference _reference;
  final int _weekday;
  late final Map<String, List<FarmStageRow>> _rows;
  late final Map<String, List<StageSummary>> _supplyStages;
  final _materials = <String, FarmMaterial?>{};
  final _schedules = <String, FarmSchedule?>{};

  /// The region's name of a base room (`WORKSHOP`); the id when the region
  /// has none.
  String roomName(String roomId) => _reference.rooms[roomId] ?? roomId;

  /// The region's item of [itemId], such as LMD for a recipe's cost line.
  ItemEntry? item(String itemId) => _items[itemId];

  /// The region's stage of [stageId], such as one an event names.
  StageSummary? stage(String stageId) => _stages[stageId];

  /// What is known about any item of the region, raised with or not; null
  /// for an id the region's item list lacks.
  FarmMaterial? material(String itemId) {
    return _materials.putIfAbsent(itemId, () {
      final item = _items[itemId];
      if (item == null) {
        return null;
      }
      return FarmMaterial(
        item: item,
        kind: farmMaterialKindOf(item),
        tier: farmTierOf(item),
        stages: _rows[itemId] ?? const [],
        supply: _supplyOf(itemId),
        listed: _listedOf(item),
        towerStageCount: _towerStageCount(item),
        recipe: _recipeOf(item),
      );
    });
  }

  Map<String, List<FarmStageRow>> _joinRows() {
    final byItem = <String, List<FarmStageRow>>{};
    final nowMs = now.millisecondsSinceEpoch;
    for (final row in matrix?.rows ?? const <PenguinMatrixEntry>[]) {
      final start = row.start;
      final end = row.end;
      if ((start != null && start > nowMs) || (end != null && end <= nowMs)) {
        continue;
      }
      final stage = _stageOf(row.stageId);
      if (stage == null || !_items.containsKey(row.itemId)) {
        continue;
      }
      final period = _periodOf(stage, row.stageId);
      if (period == null) {
        continue;
      }
      final eventEnd = period.end;
      final closes =
          end == null || (eventEnd != null && eventEnd < end) ? eventEnd : end;
      (byItem[row.itemId] ??= []).add(
        FarmStageRow(
          stage: stage,
          penguinStageId: row.stageId,
          samples: row.times,
          quantity: row.quantity,
          closesAt: closes == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(closes, isUtc: true),
          limited: period.limited,
          schedule: _scheduleOf(stage.zoneId),
          recordCost: _recordCostOf(stage, row.stageId),
        ),
      );
    }
    for (final rows in byItem.values) {
      rows.sort(_bySanity);
    }
    return byItem;
  }

  /// Whether [stage] is open in the region as the stage [penguinStageId]
  /// was counted in, and until when (epoch milliseconds); null when it is
  /// not.
  ///
  /// The matrix does not tell: it knows the periods of its own server, and
  /// a period that runs has no end. The zone of an event belongs to the
  /// run the region had last, so a first run that is over does not pass for
  /// its rerun.
  ({bool limited, int? end})? _periodOf(
    StageSummary stage,
    String penguinStageId,
  ) {
    const stays = (limited: false, end: null);
    final rerun = penguinStageId.endsWith(FarmStageRow.rerunSuffix);
    if (penguinStageId.endsWith(FarmStageRow.permanentCopySuffix) ||
        (stage.zoneType != _eventZoneType && !rerun)) {
      return stays;
    }
    final event = _events?.eventOfZone(stage.zoneId);
    if (event == null) {
      return rerun ? null : (limited: true, end: null);
    }
    if (!event.isOpenAt(
      now.millisecondsSinceEpoch ~/ Duration.millisecondsPerSecond,
    )) {
      return null;
    }
    return event.isPermanent
        ? stays
        : (
            limited: true,
            end: event.endTime * Duration.millisecondsPerSecond,
          );
  }

  DateTime _nextChange() {
    final nowMs = now.millisecondsSinceEpoch;
    var next = nextGameDayStart(now, region).millisecondsSinceEpoch;
    void consider(int? edgeMs) {
      if (edgeMs != null && edgeMs > nowMs && edgeMs < next) {
        next = edgeMs;
      }
    }

    for (final row in matrix?.rows ?? const <PenguinMatrixEntry>[]) {
      consider(row.start);
      consider(row.end);
    }
    for (final event in _events?.events ?? const <EventEntry>[]) {
      if (event.hasStages) {
        consider(event.startTime * 1000);
        // Open at its last second too.
        consider((event.endTime + 1) * 1000);
      }
    }
    for (final period in _reference.forcedOpen) {
      consider(period.startTime * 1000);
      // The period includes its last second.
      consider((period.endTime + 1) * 1000);
    }
    return DateTime.fromMillisecondsSinceEpoch(next, isUtc: true);
  }

  /// At Penguin Statistics the permanent copy of an event stage is
  /// `<stage id>_perm` and the stage in the event's rerun `<stage id>_rep`;
  /// the region's stage list has both under the plain id (see
  /// [FarmStageRow.permanentCopy]).
  StageSummary? _stageOf(String penguinStageId) {
    final exact = _stages[penguinStageId];
    if (exact != null) {
      return exact;
    }
    for (final suffix in const [
      FarmStageRow.permanentCopySuffix,
      FarmStageRow.rerunSuffix,
    ]) {
      if (penguinStageId.endsWith(suffix)) {
        return _stages[penguinStageId.substring(
          0,
          penguinStageId.length - suffix.length,
        )];
      }
    }
    return null;
  }

  /// The table names only the copies whose cost is another one.
  int? _recordCostOf(StageSummary stage, String penguinStageId) =>
      _recordCosts.isEmpty ||
              !penguinStageId.endsWith(FarmStageRow.permanentCopySuffix)
          ? null
          : _recordCosts[stage.stageId] ?? stage.apCost;

  FarmSchedule? _scheduleOf(String zoneId) {
    return _schedules.putIfAbsent(zoneId, () {
      final days = _reference.zoneOpenDays[zoneId];
      // LS is a weekly zone that opens every day: nothing to schedule.
      if (days == null || days.toSet().length >= DateTime.daysPerWeek) {
        return null;
      }
      final seconds = now.millisecondsSinceEpoch ~/ 1000;
      DateTime? allDaysUntil;
      for (final period in _reference.forcedOpen) {
        if (period.startTime <= seconds &&
            seconds <= period.endTime &&
            period.zoneIds.contains(zoneId)) {
          allDaysUntil = DateTime.fromMillisecondsSinceEpoch(
            period.endTime * 1000,
            isUtc: true,
          );
          break;
        }
      }
      return FarmSchedule(
        days: days,
        openToday: allDaysUntil != null || days.contains(_weekday),
        allDaysUntil: allDaysUntil,
      );
    });
  }

  /// Weekly stages by the item their reward list names as the stage's own
  /// drop.
  Map<String, List<StageSummary>> _collectSupplyStages(
    List<StageSummary> stages,
  ) {
    final byItem = <String, List<StageSummary>>{};
    for (final stage in stages) {
      if (stage.zoneType != 'WEEKLY' || stage.apCost <= 0) {
        continue;
      }
      for (final reward in stage.rewards) {
        if (reward.dropType == 'NORMAL') {
          (byItem[reward.id] ??= []).add(stage);
        }
      }
    }
    return byItem;
  }

  FarmSupply? _supplyOf(String itemId) {
    final stages = _supplyStages[itemId];
    if (stages == null) {
      return null;
    }
    var best = stages.first;
    for (final stage in stages.skip(1)) {
      if (stage.apCost > best.apCost) {
        best = stage;
      }
    }
    return FarmSupply(stage: best, schedule: _scheduleOf(best.zoneId));
  }

  /// The zone type of side stories, intermezzos and other events. The
  /// episodes that open as an event have their own (`MAINLINE_ACTIVITY`):
  /// their stages stay when the event is over.
  static const _eventZoneType = 'ACTIVITY';

  /// Zone types whose stages stay: the item table also lists the stages of
  /// past events, and nothing in it says whether one can be entered now.
  static const _permanentZoneTypes = {
    'MAINLINE',
    'MAINLINE_ACTIVITY',
    'WEEKLY',
  };

  /// The table's frequency words, most frequent first.
  static const _frequencyOrder = [
    'ALWAYS',
    'ALMOST',
    'USUAL',
    'OFTEN',
    'SOMETIMES',
  ];

  List<FarmListedStage> _listedOf(ItemEntry item) {
    final listed = <FarmListedStage>[];
    // The standard and the Adverse stage share a code and a zone: one line.
    final seen = <(String, String)>{};
    for (final drop in item.stageDropList) {
      final stage = _stages[drop.stageId];
      if (stage == null ||
          stage.apCost <= 0 ||
          stage.difficulty != 'NORMAL' ||
          !_permanentZoneTypes.contains(stage.zoneType)) {
        continue;
      }
      if (seen.add((stage.zoneId, stage.code))) {
        listed.add(FarmListedStage(stage: stage, frequency: drop.occPer));
      }
    }
    int rank(FarmListedStage entry) {
      final index = _frequencyOrder.indexOf(entry.frequency);
      return index < 0 ? _frequencyOrder.length : index;
    }

    // A stable sort: stages of one frequency keep the table's order.
    final order = {
      for (final (index, entry) in listed.indexed) entry: index,
    };
    listed.sort((left, right) {
      final byRank = rank(left).compareTo(rank(right));
      return byRank != 0 ? byRank : order[left]!.compareTo(order[right]!);
    });
    return listed;
  }

  int _towerStageCount(ItemEntry item) {
    var count = 0;
    for (final drop in item.stageDropList) {
      if (_stages[drop.stageId]?.zoneType == 'CLIMB_TOWER') {
        count++;
      }
    }
    return count;
  }

  /// The first recipe the item lists that takes materials. The factory's
  /// battle records and gold take none and are no recipe.
  FarmRecipe? _recipeOf(ItemEntry item) {
    for (final product in item.buildingProductList) {
      final roomId = product.roomType.toUpperCase();
      if (roomId == 'WORKSHOP') {
        final formula = _workshop[product.formulaId];
        if (formula == null || formula.costs.isEmpty) {
          continue;
        }
        return FarmRecipe(
          roomId: roomId,
          roomLevel: _roomLevel(formula.requireRooms, roomId),
          count: formula.count,
          costs: _costs(formula.costs),
          lmdCost: formula.goldCost,
          byproductRate:
              formula.extraOutcomeGroup.isEmpty ? 0 : formula.extraOutcomeRate,
          byproductChoices: {
            for (final outcome in formula.extraOutcomeGroup) outcome.itemId,
          }.length,
        );
      }
      if (roomId == 'MANUFACTURE') {
        final formula = _manufacture[product.formulaId];
        if (formula == null || formula.costs.isEmpty) {
          continue;
        }
        return FarmRecipe(
          roomId: roomId,
          roomLevel: _roomLevel(formula.requireRooms, roomId),
          count: formula.count,
          costs: _costs(formula.costs),
        );
      }
    }
    return null;
  }

  List<FarmRecipeCost> _costs(List<FormulaCost> costs) {
    return [
      for (final cost in costs)
        FarmRecipeCost(
          itemId: cost.id,
          count: cost.count.round(),
          item: _items[cost.id],
        ),
    ];
  }

  int _roomLevel(List<FormulaRoomRequirement> rooms, String roomId) {
    for (final room in rooms) {
      if (room.roomId.toUpperCase() == roomId) {
        return room.roomLevel;
      }
    }
    return 0;
  }
}

/// Makes no request until a page asks for a drop matrix. Its HTTP client is
/// its own, like the one of `penguinStatsServiceProvider`.
final farmingServiceProvider = Provider<FarmingService>((ref) {
  final httpClient = PackageHttpClient();
  ref.onDispose(httpClient.close);
  return CachedFarmingService(
    httpClient: httpClient,
    store: ref.watch(blobStoreProvider),
    logger: ref.watch(appLoggerProvider),
  );
});
