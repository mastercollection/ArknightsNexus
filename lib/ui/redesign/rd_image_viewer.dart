import 'package:flutter/material.dart';

import '../../data_sources/image_source.dart';

/// Full-window viewer with pinch, wheel and double-tap zoom. Opens only from
/// an explicit tap (decisions.md Q7).
Future<void> showRdImageViewer(
  BuildContext context, {
  required CachedImageKind kind,
  required String id,
  String? title,
  required String closeLabel,
}) {
  throw UnimplementedError();
}
