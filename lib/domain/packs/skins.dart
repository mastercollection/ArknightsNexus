/// The `skins` pack of a region: every outfit, the operators' own art and
/// the outfit series. The long texts are in the `skins_text` pack.
final class SkinsData {
  SkinsData({
    this.brands = const [],
    this.outfits = const [],
    this.arts = const [],
  });

  /// The series in the game's order.
  final List<SkinBrand> brands;

  /// Newest first; the ones the region does not have yet among them, by the
  /// date of their own region.
  final List<Outfit> outfits;

  /// Default and elite art, an operator's together and in promotion order.
  final List<OperatorArt> arts;

  late final Map<String, SkinBrand> _brandById = {
    for (final brand in brands) brand.id: brand,
  };
  late final Map<String, Outfit> _outfitById = {
    for (final outfit in outfits) outfit.id: outfit,
  };
  late final Map<String, List<Outfit>> _outfitsByOperator = _group(
    outfits,
    (outfit) => outfit.operatorId,
  );
  late final Map<String, List<OperatorArt>> _artsByOperator = _group(
    arts,
    (art) => art.operatorId,
  );

  SkinBrand? brand(String brandId) => _brandById[brandId];
  Outfit? outfit(String outfitId) => _outfitById[outfitId];

  /// Newest first.
  List<Outfit> outfitsOf(String operatorId) =>
      _outfitsByOperator[operatorId] ?? const [];

  List<OperatorArt> artsOf(String operatorId) =>
      _artsByOperator[operatorId] ?? const [];

  static Map<String, List<T>> _group<T>(
    Iterable<T> entries,
    String Function(T entry) keyOf,
  ) {
    final groups = <String, List<T>>{};
    for (final entry in entries) {
      (groups[keyOf(entry)] ??= []).add(entry);
    }
    return groups;
  }

  factory SkinsData.fromJson(Map<String, Object?> json) => SkinsData(
        brands: _list(json['brands'], SkinBrand.fromJson),
        outfits: _list(json['outfits'], Outfit.fromJson),
        arts: _list(json['arts'], OperatorArt.fromJson),
      );

  Map<String, Object?> toJson() => {
        'brands': [for (final brand in brands) brand.toJson()],
        'outfits': [for (final outfit in outfits) outfit.toJson()],
        'arts': [for (final art in arts) art.toJson()],
      };
}

/// An outfit series (`brandId`: `epoque`, `summer`).
final class SkinBrand {
  const SkinBrand({required this.id, required this.name, this.latinName = ''});

  /// Also the id of its logo (`CachedImageKind.brandLogo`).
  final String id;
  final String name;

  /// The name in Latin letters every region uses (`CORAL COAST`).
  final String latinName;

  factory SkinBrand.fromJson(Map<String, Object?> json) => SkinBrand(
        id: json['id']! as String,
        name: json['name']! as String,
        latinName: json['latin'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        if (latinName.isNotEmpty) 'latin': latinName,
      };
}

/// What an outfit and an operator's own art have in common.
sealed class SkinArt {
  const SkinArt({
    required this.id,
    required this.operatorId,
    this.formProfession,
    this.artist = '',
    this.dynamicArt = false,
    this.unreleasedSource,
    String? avatarId,
    String? portraitId,
  })  : _avatarId = avatarId,
        _portraitId = portraitId;

  /// `skinId` of the skin table.
  final String id;

  /// The operator, also for a further form of one (`char_002_amiya` for
  /// `char_1001_amiya2`).
  final String operatorId;

  /// The class of the form it belongs to, when that is not the operator's
  /// first one (Amiya's `Guard` and `Medic`), as `OperatorSummary` has it.
  final String? formProfession;

  /// Illustrators, as the game credits them.
  final String artist;

  /// Whether the art moves in the game. The app shows the still.
  final bool dynamicArt;

  /// The region (`cn`) this comes from when the pack's own region does not
  /// have it yet; names are then in that region's language.
  final String? unreleasedSource;

  final String? _avatarId;
  final String? _portraitId;

  bool get isUnreleased => unreleasedSource != null;

  /// Id of `CachedImageKind.portrait`.
  String get avatarId => _avatarId ?? defaultAvatarId(id);

  /// Id of `CachedImageKind.portraitCard` and `CachedImageKind.fullArt`.
  String get portraitId => _portraitId ?? defaultPortraitId(id);

  /// The `portraitId` nearly every row has. The pack stores only another
  /// one, so nothing is composed for a row the table does not have.
  static String defaultPortraitId(String skinId) => skinId.contains('@')
      ? skinId.replaceFirst('@', '_')
      : skinId.replaceFirst('#', '_');

  /// The `avatarId` nearly every row has: the operator's for the art before
  /// a promotion.
  static String defaultAvatarId(String skinId) =>
      !skinId.contains('@') && skinId.endsWith('#1')
          ? skinId.substring(0, skinId.length - 2)
          : defaultPortraitId(skinId);

  Map<String, Object?> _baseJson() => {
        'id': id,
        'op': operatorId,
        if (formProfession != null) 'form': formProfession,
        if (artist.isNotEmpty) 'artist': artist,
        if (dynamicArt) 'dyn': true,
        if (unreleasedSource != null) 'src': unreleasedSource,
        if (avatarId != defaultAvatarId(id)) 'avatar': avatarId,
        if (portraitId != defaultPortraitId(id)) 'portrait': portraitId,
      };
}

/// An outfit.
final class Outfit extends SkinArt {
  const Outfit({
    required super.id,
    required super.operatorId,
    super.formProfession,
    super.artist,
    super.dynamicArt,
    super.unreleasedSource,
    super.avatarId,
    super.portraitId,
    required this.name,
    required this.brandId,
    required this.series,
    this.obtain = '',
    String? obtainGroup,
    required this.releasedAt,
    this.ownVoice = false,
    this.sales = const [],
  }) : _obtainGroup = obtainGroup;

  final String name;

  /// Its series; see [SkinsData.brand].
  final String brandId;

  /// The part of the series it came out in (`에포크/XXIX`).
  final String series;

  /// How it is obtained, in the game's words.
  final String obtain;
  final String? _obtainGroup;

  /// [obtain] in the words of the pack's own region: the same as [obtain],
  /// except for an unreleased outfit whose way the region has a name for.
  String get obtainGroup => _obtainGroup ?? obtain;

  /// Seconds since 1970, in the region it comes from.
  final int releasedAt;

  /// Whether the operator speaks other lines in it.
  final bool ownVoice;

  /// When the store sold it, oldest first: the first sale and the reruns the
  /// region's table still lists. Empty for an outfit the store never sold.
  final List<OutfitSale> sales;

  /// The sale running at [now] (seconds since 1970).
  OutfitSale? saleAt(int now) {
    for (final sale in sales) {
      if (sale.start <= now && now <= sale.end) {
        return sale;
      }
    }
    return null;
  }

  /// The first sale that starts after [now].
  OutfitSale? nextSaleAfter(int now) {
    for (final sale in sales) {
      if (sale.start > now) {
        return sale;
      }
    }
    return null;
  }

  /// Whether it was, or will be, on sale again. The tables have lost the
  /// first sale of some outfits: one that starts long after the release is a
  /// rerun although no earlier one is listed.
  bool get hasRerun =>
      sales.length > 1 ||
      (sales.isNotEmpty && sales.first.start - releasedAt > _firstSaleDelay);

  /// A month. In every region's tables the first listed sale starts within
  /// a day of the release or, where the first one is lost, more than half a
  /// year after it.
  static const _firstSaleDelay = 30 * 24 * 60 * 60;

  factory Outfit.fromJson(Map<String, Object?> json) => Outfit(
        id: json['id']! as String,
        operatorId: json['op']! as String,
        formProfession: json['form'] as String?,
        artist: json['artist'] as String? ?? '',
        dynamicArt: json['dyn'] as bool? ?? false,
        unreleasedSource: json['src'] as String?,
        avatarId: json['avatar'] as String?,
        portraitId: json['portrait'] as String?,
        name: json['name']! as String,
        brandId: json['brand']! as String,
        series: json['series']! as String,
        obtain: json['obtain'] as String? ?? '',
        obtainGroup: json['obtainAs'] as String?,
        releasedAt: json['at']! as int,
        ownVoice: json['voice'] as bool? ?? false,
        sales: [
          for (final sale in json['sales'] as List? ?? const [])
            OutfitSale(
              start: (sale as List)[0] as int,
              end: sale[1] as int,
            ),
        ],
      );

  Map<String, Object?> toJson() => {
        ..._baseJson(),
        'name': name,
        'brand': brandId,
        'series': series,
        if (obtain.isNotEmpty) 'obtain': obtain,
        if (obtainGroup != obtain) 'obtainAs': obtainGroup,
        'at': releasedAt,
        if (ownVoice) 'voice': true,
        if (sales.isNotEmpty)
          'sales': [
            for (final sale in sales) [sale.start, sale.end],
          ],
      };
}

/// A time an outfit is on sale; both ends in seconds since 1970, [end] being
/// the last second.
final class OutfitSale {
  const OutfitSale({required this.start, required this.end});

  final int start;
  final int end;

  @override
  bool operator ==(Object other) =>
      other is OutfitSale && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'OutfitSale($start, $end)';
}

/// An operator's own art: the one it comes with or that of a promotion.
final class OperatorArt extends SkinArt {
  const OperatorArt({
    required super.id,
    required super.operatorId,
    super.formProfession,
    super.artist,
    super.dynamicArt,
    super.unreleasedSource,
    super.avatarId,
    super.portraitId,
    required this.elite,
  });

  /// The promotion that unlocks it: 0, 1 (Amiya only) or 2.
  final int elite;

  factory OperatorArt.fromJson(Map<String, Object?> json) => OperatorArt(
        id: json['id']! as String,
        operatorId: json['op']! as String,
        formProfession: json['form'] as String?,
        artist: json['artist'] as String? ?? '',
        dynamicArt: json['dyn'] as bool? ?? false,
        unreleasedSource: json['src'] as String?,
        avatarId: json['avatar'] as String?,
        portraitId: json['portrait'] as String?,
        elite: json['elite'] as int? ?? 0,
      );

  Map<String, Object?> toJson() => {
        ..._baseJson(),
        if (elite != 0) 'elite': elite,
      };
}

/// The `skins_text` pack: the texts of an outfit's page by outfit id.
final class SkinTextsData {
  const SkinTextsData({this.texts = const {}});

  final Map<String, OutfitText> texts;

  factory SkinTextsData.fromJson(Map<String, Object?> json) => SkinTextsData(
        texts: {
          for (final MapEntry(:key, :value)
              in (json['texts']! as Map<String, Object?>).entries)
            key: OutfitText.fromJson(value! as Map<String, Object?>),
        },
      );

  Map<String, Object?> toJson() => {
        'texts': {
          for (final MapEntry(:key, :value) in texts.entries)
            key: value.toJson(),
        },
      };
}

/// What the game writes about an outfit. [content] has the game's colour
/// markup.
final class OutfitText {
  const OutfitText({this.usage = '', this.content = '', this.description = ''});

  /// One line on what the outfit is.
  final String usage;

  /// The text of its series.
  final String content;

  /// What someone has to say about it.
  final String description;

  bool get isEmpty => usage.isEmpty && content.isEmpty && description.isEmpty;

  factory OutfitText.fromJson(Map<String, Object?> json) => OutfitText(
        usage: json['usage'] as String? ?? '',
        content: json['content'] as String? ?? '',
        description: json['desc'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
        if (usage.isNotEmpty) 'usage': usage,
        if (content.isNotEmpty) 'content': content,
        if (description.isNotEmpty) 'desc': description,
      };
}

List<T> _list<T>(Object? json, T Function(Map<String, Object?> json) of) => [
      for (final entry in json as List? ?? const [])
        of(entry as Map<String, Object?>),
    ];
