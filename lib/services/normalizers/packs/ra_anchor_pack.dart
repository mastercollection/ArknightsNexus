import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/ra_anchor.dart';
import '../../../raw_models/ra_anchor_table.dart';
import 'ra_anchor/ra_anchor_normalizer.dart';

/// Reclamation Algorithm, Relaunch Anchor; see [RaAnchorGuide].
const raAnchorPack = RaAnchorPackSpec();

const _table = 'sandbox_perm_table.json';

final class RaAnchorPackSpec extends PackSpec<RaAnchorGuide> {
  const RaAnchorPackSpec();

  @override
  String get id => 'ra_anchor';

  @override
  int get formatVersion => 1;

  // 2: shops, animals and the energy of the production line.
  @override
  int get buildRevision => 2;

  @override
  List<String> get tables => const [_table];

  /// The season's own block is only in the CN and TW tables, although it runs
  /// in every region. This is not unreleased content: CN stands in for a
  /// table the others lack, and only while they lack it.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => switch (region) {
        RegionCode.cn || RegionCode.tw => const [],
        _ => const [RegionCode.cn],
      };

  @override
  Map<String, RaAnchorGuide> normalize(PackInput input) {
    final json = input.tables[_table];
    if (json == null) {
      throw const ParseFailure('Missing table', source: _table);
    }
    final own = RawRaAnchorTable.fromJson(json);
    if (own.block case final block?) {
      return {
        '': normalizeRaAnchor(
          block,
          textRegion: input.region.value,
          items: own.items,
        ),
      };
    }
    for (final MapEntry(key: region, value: source) in input.sources.entries) {
      final table =
          RawRaAnchorTable.fromJson(source.tables[_table] ?? const {});
      if (table.block case final block?) {
        return {
          '': normalizeRaAnchor(
            block,
            textRegion: region.value,
            items: own.items,
            sourceItems: table.items,
          ),
        };
      }
    }
    throw const ParseFailure('No Relaunch Anchor block', source: _table);
  }

  @override
  Map<String, Object?> encode(RaAnchorGuide data) => data.toJson();

  @override
  RaAnchorGuide decode(Map<String, Object?> json) =>
      RaAnchorGuide.fromJson(json);
}
