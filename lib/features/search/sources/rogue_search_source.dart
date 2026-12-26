import 'package:flutter/material.dart';

import 'search_source.dart';

/// Relics and encounters of Integrated Strategies. W3-ROGUE2 builds this source.
class RogueSearchSource extends UnavailableSearchSource {
  const RogueSearchSource();

  @override
  String get id => 'rogue';

  @override
  String get titleKey => 'rogue.tool.title';

  @override
  IconData get icon => Icons.casino_outlined;
}
