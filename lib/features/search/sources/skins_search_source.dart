import 'package:flutter/widgets.dart';

import '../../skins/skins_tool.dart';
import 'search_source.dart';

/// The outfits, by name. A stub.
class SkinsSearchSource extends UnavailableSearchSource {
  const SkinsSearchSource();

  @override
  String get id => 'skins';

  @override
  String get titleKey => 'skins.tool.title';

  @override
  IconData get icon => skinsTool.icon;
}
