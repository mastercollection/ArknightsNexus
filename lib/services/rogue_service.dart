import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/providers.dart';
import '../data_sources/region_code.dart';
import '../domain/packs/rogue.dart';
import '../domain/packs/rogue_events.dart';
import '../domain/packs/rogue_guide.dart';
import '../domain/packs/rogue_mechanics.dart';
import 'normalizers/packs/rogue_mechanics_pack.dart';
import 'normalizers/packs/rogue_pack.dart';
import 'pack_service.dart';

/// The Integrated Strategies themes of a region, from its published packs.
///
/// Every method throws `PackUnavailableFailure` when a pack cannot be
/// loaded; `ToolFailureView` shows it. `PackService` keeps the decoded
/// packs, so calling these again costs nothing.
class RogueService {
  const RogueService(this._packs);

  final PackService _packs;

  /// The themes, the newest first.
  Future<RogueIndex> index(RegionCode region) => _packs.load(region, roguePack);

  /// The guide of [topicId] without its encounters.
  Future<RogueGuide> guide(RegionCode region, String topicId) =>
      _packs.load(region, rogueGuidePack, shard: topicId);

  /// The encounters of [topicId]; the largest part of a theme.
  Future<RogueEvents> events(RegionCode region, String topicId) =>
      _packs.load(region, rogueEventsPack, shard: topicId);

  /// What only [topicId] has, with its vouchers, tools, monthly squads and
  /// challenges.
  Future<RogueMechanics> mechanics(RegionCode region, String topicId) =>
      _packs.load(region, rogueMechanicsPack, shard: topicId);
}

final rogueServiceProvider = Provider<RogueService>((ref) {
  return RogueService(ref.watch(packServiceProvider));
});
