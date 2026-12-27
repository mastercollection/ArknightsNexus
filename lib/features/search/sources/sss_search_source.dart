import 'package:flutter/widgets.dart';

import '../../sss/sss_tool.dart';
import 'search_source.dart';

/// The areas of Stationary Security Service, by name. A stub.
class SssSearchSource extends UnavailableSearchSource {
  const SssSearchSource();

  @override
  String get id => 'sss';

  @override
  String get titleKey => 'sss.tool.title';

  @override
  IconData get icon => sssTool.icon;
}
