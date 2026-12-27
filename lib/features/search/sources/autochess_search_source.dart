import 'package:flutter/widgets.dart';

import '../../autochess/autochess_tool.dart';
import 'search_source.dart';

/// Bonds, items and strategies of the Stronghold Protocol, by name. A stub.
class AutochessSearchSource extends UnavailableSearchSource {
  const AutochessSearchSource();

  @override
  String get id => 'autochess';

  @override
  String get titleKey => 'autochess.tool.title';

  @override
  IconData get icon => autochessTool.icon;
}
