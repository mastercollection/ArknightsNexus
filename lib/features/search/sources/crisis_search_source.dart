import 'package:flutter/widgets.dart';

import '../../crisis/crisis_tool.dart';
import 'search_source.dart';

/// The seasons of the Hologram mode and the Contingency Contract, by name. A stub.
class CrisisSearchSource extends UnavailableSearchSource {
  const CrisisSearchSource();

  @override
  String get id => 'crisis';

  @override
  String get titleKey => 'crisis.tool.title';

  @override
  IconData get icon => crisisTool.icon;
}
