import 'raw_helpers.dart';

/// `skin_table.json`, as far as the outfit packs read it.
class RawSkinsTable {
  const RawSkinsTable({this.skins = const {}, this.brands = const {}});

  /// Every skin row of an operator by its id: default art
  /// (`char_002_amiya#1`) and outfits (`char_002_amiya@winter#1`). The rows
  /// of tokens and devices are left out.
  final Map<String, RawSkin> skins;

  /// The outfit series by `brandId`.
  final Map<String, RawSkinBrand> brands;

  factory RawSkinsTable.fromJson(Map<String, Object?> json) {
    final skins = <String, RawSkin>{};
    for (final MapEntry(key: id, value: row)
        in rawMap(json['charSkins']).entries) {
      final skin = RawSkin.fromJson(id, rawMap(row));
      if (skin.charId.startsWith('char_')) {
        skins[id] = skin;
      }
    }
    return RawSkinsTable(
      skins: skins,
      brands: rawMapOf(json['brandList'], RawSkinBrand.fromJson),
    );
  }
}

/// One entry of `charSkins`.
class RawSkin {
  const RawSkin({
    required this.skinId,
    required this.charId,
    this.formId,
    this.avatarId = '',
    this.portraitId = '',
    this.dynIllustId,
    this.voiceId,
    this.name = '',
    this.groupId = '',
    this.groupName = '',
    this.drawers = const [],
    this.content = '',
    this.description = '',
    this.usage = '',
    this.obtainApproach = '',
    this.getTime = 0,
  });

  final String skinId;
  final String charId;

  /// `tmplId`: the form of an operator with several (Amiya).
  final String? formId;
  final String avatarId;
  final String portraitId;

  /// Set when the art has an animated version.
  final String? dynIllustId;

  /// Set when the outfit has its own voice lines.
  final String? voiceId;
  final String name;

  /// `ILLUST_<elite>` for default art, else the series of the outfit.
  final String groupId;
  final String groupName;
  final List<String> drawers;
  final String content;
  final String description;
  final String usage;
  final String obtainApproach;

  /// Release in the region, seconds since 1970; 0 for default art.
  final int getTime;

  /// Whether the row is an outfit and not the operator's own art.
  bool get isOutfit => skinId.contains('@');

  factory RawSkin.fromJson(String id, Map<String, Object?> json) {
    final display = rawMap(json['displaySkin']);
    return RawSkin(
      skinId: id,
      charId: rawString(json, 'charId'),
      formId: _nonEmpty(json['tmplId']),
      avatarId: rawString(json, 'avatarId'),
      portraitId: rawString(json, 'portraitId'),
      dynIllustId: _nonEmpty(json['dynIllustId']),
      voiceId: _nonEmpty(json['voiceId']),
      name: rawString(display, 'skinName').trim(),
      groupId: rawString(display, 'skinGroupId'),
      groupName: rawString(display, 'skinGroupName').trim(),
      drawers: _names(display['drawerList']),
      content: rawString(display, 'content'),
      description: rawString(display, 'description'),
      usage: rawString(display, 'usage'),
      obtainApproach: rawString(display, 'obtainApproach').trim(),
      getTime: rawInt(display, 'getTime'),
    );
  }
}

/// One entry of `brandList`: a series and the groups of its outfits.
class RawSkinBrand {
  const RawSkinBrand({
    required this.brandId,
    this.name = '',
    this.latinName = '',
    this.sortId = 0,
    this.groupIds = const [],
  });

  final String brandId;
  final String name;

  /// The name in Latin capitals, the same in every region.
  final String latinName;
  final int sortId;

  /// `skinGroupId` of the skins that belong to it.
  final List<String> groupIds;

  factory RawSkinBrand.fromJson(Map<String, Object?> json) {
    return RawSkinBrand(
      brandId: rawString(json, 'brandId'),
      name: rawString(json, 'brandName').trim(),
      latinName: rawString(json, 'brandCapitalName').trim(),
      sortId: rawInt(json, 'sortId'),
      groupIds: rawListOf(
        json['groupList'],
        (group) => rawString(group, 'skinGroupId'),
      ),
    );
  }
}

String? _nonEmpty(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

List<String> _names(Object? value) => [
      for (final name in rawStringList(value))
        if (name.trim().isNotEmpty) name.trim(),
    ];
