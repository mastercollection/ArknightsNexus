import 'package:intl/intl.dart';

import '../../domain/item.dart';

/// Upper bound of the owned-count editor (`items.vue`).
const maxOwnedCount = 9999999;

final _ownedCountFormatter = NumberFormat.decimalPattern();

/// Port of `formatOwnedCount` from `items.vue`; LMD keeps a compact K/M
/// notation from 1,000 up. Smaller LMD counts are written out so an empty
/// wallet reads "0" rather than "0.0K".
String formatOwnedCount(num count, [String? itemId]) {
  final normalized = count < 0 ? 0 : count.truncate();
  if (itemId != lmdItemId || normalized < 1000) {
    return _ownedCountFormatter.format(normalized);
  }
  if (normalized < 1000000) {
    return '${(normalized / 1000).toStringAsFixed(1)}K';
  }
  return '${(normalized / 1000000).toStringAsFixed(1)}M';
}

/// Port of `normalizeOwnedCountInput`: digits only, empty -> `0`, clamped.
String normalizeOwnedCountInput(String value) {
  final digitsOnly = value.replaceAll(RegExp(r'\D'), '');
  if (digitsOnly.isEmpty) {
    return '0';
  }
  final parsed = BigInt.parse(digitsOnly);
  final clamped =
      parsed > BigInt.from(maxOwnedCount) ? maxOwnedCount : parsed.toInt();
  return '$clamped';
}

/// Clamp used by `setOwnedCountDraftValue`.
int clampOwnedCount(num value) {
  final truncated = value.truncate();
  if (truncated < 0) {
    return 0;
  }
  return truncated > maxOwnedCount ? maxOwnedCount : truncated;
}

/// Hold-to-repeat step from `getHoldStep`.
int ownedCountHoldStep(Duration elapsed) {
  if (elapsed.inMilliseconds >= 3000) {
    return 10;
  }
  if (elapsed.inMilliseconds >= 1500) {
    return 5;
  }
  return 1;
}

/// JavaScript `String(number)` for counts that are usually integral.
String formatJsNumber(num value) {
  if (value == value.truncate()) {
    return '${value.truncate()}';
  }
  return '$value';
}

/// Penguin stage ids may carry a `_perm` suffix that the stage-code map omits.
String penguinStageLabel(String stageId, Map<String, String> stageCodeMap) {
  final normalized =
      stageId.replaceAll(RegExp(r'_perm$', caseSensitive: false), '');
  final direct = stageCodeMap[stageId];
  if (direct != null && direct.isNotEmpty) {
    return direct;
  }
  final fallback = stageCodeMap[normalized];
  if (fallback != null && fallback.isNotEmpty) {
    return fallback;
  }
  return stageId;
}

/// Lazy incremental rendering state from `useInfiniteSlice.ts`.
class InfiniteSlice {
  InfiniteSlice({required this.initialCount, required this.batchSize})
      : visibleCount = initialCount;

  final int initialCount;
  final int batchSize;
  int visibleCount;

  /// `reset()`: back to the first page for a new source list.
  void reset(int sourceLength) {
    visibleCount = initialCount < sourceLength ? initialCount : sourceLength;
  }

  /// `loadMore()`: returns whether anything was added.
  bool loadMore(int sourceLength) {
    if (visibleCount >= sourceLength) {
      return false;
    }
    final next = visibleCount + batchSize;
    visibleCount = next < sourceLength ? next : sourceLength;
    return true;
  }

  int visibleLength(int sourceLength) {
    return visibleCount < sourceLength ? visibleCount : sourceLength;
  }

  bool hasMore(int sourceLength) => visibleCount < sourceLength;
}

/// Kind of an item, derived from the game data: the item table has no
/// single field for it (`classifyType` is `MATERIAL` for chips, skill
/// summaries and class tokens alike), so the id families and `itemType`
/// decide. In the order the lists show them.
enum ItemKind {
  /// LMD, orundum, certificates and what else a shop takes for good.
  currency,

  /// Battle records (`itemType` CARD_EXP).
  exp,

  /// Skill summaries (`3301`…`3303`).
  skill,

  /// Module data block / data supplement (`mod_*`).
  module,

  /// Chips, dualchips and the chip catalyst (`32xx`, `32001`).
  chip,

  /// Elite / promotion materials (everything else that is a material).
  material,

  /// Class tokens (`tier<N>_<class>`).
  token,

  /// What raises the potential or the trust of one operator.
  operatorToken,

  /// Permits, tickets and vouchers.
  voucher,

  /// Packs and supply crates.
  pack,

  /// What restores sanity, and sanity itself.
  sanity,

  /// The currencies and tokens of an event.
  event,

  /// The furniture sets sold as one.
  furniture,

  /// Emotes, medals, keepsakes and the types this list does not know.
  other,
}

final _skillIdPattern = RegExp(r'^33\d\d$');
final _chipIdPattern = RegExp(r'^32\d+$');
final _tokenIdPattern = RegExp(r'^tier\d_');
final _operatorTokenPattern = RegExp(r'^(?:class_)?p_(char_\w+)$');
final _eventIdPattern = RegExp(r'^act\d+');
final _tierPattern = RegExp(r'(\d+)');

/// Shop currencies the table files as materials: purchase certificates and
/// the record fragments of the story archive.
const _currencyIds = {'4006', 'STORY_REVIEW_COIN'};

/// Kinds by `itemType`, for the types that are one kind as a whole.
///
/// The tables of KR, JP and EN write the newest types as numbers, which
/// their game client does not know by name yet; CN and TW name them.
const _kindByType = <String, ItemKind>{
  'GOLD': ItemKind.currency,
  'DIAMOND': ItemKind.currency,
  'DIAMOND_SHD': ItemKind.currency,
  'HGG_SHD': ItemKind.currency,
  'LGG_SHD': ItemKind.currency,
  'CLASSIC_SHD': ItemKind.currency,
  'EPGS_COIN': ItemKind.currency,
  'REP_COIN': ItemKind.currency,
  'LMTGS_COIN': ItemKind.currency,
  'CRS_SHOP_COIN': ItemKind.currency,
  'CRS_SHOP_COIN_V2': ItemKind.currency,
  'CRS_RUNE_COIN': ItemKind.currency,
  'RETRO_COIN': ItemKind.currency,
  'RL_COIN': ItemKind.currency,
  'SANDBOX_TOKEN': ItemKind.currency,
  'SOCIAL_PT': ItemKind.currency,
  'CARD_EXP': ItemKind.exp,
  'SO_CHAR_EXP': ItemKind.exp,
  '85': ItemKind.exp,
  'ACTIVITY_POTENTIAL': ItemKind.operatorToken,
  'VOUCHER_FULL_POTENTIAL': ItemKind.operatorToken,
  'FAVOR_ADD_ITEM': ItemKind.operatorToken,
  'ITEM_PACK': ItemKind.pack,
  // The supply crates: a random draw of materials.
  'VOUCHER_MGACHA': ItemKind.pack,
  'AP_BASE': ItemKind.sanity,
  'AP_GAMEPLAY': ItemKind.sanity,
  'AP_ITEM': ItemKind.sanity,
  'AP_SUPPLY': ItemKind.sanity,
  'ACTIVITY_COIN': ItemKind.event,
  'ACTIVITY_ITEM': ItemKind.event,
  'ET_STAGE': ItemKind.event,
  'UNI_COLLECTION': ItemKind.furniture,
  'RENAMING_CARD': ItemKind.voucher,
  'EXTERMINATION_AGENT': ItemKind.voucher,
  '86': ItemKind.voucher,
  '87': ItemKind.voucher,
  '88': ItemKind.voucher,
};

/// [ItemKind] of [item]; see the enum for the rules.
ItemKind itemKindOf(ItemEntry item) {
  final id = item.itemId;
  final itemType = item.itemType.toUpperCase();
  final byType = _kindByType[itemType];
  if (byType != null) {
    return byType;
  }
  if (_operatorTokenPattern.hasMatch(id)) {
    return ItemKind.operatorToken;
  }
  if (itemType == 'MATERIAL') {
    if (_currencyIds.contains(id)) {
      return ItemKind.currency;
    }
    if (_skillIdPattern.hasMatch(id)) {
      return ItemKind.skill;
    }
    if (id.startsWith('mod_')) {
      return ItemKind.module;
    }
    if (_chipIdPattern.hasMatch(id)) {
      return ItemKind.chip;
    }
    if (_tokenIdPattern.hasMatch(id)) {
      return ItemKind.token;
    }
    // The keys and warrants of some events are filed as materials.
    return _eventIdPattern.hasMatch(id) ? ItemKind.event : ItemKind.material;
  }
  if (itemType.contains('TKT') ||
      itemType.contains('VOUCHER') ||
      itemType.startsWith('CLASSIC_FES_PICK')) {
    return ItemKind.voucher;
  }
  return ItemKind.other;
}

/// The operator a token of the id family `p_char_…` is for; null for every
/// other item (the `item_extras` pack names the operator of a few more).
String? operatorIdOfToken(String itemId) =>
    _operatorTokenPattern.firstMatch(itemId)?.group(1);

/// Tier (1…6) from the rarity (`TIER_4` in the game data); 0 when unknown.
int itemTierOf(ItemEntry item) {
  final match = _tierPattern.firstMatch(item.rarity);
  return match == null ? 0 : int.parse(match.group(1)!);
}

/// The tier the pages show and filter by: 0 for a kind whose rarity says
/// nothing.
int itemShownTierOf(ItemEntry item, ItemKind kind) =>
    itemKindShowsTier(kind) ? itemTierOf(item) : 0;

/// Kinds whose list section is split into tier sub-sections (T6 first).
bool itemKindHasTierSections(ItemKind kind) =>
    kind == ItemKind.material ||
    kind == ItemKind.token ||
    kind == ItemKind.operatorToken;

/// Whether the detail header shows a tier chip: the rarity of LMD or an
/// emote says nothing.
bool itemKindShowsTier(ItemKind kind) =>
    kind != ItemKind.currency && kind != ItemKind.other;
