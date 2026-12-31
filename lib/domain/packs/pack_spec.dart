import '../../data_sources/data_version.dart';
import '../../data_sources/region_code.dart';

/// One data pack: feature data published per region next to the snapshot
/// (`packs/{region}/{id}.json`) and loaded on demand through `PackService`.
///
/// A spec is everything a feature writes to ship one: the upstream tables it
/// reads, how they become [T] ([normalize], run by the site generator), and
/// how [T] is written and read ([encode], [decode]). It is registered once in
/// `nexusPackSpecs`.
///
/// A spec and everything it imports stay free of Flutter and `dart:io`: the
/// generator runs on the plain Dart VM, the app decodes on a background
/// isolate. Keep a spec `const` and stateless.
abstract class PackSpec<T> {
  const PackSpec();

  /// File stem and manifest key: `[a-z][a-z0-9_]*`.
  String get id;

  /// Shape of the encoded data. The app loads a published pack only when the
  /// manifest entry has this value.
  int get formatVersion;

  /// Bump when [normalize] gives different content for the same inputs and
  /// the same shape (a fix). The builder's reuse is keyed on it; the app
  /// ignores it.
  int get buildRevision => 1;

  /// False: never built, never listed in the manifest, never loaded.
  bool get enabled => true;

  /// Upstream files of the region itself, by file name
  /// (`activity_table.json`); see `ArknightsDataSource.tablePath`.
  List<String> get tables;

  /// Regions whose [sourceTables] [normalize] also gets for [region] (content
  /// the region has not released yet), in priority order.
  List<RegionCode> sourceRegions(RegionCode region) => const [];

  /// Files read from each source region.
  List<String> get sourceTables => tables;

  /// True: built only when the builder has a level directory for the region.
  bool get needsLevels => false;

  /// True: built only when the builder has the region's story scripts
  /// ([PackInput.scripts]).
  bool get needsScripts => false;

  /// Shard name to data. An unsharded pack returns one entry named ''.
  /// Shard names match `[a-z0-9_]*`.
  Map<String, T> normalize(PackInput input);

  Map<String, Object?> encode(T data);

  T decode(Map<String, Object?> json);
}

/// A registered placeholder that a later item replaces.
final class StubPackSpec extends PackSpec<Null> {
  const StubPackSpec(this.id);

  @override
  final String id;
  @override
  int get formatVersion => 0;
  @override
  bool get enabled => false;
  @override
  List<String> get tables => const [];
  @override
  Map<String, Null> normalize(PackInput input) => const {};
  @override
  Map<String, Object?> encode(Null data) => const {};
  @override
  Null decode(Map<String, Object?> json) => null;
}

/// What [PackSpec.normalize] works from.
final class PackInput {
  const PackInput({
    required this.region,
    required this.version,
    required this.tables,
    this.sources = const {},
    this.levels,
    this.scripts,
  });

  final RegionCode region;
  final DataVersion version;

  /// Decoded tables of [region], by file name.
  final Map<String, Map<String, Object?>> tables;

  /// Decoded tables of each source region, in priority order.
  final Map<RegionCode, PackSource> sources;

  /// The region's level files; null unless the spec has `needsLevels`.
  final LevelDirectory? levels;

  /// The region's story scripts; null unless the spec has `needsScripts`.
  final ScriptDirectory? scripts;
}

/// The tables of one source region of a [PackInput].
final class PackSource {
  const PackSource({required this.version, required this.tables});

  final DataVersion version;
  final Map<String, Map<String, Object?>> tables;
}

/// A region's `gamedata/levels` folder. The tool implements it with dart:io.
abstract interface class LevelDirectory {
  /// Level ids under [folder] (`obt/main`; all when empty): lower case,
  /// '/'-separated, without `.json`, sorted.
  Iterable<String> levelIds([String folder = '']);

  /// The decoded level file; null when it is absent or is not a JSON object.
  Map<String, Object?>? read(String levelId);
}

/// A region's `gamedata/story` folder. The tool implements it with dart:io.
abstract interface class ScriptDirectory {
  /// The text of `gamedata/story/<path>.txt`; null when there is none.
  String? read(String path);
}

/// The regions that release content before [region], nearest first: the same
/// rule as the unreleased operators (`tool/src/unreleased_operators.dart`).
List<RegionCode> aheadRegionsOf(RegionCode region) => switch (region) {
      RegionCode.cn => const [],
      RegionCode.en => const [RegionCode.cn],
      _ => const [RegionCode.en, RegionCode.cn],
    };

final _packIdPattern = RegExp(r'^[a-z][a-z0-9_]*$');
final _shardNamePattern = RegExp(r'^[a-z0-9_]*$');

/// Whether [id] can be a [PackSpec.id]: it becomes a file stem, a manifest
/// key and part of a cache key.
bool isValidPackId(String id) => _packIdPattern.hasMatch(id);

/// Whether [name] can be a shard name ('' is the unsharded pack).
bool isValidPackShard(String name) => _shardNamePattern.hasMatch(name);
