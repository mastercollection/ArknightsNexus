import 'package:flutter/widgets.dart';

import '../../ra/ra_tool.dart';
import 'search_source.dart';

/// What the seasons of Reclamation Algorithm have, by name. A stub.
class RaSearchSource extends UnavailableSearchSource {
  const RaSearchSource();

  @override
  String get id => 'ra';

  @override
  String get titleKey => 'ra.tool.title';

  @override
  IconData get icon => raTool.icon;
}
