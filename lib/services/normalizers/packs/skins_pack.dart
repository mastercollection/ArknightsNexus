import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../domain/packs/skins.dart';
import '../../../raw_models/skins_patch_table.dart';
import '../../../raw_models/skins_shop_table.dart';
import '../../../raw_models/skins_skin_table.dart';
import '../operator_normalizer.dart' show humanizeProfession;

/// The outfits of a region; see [SkinsData].
const skinsPack = SkinsPackSpec();

/// The long texts of the outfits: most of the data, and only an outfit's
/// page reads them.
const skinsTextPack = SkinsTextPackSpec();

const _skinTable = 'skin_table.json';
const _shopTable = 'shop_client_table.json';
const _patchTable = 'char_patch_table.json';

final class SkinsPackSpec extends PackSpec<SkinsData> {
  const SkinsPackSpec();

  @override
  String get id => 'skins';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_skinTable, _shopTable, _patchTable];

  /// Outfits the region does not have yet come from the regions ahead.
  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, SkinsData> normalize(PackInput input) =>
      {'': _SkinsNormalizer(input).build()};

  @override
  Map<String, Object?> encode(SkinsData data) => data.toJson();

  @override
  SkinsData decode(Map<String, Object?> json) => SkinsData.fromJson(json);
}

final class SkinsTextPackSpec extends PackSpec<SkinTextsData> {
  const SkinsTextPackSpec();

  @override
  String get id => 'skins_text';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_skinTable];

  @override
  List<RegionCode> sourceRegions(RegionCode region) => aheadRegionsOf(region);

  @override
  Map<String, SkinTextsData> normalize(PackInput input) {
    final texts = <String, OutfitText>{};
    for (final tables in [
      input.tables,
      for (final source in input.sources.values) source.tables,
    ]) {
      for (final skin in _skinsOf(tables).skins.values) {
        if (!skin.isOutfit || texts.containsKey(skin.skinId)) {
          continue;
        }
        final text = OutfitText(
          usage: _cleanText(skin.usage),
          content: _cleanText(skin.content),
          description: _cleanText(skin.description),
        );
        if (!text.isEmpty) {
          texts[skin.skinId] = text;
        }
      }
    }
    return {'': SkinTextsData(texts: texts)};
  }

  @override
  Map<String, Object?> encode(SkinTextsData data) => data.toJson();

  @override
  SkinTextsData decode(Map<String, Object?> json) =>
      SkinTextsData.fromJson(json);
}

RawSkinsTable _skinsOf(Map<String, Map<String, Object?>> tables) {
  final json = tables[_skinTable];
  if (json == null || json['charSkins'] is! Map) {
    throw const ParseFailure(
      'skin_table.json has no `charSkins`',
      source: _skinTable,
    );
  }
  return RawSkinsTable.fromJson(json);
}

final _italics = RegExp('</?i>');

/// Five JP texts write the space inside a colour tag as a no-break one,
/// which the markup parser does not read, and an EN one has HTML italics.
String _cleanText(String text) => text
    .replaceAll('<color\u00a0name=', '<color name=')
    .replaceAll(_italics, '')
    .trim();

/// The tables of one region.
final class _RegionTables {
  _RegionTables(Map<String, Map<String, Object?>> tables, this.source)
      : skins = _skinsOf(tables),
        shop = RawSkinsShopTable.fromJson(tables[_shopTable] ?? const {}),
        forms = rawSkinsFormProfessions(tables[_patchTable] ?? const {});

  /// Null for the pack's own region.
  final RegionCode? source;
  final RawSkinsTable skins;
  final RawSkinsShopTable shop;
  final Map<String, String> forms;

  late final Map<String, List<RawSkinSale>> salesBySkin = () {
    final sales = <String, List<RawSkinSale>>{};
    for (final sale in shop.sales) {
      (sales[sale.skinId] ??= []).add(sale);
    }
    return sales;
  }();

  late final Map<String, String> brandOfGroup = {
    for (final brand in skins.brands.values)
      for (final groupId in brand.groupIds) groupId: brand.brandId,
  };
}

const _day = 24 * 60 * 60;

/// 2090-01-01: the tables write 2098 for a sale without a date.
const _noDate = 3786912000;

/// `ILLUST_2`: the group of the art of Elite 2.
final _eliteGroup = RegExp(r'^ILLUST_(\d+)$');

final class _SkinsNormalizer {
  _SkinsNormalizer(PackInput input)
      : regions = [
          _RegionTables(input.tables, null),
          for (final MapEntry(key: region, value: source)
              in input.sources.entries)
            _RegionTables(source.tables, region),
        ];

  /// The pack's own region, then the ones ahead of it, nearest first.
  final List<_RegionTables> regions;

  SkinsData build() {
    final brands = <String, RawSkinBrand>{};
    final outfits = <String, Outfit>{};
    final arts = <String, OperatorArt>{};
    for (final (index, region) in regions.indexed) {
      for (final MapEntry(:key, :value) in region.skins.brands.entries) {
        brands.putIfAbsent(key, () => value);
      }
      final obtainNames =
          index == 0 ? const <String, String>{} : _obtainNames(region);
      for (final skin in region.skins.skins.values) {
        if (skin.isOutfit) {
          outfits.putIfAbsent(
            skin.skinId,
            () => _outfit(skin, index, obtainNames),
          );
        } else {
          arts.putIfAbsent(skin.skinId, () => _art(skin, region));
        }
      }
    }
    return SkinsData(
      brands: [
        for (final brand
            in brands.values.toList()
              ..sort((a, b) => a.sortId.compareTo(b.sortId)))
          SkinBrand(
            id: brand.brandId,
            name: brand.name,
            latinName: brand.latinName,
          ),
      ],
      outfits: outfits.values.toList()
        ..sort((a, b) {
          final byDate = b.releasedAt.compareTo(a.releasedAt);
          return byDate != 0 ? byDate : a.id.compareTo(b.id);
        }),
      arts: arts.values.toList()
        ..sort((a, b) {
          final byOperator = a.operatorId.compareTo(b.operatorId);
          if (byOperator != 0) {
            return byOperator;
          }
          final byElite = a.elite.compareTo(b.elite);
          return byElite != 0 ? byElite : a.id.compareTo(b.id);
        }),
    );
  }

  Outfit _outfit(
    RawSkin skin,
    int regionIndex,
    Map<String, String> obtainNames,
  ) {
    final region = regions[regionIndex];
    return Outfit(
      id: skin.skinId,
      operatorId: skin.charId,
      formProfession: _formProfession(skin, region),
      artist: _artistOf(skin),
      dynamicArt: skin.dynIllustId != null,
      unreleasedSource: region.source?.value,
      avatarId: _idOrNull(skin.avatarId),
      portraitId: _idOrNull(skin.portraitId),
      name: skin.name,
      brandId: region.brandOfGroup[skin.groupId] ?? '',
      series: skin.groupName,
      obtain: skin.obtainApproach,
      obtainGroup: obtainNames[skin.obtainApproach],
      releasedAt: skin.getTime,
      ownVoice: skin.voiceId != null,
      sales: _salesOf(skin, regionIndex),
    );
  }

  OperatorArt _art(RawSkin skin, _RegionTables region) {
    return OperatorArt(
      id: skin.skinId,
      operatorId: skin.charId,
      formProfession: _formProfession(skin, region),
      artist: _artistOf(skin),
      dynamicArt: skin.dynIllustId != null,
      unreleasedSource: region.source?.value,
      avatarId: _idOrNull(skin.avatarId),
      portraitId: _idOrNull(skin.portraitId),
      elite: int.parse(_eliteGroup.firstMatch(skin.groupId)?[1] ?? '0'),
    );
  }

  /// What the pack's own region calls each way to obtain an outfit in
  /// [region]: read off the outfits both have, where one text of [region]
  /// can stand for two of the own region; the commoner one wins.
  Map<String, String> _obtainNames(_RegionTables region) {
    final counts = <String, Map<String, int>>{};
    for (final own in regions.first.skins.skins.values) {
      final other = region.skins.skins[own.skinId];
      if (other != null &&
          own.obtainApproach.isNotEmpty &&
          other.obtainApproach.isNotEmpty) {
        (counts[other.obtainApproach] ??= {})
            .update(own.obtainApproach, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return {
      for (final MapEntry(key: text, value: names) in counts.entries)
        text: names.entries.reduce((a, b) => b.value > a.value ? b : a).key,
    };
  }

  /// The times the store sold [skin], merged where the shop's two lists
  /// overlap or one sale continues another.
  List<OutfitSale> _salesOf(RawSkin skin, int regionIndex) {
    final own = [
      for (final sale
          in regions[regionIndex].salesBySkin[skin.skinId] ?? const [])
        if (sale.start > 0 &&
            sale.start < _noDate &&
            sale.end > sale.start &&
            // A region's table still has sales from before the outfit was
            // out there: those of the region it was taken over from.
            sale.start >= skin.getTime - _day &&
            !_isTakenOver(skin, sale, regionIndex))
          sale,
    ]..sort((a, b) => a.start.compareTo(b.start));

    final sales = <OutfitSale>[];
    for (final sale in own) {
      final last = sales.lastOrNull;
      if (last != null && sale.start <= last.end + _day) {
        if (sale.end > last.end) {
          sales.last = OutfitSale(start: last.start, end: sale.end);
        }
      } else {
        sales.add(OutfitSale(start: sale.start, end: sale.end));
      }
    }
    return sales;
  }

  /// Whether [sale] is a leftover of a region ahead: that region had the
  /// outfit well before and sold the very same goods on the same day. The
  /// tables list such a rerun twice, once with each region's date.
  bool _isTakenOver(RawSkin skin, RawSkinSale sale, int regionIndex) {
    final goodsId = sale.goodsId;
    if (goodsId == null || goodsId.isEmpty) {
      return false;
    }
    for (final ahead in regions.skip(regionIndex + 1)) {
      final original = ahead.skins.skins[skin.skinId];
      if (original == null || original.getTime > skin.getTime - 7 * _day) {
        continue;
      }
      for (final other in ahead.salesBySkin[skin.skinId] ?? const []) {
        if (other.goodsId == goodsId &&
            (other.start - sale.start).abs() <= _day * 3 ~/ 2) {
          return true;
        }
      }
    }
    return false;
  }
}

String? _idOrNull(String id) => id.isEmpty ? null : id;

String _artistOf(RawSkin skin) => skin.drawers.join(', ');

/// The class of the form [skin] belongs to, by the name the operator data
/// uses; null for the first form.
String? _formProfession(RawSkin skin, _RegionTables region) {
  final profession = region.forms[skin.formId] ?? '';
  return profession.isEmpty ? null : humanizeProfession(profession);
}
