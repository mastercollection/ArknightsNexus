import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/archive.dart';
import '../../../domain/packs/operator_extras.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/operator_extras_handbook.dart';
import '../game_text.dart';

/// Records and Paradox Simulations of the operators, in the shards of
/// [operatorPackShardOf].
const operatorExtrasPack = OperatorExtrasPackSpec();

const _handbookTable = 'handbook_info_table.json';

final class OperatorExtrasPackSpec extends PackSpec<OperatorExtrasShard> {
  const OperatorExtrasPackSpec();

  @override
  String get id => 'operator_extras';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_handbookTable];

  /// Records and simulations the region does not have yet, also those of
  /// operators it has.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, OperatorExtrasShard> normalize(PackInput input) {
    final records = <String, List<OperatorRecordSet>>{};
    final paradoxes = <String, OperatorParadox>{};
    final knownSets = <String>{};

    void add(Map<String, Map<String, Object?>> tables, String? source) {
      final table = _tableOf(tables);
      for (final MapEntry(key: id, value: sets) in table.records.entries) {
        final added = [
          for (final set in [...sets]..sort((a, b) => a.sort - b.sort))
            if (set.id.isNotEmpty && knownSets.add(set.id))
              _record(set, source),
        ];
        if (added.isNotEmpty) {
          (records[id] ??= []).addAll(added);
        }
      }
      for (final MapEntry(key: id, value: paradox) in table.paradoxes.entries) {
        if (paradox.levelId.isNotEmpty) {
          paradoxes.putIfAbsent(id, () => _paradox(paradox, source));
        }
      }
    }

    add(input.tables, null);
    // What two regions ahead have is taken from the first: nearest first.
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      add(source.tables, region.value);
    }

    final shards = {
      for (final shard in operatorPackShards) shard: <String, OperatorExtras>{},
    };
    for (final id in {...records.keys, ...paradoxes.keys}.toList()..sort()) {
      shards[operatorPackShardOf(id)]![id] = OperatorExtras(
        records: records[id] ?? const [],
        paradox: paradoxes[id],
      );
    }
    return {
      for (final MapEntry(:key, :value) in shards.entries)
        key: OperatorExtrasShard(operators: value),
    };
  }

  @override
  Map<String, Object?> encode(OperatorExtrasShard data) => data.toJson();

  @override
  OperatorExtrasShard decode(Map<String, Object?> json) =>
      OperatorExtrasShard.fromJson(json);
}

RawOperatorExtrasTable _tableOf(Map<String, Map<String, Object?>> tables) {
  final json = tables[_handbookTable];
  if (json == null) {
    throw const ParseFailure(
      '$_handbookTable is missing',
      source: _handbookTable,
    );
  }
  final table = RawOperatorExtrasTable.fromJson(json);
  // Every region has had both for years: without them the table has changed
  // its shape, and an empty pack must not replace a good one.
  if (table.records.isEmpty || table.paradoxes.isEmpty) {
    throw const ParseFailure(
      '$_handbookTable has no `handbookAvgList` or no `handbookStageData`',
      source: _handbookTable,
    );
  }
  return table;
}

OperatorRecordSet _record(RawOperatorRecordSet set, String? source) {
  final stories = [...set.stories]..sort((a, b) => a.sort - b.sort);
  return OperatorRecordSet(
    id: set.id,
    name: gameText(set.name).trim(),
    unlock: _unlock(set.unlocks),
    stories: [
      for (final story in stories)
        if (story.script.isNotEmpty)
          OperatorRecordStory(
            script: story.script,
            intro: gameText(story.intro).trim(),
          ),
    ],
    unreleasedSource: source,
  );
}

OperatorParadox _paradox(RawOperatorParadox paradox, String? source) {
  return OperatorParadox(
    stageId: paradox.stageId,
    levelId: paradox.levelId,
    name: gameText(paradox.name).trim(),
    description: _paragraphs(gameText(paradox.description)),
    unlock: _unlock(paradox.unlocks),
    rewards: [
      for (final reward in paradox.rewards)
        if (reward.id.isNotEmpty && reward.count > 0)
          (itemId: reward.id, count: reward.count.toInt()),
    ],
    unreleasedSource: source,
  );
}

/// The conditions in the table's order: elite and level, then trust.
///
/// [OperatorTextUnlock.ofTable] knows a promotion from elite 1 on; the
/// operators of three stars and less open these at elite 0, level 30.
List<OperatorTextUnlock> _unlock(List<RawOperatorExtrasUnlock> conditions) => [
      for (final condition in conditions)
        switch ((condition.type, condition.params)) {
          ('AWAKE', [final elite, final level])
              when int.tryParse(elite) == 0 && int.tryParse(level) != null =>
            OperatorTextUnlock.promotion(0, int.parse(level)),
          _ => OperatorTextUnlock.ofTable(condition.type, condition.params),
        },
    ];

/// [text] without the blanks its paragraphs are indented with.
String _paragraphs(String text) =>
    text.split('\n').map((line) => line.trim()).join('\n').trim();
