import '../../domain/packs/gallery.dart';

/// An illustration a search found, with the story it belongs to.
typedef GalleryHit = ({GalleryGroup group, GalleryIllustration illustration});

/// What a search of the gallery found, in the gallery's order.
final class GalleryMatches {
  const GalleryMatches({
    this.groups = const [],
    this.illustrations = const [],
  });

  /// The stories whose name, chapter or storyline matches.
  final List<GalleryGroup> groups;
  final List<GalleryHit> illustrations;

  bool get isEmpty => groups.isEmpty && illustrations.isEmpty;
}

/// [text] as the gallery compares it: lower case, with runs of white space
/// (also the no-break one) as one space.
String galleryNeedle(String text) =>
    text.replaceAll(_whitespace, ' ').trim().toLowerCase();

final _whitespace = RegExp(r'[\s\u00a0]+');

/// The stories and illustrations that have every word of [query].
///
/// An illustration is found by its title, its episode and, with [captions],
/// its caption. A page that hides the captions must not search them: the
/// result would tell what they say. [chapterNames] are the names a chapter is
/// found by.
GalleryMatches searchGallery(
  GalleryData data,
  String query, {
  required bool captions,
  required Iterable<String> Function(GalleryGroup group) chapterNames,
}) {
  final words = galleryNeedle(query).split(' ');
  bool matches(Iterable<String?> texts) {
    final text = galleryNeedle(texts.nonNulls.join('\n'));
    return words.every(text.contains);
  }

  final groups = <GalleryGroup>[];
  final illustrations = <GalleryHit>[];
  for (final line in data.lines) {
    for (final group in line.groups) {
      if (matches([line.name, group.name, ...chapterNames(group)])) {
        groups.add(group);
      }
      for (final illustration in group.illustrations) {
        final episode = illustration.episode;
        if (matches([
          illustration.title,
          episode?.code,
          episode?.name,
          if (captions) illustration.caption,
        ])) {
          illustrations.add((group: group, illustration: illustration));
        }
      }
    }
  }
  return GalleryMatches(groups: groups, illustrations: illustrations);
}
