import '../../../core/errors/app_failure.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/ra_sand.dart';
import '../../../raw_models/ra_sand_table.dart';
import 'ra_sand/ra_sand_events_normalizer.dart';
import 'ra_sand/ra_sand_items_normalizer.dart';
import 'ra_sand/ra_sand_regions_normalizer.dart';
import 'ra_sand/ra_sand_rift_normalizer.dart';

/// Reclamation Algorithm, Tales Within the Sand: one shard per
/// [RaSandShard], so that a page reads only the part it shows.
const raSandPack = RaSandPackSpec();

const _sandboxTable = 'sandbox_perm_table.json';

final class RaSandPackSpec extends PackSpec<RaSandPart> {
  const RaSandPackSpec();

  @override
  String get id => 'ra_sand';

  @override
  int get formatVersion => 1;

  // 2: texts without space around them.
  // 3: races, logistics, the monthly challenges and the effects in battle.
  // 4: without a number of the logistics nobody knows the meaning of.
  @override
  int get buildRevision => 4;

  @override
  List<String> get tables => const [_sandboxTable];

  @override
  Map<String, RaSandPart> normalize(PackInput input) {
    final json = input.tables[_sandboxTable];
    if (json == null) {
      throw const ParseFailure('Missing table', source: _sandboxTable);
    }
    final table = RawSandTable.fromJson(json);
    if (table.season == null || table.items.isEmpty) {
      throw const ParseFailure(
        'No season ${RawSandTable.topicId}',
        source: _sandboxTable,
      );
    }
    return {
      for (final part in [
        normalizeRaSandCatalogue(table),
        normalizeRaSandRegions(table),
        normalizeRaSandEvents(table),
        normalizeRaSandRift(table),
      ])
        part.shard.name: part,
    };
  }

  @override
  Map<String, Object?> encode(RaSandPart data) => data.encode();

  @override
  RaSandPart decode(Map<String, Object?> json) => RaSandPart.decode(json);
}
