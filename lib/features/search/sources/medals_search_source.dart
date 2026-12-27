import 'package:flutter/widgets.dart';

import '../../medals/medals_tool.dart';
import 'search_source.dart';

/// The medals, by name and set. A stub.
class MedalsSearchSource extends UnavailableSearchSource {
  const MedalsSearchSource();

  @override
  String get id => 'medals';

  @override
  String get titleKey => 'medals.tool.title';

  @override
  IconData get icon => medalsTool.icon;
}
