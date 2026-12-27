/// Image source descriptor logic ported from the Tauri implementation in
/// `src/services/operators.ts`. It maps a logical image request (kind + id)
/// to the cache-relative storage paths and the remote candidate URLs used to
/// download the asset.
library;

const String imageRemoteBaseUrl =
    'https://raw.githubusercontent.com/fexli/ArknightsResource/refs/heads/main';

/// The categories of images cached by the app.
enum CachedImageKind {
  portrait,
  moduleEquip,
  moduleType,
  skillIcon,
  itemIcon,
  enemyIcon,

  /// Half-body card (`charpor/<id>.png`, 180x360, about 130 KB). The id is a
  /// portrait id with its phase suffix, such as `char_002_amiya_1`.
  portraitCard,

  /// Map preview of a stage (`mapreview/<stageId>.png`, 512x286, about
  /// 200 KB). Stage ids with `#` have no preview and are rejected as unsafe.
  mapPreview,

  /// Full illustration of an outfit or of an operator's default art. The id
  /// is the `portraitId` of a skin row, `#` and `+` included. First the
  /// 1024 px copy (`charpack/<id>b.png`, about 1 MB), which nearly every
  /// art has, then the original (`charpack/<id>.png`, up to 9 MB).
  fullArt,

  /// Brand logo of an outfit series (`kvimg/brand_<id>.png`, 512x151), by
  /// `brandId`.
  brandLogo,

  /// Medal (`medal/<id>.png`), by `medalId`.
  medalIcon,

  /// Integrated Strategies item (`rogueitem/<id>.png`), by the item's
  /// `iconId`. Relics, tools, totems, fragments and scraps have one; squads,
  /// capsules and features do not.
  rogueItemIcon,

  /// Story illustration (`avgs/<id>.png`, or `avgs/bg/<id>.png` for the few
  /// that are backgrounds; up to 2 MB), by `cgId`. A handful are missing
  /// upstream, which is a normal state.
  storyImage,
}

/// Folders of the large images that share the disk budget of the file cache
/// (`DartImageCacheService`): full arts, story images and map previews.
const budgetedImageDirectories = {
  'images/full_art',
  'images/story',
  'images/map_previews',
};

/// A request to resolve a cached image.
class ImageRequest {
  const ImageRequest({
    required this.kind,
    required this.id,
    this.forceRefresh = false,
  });

  final CachedImageKind kind;
  final String id;
  final bool forceRefresh;

  /// Stable cache key matching the Tauri `getImageCacheKey` behavior.
  String get cacheKey => '${kind.name}:${id.trim()}';
}

/// Resolved storage paths and remote candidate URLs for an image.
class ImageDescriptor {
  const ImageDescriptor({
    required this.parentRelativePath,
    required this.relativePath,
    required this.partRelativePath,
    required this.candidateUrls,
  });

  final String parentRelativePath;
  final String relativePath;
  final String partRelativePath;
  final List<String> candidateUrls;
}

final RegExp _allowedImageId = RegExp(r'^[\w.\-\[\]]+$');
final RegExp _rogueItemStage = RegExp(r'_[abc]$');
final RegExp _bareOperatorId = RegExp(r'^char_\d+_[a-z0-9]+$');

/// Validates and trims an image id. Returns `null` when the id is unsafe to use
/// in a file path or URL, matching the Tauri `normalizeImageId` checks.
String? normalizeImageId(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty ||
      normalized.contains('/') ||
      normalized.contains('\\') ||
      normalized.contains('..')) {
    return null;
  }

  if (!_allowedImageId.hasMatch(normalized)) {
    return null;
  }

  return normalized;
}

/// [normalizeImageId] for the kinds named by a skin row's ids
/// (`char_311_mudrok_summer#6`, `char_002_amiya_1+`): upstream writes the
/// `#` as `_` in its file names and keeps the `+`.
String? _normalizeSkinImageId(String value) {
  final id = value.trim().replaceAll('#', '_');
  return normalizeImageId(id.replaceAll('+', '_')) == null ? null : id;
}

/// The only character of a normalized id that a URL cannot carry as it is:
/// a server may read a bare `+` as a space.
String _urlId(String id) => id.replaceAll('+', '%2B');

String _imageFileName(String id) => '$id.png';

/// Builds the descriptor for a [kind]/[id] pair, or `null` when the id is
/// invalid. Mirrors the Tauri `buildImageDescriptor` function.
ImageDescriptor? buildImageDescriptor(CachedImageKind kind, String id) {
  final normalizedId = switch (kind) {
    CachedImageKind.portrait ||
    CachedImageKind.portraitCard ||
    CachedImageKind.fullArt =>
      _normalizeSkinImageId(id),
    _ => normalizeImageId(id),
  };
  if (normalizedId == null) {
    return null;
  }

  switch (kind) {
    case CachedImageKind.portrait:
      return ImageDescriptor(
        parentRelativePath: 'images/portraits',
        relativePath: 'images/portraits/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/portraits/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/avatar/ASSISTANT/${_urlId(normalizedId)}.png',
          // A form of an operator may have the picture of elite 2 alone:
          // `char_1037_amiya3` is only there as `char_1037_amiya3_2`.
          if (_bareOperatorId.hasMatch(normalizedId))
            '$imageRemoteBaseUrl/avatar/ASSISTANT/${normalizedId}_2.png',
        ],
      );
    case CachedImageKind.moduleEquip:
      final resolvedId =
          normalizedId.toLowerCase() == 'original' ? 'default' : normalizedId;
      return ImageDescriptor(
        parentRelativePath: 'images/modules/equip',
        relativePath: 'images/modules/equip/${_imageFileName(resolvedId)}',
        partRelativePath:
            'images/modules/equip/${_imageFileName(resolvedId)}.part',
        candidateUrls: ['$imageRemoteBaseUrl/equip/$resolvedId.png'],
      );
    case CachedImageKind.skillIcon:
      return ImageDescriptor(
        parentRelativePath: 'images/skills',
        relativePath: 'images/skills/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/skills/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/skills/skill_icon_$normalizedId.png',
        ],
      );
    case CachedImageKind.itemIcon:
      return ImageDescriptor(
        parentRelativePath: 'images/items',
        relativePath: 'images/items/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/items/${_imageFileName(normalizedId)}.part',
        candidateUrls: ['$imageRemoteBaseUrl/items/$normalizedId.png'],
      );
    case CachedImageKind.enemyIcon:
      return ImageDescriptor(
        parentRelativePath: 'images/enemies',
        relativePath: 'images/enemies/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/enemies/${_imageFileName(normalizedId)}.part',
        candidateUrls: ['$imageRemoteBaseUrl/enemy/$normalizedId.png'],
      );
    case CachedImageKind.portraitCard:
      return ImageDescriptor(
        parentRelativePath: 'images/portrait_cards',
        relativePath: 'images/portrait_cards/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/portrait_cards/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/charpor/${_urlId(normalizedId)}.png',
          // The cards of one outfit series (`ambienceSynesthesia`) are
          // stored in lower case.
          if (normalizedId.toLowerCase() != normalizedId)
            '$imageRemoteBaseUrl/charpor/'
                '${_urlId(normalizedId.toLowerCase())}.png',
        ],
      );
    case CachedImageKind.mapPreview:
      return ImageDescriptor(
        parentRelativePath: 'images/map_previews',
        relativePath: 'images/map_previews/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/map_previews/${_imageFileName(normalizedId)}.part',
        candidateUrls: ['$imageRemoteBaseUrl/mapreview/$normalizedId.png'],
      );
    case CachedImageKind.fullArt:
      return ImageDescriptor(
        parentRelativePath: 'images/full_art',
        relativePath: 'images/full_art/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/full_art/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/charpack/${_urlId(normalizedId)}b.png',
          '$imageRemoteBaseUrl/charpack/${_urlId(normalizedId)}.png',
        ],
      );
    case CachedImageKind.brandLogo:
      return ImageDescriptor(
        parentRelativePath: 'images/brands',
        relativePath: 'images/brands/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/brands/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/kvimg/brand_$normalizedId.png',
        ],
      );
    case CachedImageKind.medalIcon:
      return ImageDescriptor(
        parentRelativePath: 'images/medals',
        relativePath: 'images/medals/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/medals/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/medal/$normalizedId.png',
        ],
      );
    case CachedImageKind.rogueItemIcon:
      return ImageDescriptor(
        parentRelativePath: 'images/rogue_items',
        relativePath: 'images/rogue_items/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/rogue_items/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/rogueitem/$normalizedId.png',
          // Stages of one item (`..._a`, `..._b`, `..._c`) may share the
          // picture of the item.
          if (_rogueItemStage.hasMatch(normalizedId))
            '$imageRemoteBaseUrl/rogueitem/'
                '${normalizedId.replaceFirst(_rogueItemStage, '')}.png',
        ],
      );
    case CachedImageKind.storyImage:
      return ImageDescriptor(
        parentRelativePath: 'images/story',
        relativePath: 'images/story/${_imageFileName(normalizedId)}',
        partRelativePath: 'images/story/${_imageFileName(normalizedId)}.part',
        candidateUrls: [
          '$imageRemoteBaseUrl/avgs/$normalizedId.png',
          '$imageRemoteBaseUrl/avgs/bg/$normalizedId.png',
        ],
      );
    case CachedImageKind.moduleType:
      final uppercaseId = normalizedId.toUpperCase();
      return ImageDescriptor(
        parentRelativePath: 'images/modules/type',
        relativePath: 'images/modules/type/${_imageFileName(normalizedId)}',
        partRelativePath:
            'images/modules/type/${_imageFileName(normalizedId)}.part',
        candidateUrls: uppercaseId == normalizedId
            ? ['$imageRemoteBaseUrl/equipt/$normalizedId.png']
            : [
                '$imageRemoteBaseUrl/equipt/$normalizedId.png',
                '$imageRemoteBaseUrl/equipt/$uppercaseId.png',
              ],
      );
  }
}
