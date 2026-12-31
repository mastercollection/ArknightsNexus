import '../../../data_sources/region_code.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/rogue_mechanics.dart';
import 'rogue/rogue_mechanics_normalizer.dart';
import 'rogue/rogue_themes.dart';

/// The mechanics of each Integrated Strategies theme, one shard per theme id.
const rogueMechanicsPack = RogueMechanicsPackSpec();

final class RogueMechanicsPackSpec extends PackSpec<RogueMechanics> {
  const RogueMechanicsPackSpec();

  @override
  String get id => 'rogue_mechanics';

  @override
  int get formatVersion => 1;

  // 2: texts without space around them.
  // 3: the rewards of challenges and monthly squads.
  @override
  int get buildRevision => 3;

  @override
  List<String> get tables => const [rogueTopicTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, RogueMechanics> normalize(PackInput input) => {
        for (final (:topic, :theme, :ahead) in rogueThemesOf(input))
          topic.id: normalizeRogueMechanics(topic.id, theme, ahead: ahead),
      };

  @override
  Map<String, Object?> encode(RogueMechanics data) => data.toJson();

  @override
  RogueMechanics decode(Map<String, Object?> json) =>
      RogueMechanics.fromJson(json);
}
