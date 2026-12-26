import 'raw_helpers.dart';

/// The recruitment texts of an operator in `character_table.json`.
class RawArchiveCharacter {
  const RawArchiveCharacter({
    this.itemUsage = '',
    this.itemDesc = '',
    this.tokenItemIds = const [],
    this.obtainable = true,
  });

  final String itemUsage;
  final String itemDesc;

  /// The items that raise the potential, the operator's own token first; a
  /// free operator of an event has a folder instead (`voucher_vigil`).
  final List<String> tokenItemIds;

  /// False for the reserve operators, whose contract has placeholder lines.
  final bool obtainable;

  factory RawArchiveCharacter.fromJson(Map<String, Object?> json) {
    return RawArchiveCharacter(
      itemUsage: rawString(json, 'itemUsage'),
      itemDesc: rawString(json, 'itemDesc'),
      tokenItemIds: [
        for (final key in const ['potentialItemId', 'activityPotentialItemId'])
          if (rawString(json, key) case final id when id.isNotEmpty) id,
      ],
      obtainable: json['isNotObtainable'] != true,
    );
  }

  static Map<String, RawArchiveCharacter> table(Map<String, Object?> json) =>
      rawMapOf(json, RawArchiveCharacter.fromJson);
}

/// Name and description of an item in `item_table.json`.
typedef RawArchiveItem = ({String name, String description});

Map<String, RawArchiveItem> rawArchiveItems(Map<String, Object?> json) =>
    rawMapOf(
      json['items'],
      (item) => (
        name: rawString(item, 'name'),
        description: rawString(item, 'description'),
      ),
    );

/// Whose a module of `uniequip_table.json` is, and its story.
typedef RawArchiveModule = ({String charId, String story});

/// `equipDict` by `uniEquipId`.
Map<String, RawArchiveModule> rawArchiveModules(Map<String, Object?> json) =>
    rawMapOf(
      json['equipDict'],
      (module) => (
        charId: rawString(module, 'charId'),
        story: rawString(module, 'uniEquipDesc'),
      ),
    );

/// `char_patch_table.json`: the other forms an operator can take, as
/// operator id to form id to the form's class (`WARRIOR`).
Map<String, Map<String, String>> rawArchiveForms(Map<String, Object?> json) {
  final forms = rawMapOf(
    json['patchChars'],
    (form) => rawString(form, 'profession'),
  );
  return {
    for (final MapEntry(:key, :value) in rawMap(json['infos']).entries)
      key: {
        for (final id in rawStringList(rawMap(value)['tmplIds']))
          if (id != key) id: forms[id] ?? '',
      },
  };
}
