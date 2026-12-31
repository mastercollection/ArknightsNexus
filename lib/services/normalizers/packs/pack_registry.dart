import '../../../domain/packs/pack_spec.dart';
import 'archive_pack.dart';
import 'autochess_pack.dart';
import 'crisis_history_pack.dart';
import 'crisis_pack.dart';
import 'events_pack.dart';
import 'gacha_pack.dart';
import 'gallery_pack.dart';
import 'item_extras_pack.dart';
import 'level_index_pack.dart';
import 'medals_pack.dart';
import 'operator_extras_pack.dart';
import 'operator_forms_pack.dart';
import 'preview_pack.dart';
import 'ra_anchor_pack.dart';
import 'ra_sand_pack.dart';
import 'rogue_mechanics_pack.dart';
import 'rogue_pack.dart';
import 'search_index_pack.dart';
import 'skins_pack.dart';
import 'stories_pack.dart';
import 'story_cast_pack.dart';
import 'tower_pack.dart';
import 'voice_pack.dart';

/// Every data pack of the app, enabled or not. The site generator builds the
/// enabled ones for each region (`tool/src/pack_builder.dart`); the app loads
/// them through `PackService`.
///
/// A feature replaces its placeholder in its own `<id>_pack.dart`; this list
/// does not change for that.
const List<PackSpec<Object?>> nexusPackSpecs = [
  eventsPack,
  eventsMissionsPack,
  levelIndexPack,
  gachaPack,
  skinsPack,
  skinsTextPack,
  archivePack,
  voicePack,
  roguePack,
  rogueGuidePack,
  rogueEventsPack,
  towerPack,
  itemExtrasPack,
  previewPack,
  operatorFormsPack,
  storiesPack,
  galleryPack,
  crisisPack,
  raSandPack,
  raAnchorPack,
  rogueMechanicsPack,
  operatorExtrasPack,
  autochessPack,
  crisisHistoryPack,
  medalsPack,
  storyCastPack,
  searchIndexPack,
];
