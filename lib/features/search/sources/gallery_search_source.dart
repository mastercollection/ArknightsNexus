import 'package:flutter/widgets.dart';

import '../../gallery/gallery_tool.dart';
import 'search_source.dart';

/// The groups of pictures, by name. A stub.
class GallerySearchSource extends UnavailableSearchSource {
  const GallerySearchSource();

  @override
  String get id => 'gallery';

  @override
  String get titleKey => 'gallery.tool.title';

  @override
  IconData get icon => galleryTool.icon;
}
