import '../core/errors/app_failure.dart';
import '../data_sources/data_version.dart';
import '../data_sources/region_code.dart';
import 'building_formula.dart';
import 'item.dart';
import 'operator.dart';
import 'recruit_data.dart';
import 'region_reference.dart';
import 'stage.dart';

class RegionSnapshot {
  const RegionSnapshot({
    required this.schemaVersionValue,
    required this.region,
    required this.sourceRevision,
    required this.sourceVersion,
    required this.fetchedAt,
    this.stageCodeMap = const {},
    this.terms = const {},
    this.items = const [],
    this.buildingFormulas = const BuildingFormulaBundle(),
    this.operators = const [],
    this.stages = const [],
    this.enemies = const [],
    this.termNames = const {},
    this.unreleasedSourceVersions = const {},
    this.recruit = const RecruitData(),
    this.reference = const RegionReference(),
  });

  /// Bump whenever the normalizer output changes. A cached snapshot with a
  /// different version is treated as missing, so the next
  /// `ensureRegionFresh` re-downloads and re-normalizes even when the remote
  /// data version is unchanged.
  ///
  /// 2: full Rust-parity operator normalization (traits/talents/potentials,
  /// ba tags, humanized profession/branch, cost item info, etc.).
  /// 3: operators carry `releaseOrder` and are sorted newest release first.
  /// 4: published snapshots add operators (and the items and terms they
  /// need) the region has not released yet, marked `unreleasedSource`.
  /// 5: operators carry their summons (`tokens`).
  /// 6: the region's stages and enemies.
  /// 7: enemy stats carry their skills and talents.
  /// 8: the names of the battle terms (`termNames`).
  /// 9: operators carry the battle terms they apply (`baApplied`).
  /// 10: the recruitment and reference blocks; operator facets, base
  /// skills, trust and potential values; enemy races, skill points and
  /// ability styles; stage rewards and variants; battle record EXP. Module
  /// stories (`uniEquipDesc`) are no longer stored.
  /// 11: modules carry the form they belong to, their release time and the
  /// attack range they give; descriptions of the devices a level places.
  static const schemaVersion = 11;

  final int schemaVersionValue;
  final RegionCode region;
  final String sourceRevision;
  final DataVersion sourceVersion;
  final DateTime fetchedAt;
  final Map<String, String> stageCodeMap;
  final Map<String, String> terms;
  final List<ItemEntry> items;
  final BuildingFormulaBundle buildingFormulas;
  final List<OperatorDetail> operators;

  /// Every stage with a code; their maps are read on demand.
  final List<StageSummary> stages;

  /// Every enemy, with its stats at each level.
  final List<EnemyEntry> enemies;

  /// Name per `ba.*` battle term (`ba.stun` → `기절`): the names
  /// [OperatorSummary.baTags] lists, which the stage page matches an
  /// enemy's immunities against.
  final Map<String, String> termNames;

  /// `VersionControl` per source region code of the unreleased operators
  /// merged into this snapshot (see [OperatorDetail.unreleasedSource]);
  /// empty for a snapshot normalized from the region's own tables only.
  /// The snapshot is current only while both its own version and these
  /// match the published manifest.
  final Map<String, String> unreleasedSourceVersions;

  /// Public recruitment; empty with a [RecruitData.problem] when the
  /// region's table could not be read.
  final RecruitData recruit;

  /// Names for the raw ids the other blocks carry.
  final RegionReference reference;

  factory RegionSnapshot.fromJson(Map<String, Object?> json) {
    final schemaVersionValue = (json['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schemaVersionValue != schemaVersion) {
      throw CacheFailure(
        'Unsupported region snapshot schema: $schemaVersionValue',
      );
    }

    return RegionSnapshot(
      schemaVersionValue: schemaVersionValue,
      region: RegionCode.fromJson(json['region']),
      sourceRevision: json['sourceRevision'] as String,
      sourceVersion: DataVersion.fromJson(_map(json['sourceVersion'])),
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      stageCodeMap: _stringMap(json['stageCodeMap']),
      terms: _stringMap(json['terms']),
      items: _list(json['items'], (value) => ItemEntry.fromJson(_map(value))),
      buildingFormulas:
          BuildingFormulaBundle.fromJson(_map(json['buildingFormulas'])),
      operators: _list(
        json['operators'],
        (value) => OperatorDetail.fromJson(_map(value)),
      ),
      stages:
          _list(json['stages'], (value) => StageSummary.fromJson(_map(value))),
      enemies:
          _list(json['enemies'], (value) => EnemyEntry.fromJson(_map(value))),
      termNames: _stringMap(json['termNames']),
      unreleasedSourceVersions: _stringMap(json['unreleasedSourceVersions']),
      recruit: RecruitData.fromJson(json['recruit']),
      reference: RegionReference.fromJson(json['reference']),
    );
  }

  Map<String, Object?> toJson() {
    final recruitJson = recruit.toJson();
    final referenceJson = reference.toJson();
    return {
      'schemaVersion': schemaVersionValue,
      'region': region.toJson(),
      'sourceRevision': sourceRevision,
      'sourceVersion': sourceVersion.toJson(),
      'unreleasedSourceVersions': unreleasedSourceVersions,
      'fetchedAt': fetchedAt.toIso8601String(),
      'stageCodeMap': stageCodeMap,
      'terms': terms,
      'items': items.map((entry) => entry.toJson()).toList(),
      'buildingFormulas': buildingFormulas.toJson(),
      'operators': operators.map((entry) => entry.toJson()).toList(),
      'stages': stages.map((entry) => entry.toJson()).toList(),
      'enemies': enemies.map((entry) => entry.toJson()).toList(),
      'termNames': termNames,
      if (recruitJson.isNotEmpty) 'recruit': recruitJson,
      if (referenceJson.isNotEmpty) 'reference': referenceJson,
    };
  }
}

class RegionSummarySnapshot {
  const RegionSummarySnapshot({
    required this.schemaVersionValue,
    required this.region,
    required this.sourceRevision,
    required this.sourceVersion,
    required this.fetchedAt,
    this.operators = const [],
  });

  final int schemaVersionValue;
  final RegionCode region;
  final String sourceRevision;
  final DataVersion sourceVersion;
  final DateTime fetchedAt;
  final List<OperatorSummary> operators;

  factory RegionSummarySnapshot.fromJson(Map<String, Object?> json) {
    final schemaVersionValue = (json['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schemaVersionValue != RegionSnapshot.schemaVersion) {
      throw CacheFailure(
        'Unsupported region summary schema: $schemaVersionValue',
      );
    }

    return RegionSummarySnapshot(
      schemaVersionValue: schemaVersionValue,
      region: RegionCode.fromJson(json['region']),
      sourceRevision: json['sourceRevision'] as String,
      sourceVersion: DataVersion.fromJson(_map(json['sourceVersion'])),
      fetchedAt: DateTime.parse(json['fetchedAt'] as String),
      operators: _list(
        json['operators'],
        (value) => OperatorSummary.fromJson(_map(value)),
      ),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': schemaVersionValue,
      'region': region.toJson(),
      'sourceRevision': sourceRevision,
      'sourceVersion': sourceVersion.toJson(),
      'fetchedAt': fetchedAt.toIso8601String(),
      'operators': operators.map((entry) => entry.toJson()).toList(),
    };
  }
}

Map<String, Object?> _map(Object? value) =>
    Map<String, Object?>.from(value! as Map);

Map<String, String> _stringMap(Object? value) {
  return Map<String, Object?>.from(value as Map? ?? const {}).map(
    (key, entry) => MapEntry(key, entry as String),
  );
}

List<T> _list<T>(Object? value, T Function(Object?) convert) {
  return (value as List? ?? const []).map(convert).toList();
}
