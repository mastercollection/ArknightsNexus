import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Longest side of a picture: the largest texture some phones can draw to.
const _maxSide = 8192;

/// Renders the [RepaintBoundary] with [key] at [pixelRatio], lowered so the
/// picture stays under [maxPixels].
///
/// The boundary has to be on screen (an `Offstage` child is not painted) and
/// its images loaded: one that is still loading is drawn as its placeholder.
/// Give it a card built for the export (fixed width, no scroll view), not a
/// page, and a background of its own; what it leaves open is transparent.
Future<Uint8List> capturePng(
  GlobalKey key, {
  double pixelRatio = 2,
  int maxPixels = 16 * 1024 * 1024,
}) async {
  // A change made just before the call is not painted yet.
  if (WidgetsBinding.instance.hasScheduledFrame) {
    await WidgetsBinding.instance.endOfFrame;
  }
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || boundary.size.isEmpty) {
    throw StateError('capturePng needs a mounted RepaintBoundary with a size');
  }
  final image = await boundary.toImage(
    pixelRatio: _fittingRatio(boundary.size, pixelRatio, maxPixels),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

double _fittingRatio(Size size, double pixelRatio, int maxPixels) {
  var ratio = [
    pixelRatio,
    math.sqrt(maxPixels / (size.width * size.height)),
    _maxSide / size.longestSide,
  ].reduce(math.min);
  // Both sides are rounded up to whole pixels, which can pass the limit.
  while (
      (size.width * ratio).ceil() * (size.height * ratio).ceil() > maxPixels) {
    ratio *= 0.999;
  }
  return ratio;
}
