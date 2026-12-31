import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'rd_tokens.dart';

/// A one-line strip (tabs, chips) wider than its place. An end with more
/// behind it fades out and has a chevron that scrolls on: a label cut at the
/// edge of the window alone does not say that there is more, and a mouse
/// without a horizontal wheel could not reach it. The strip can be dragged
/// with a mouse too.
class RdScrollStrip extends StatefulWidget {
  const RdScrollStrip({
    required this.child,
    required this.background,
    this.scrollKey,
    super.key,
  });

  final Widget child;

  /// The surface behind the strip, which its ends fade to.
  final Color background;
  final Key? scrollKey;

  /// Key of the chevron at the end (`true`) or the start of the strip.
  static Key chevronKey({required bool end}) =>
      ValueKey('rd-scroll-strip-${end ? 'end' : 'start'}');

  @override
  State<RdScrollStrip> createState() => _RdScrollStripState();
}

class _RdScrollStripState extends State<RdScrollStrip> {
  final _controller = ScrollController();
  bool _before = false;
  bool _after = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _update(ScrollMetrics metrics) {
    // Half a pixel off either end is the end.
    final before = metrics.extentBefore > 0.5;
    final after = metrics.extentAfter > 0.5;
    if (before == _before && after == _after) {
      return;
    }
    // The metrics may arrive while the frame lays out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _before = before;
          _after = after;
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _page(int direction) {
    final position = _controller.position;
    _controller.animateTo(
      (position.pixels + direction * position.viewportDimension * 0.7)
          .clamp(position.minScrollExtent, position.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            _update(notification.metrics);
            return false;
          },
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (notification) {
              _update(notification.metrics);
              return false;
            },
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                scrollbars: false,
                dragDevices: PointerDeviceKind.values.toSet(),
              ),
              child: SingleChildScrollView(
                key: widget.scrollKey,
                controller: _controller,
                scrollDirection: Axis.horizontal,
                child: widget.child,
              ),
            ),
          ),
        ),
        if (_before) _end(end: false),
        if (_after) _end(end: true),
      ],
    );
  }

  Widget _end({required bool end}) {
    final background = widget.background;
    return Positioned(
      top: 0,
      bottom: 0,
      left: end ? null : 0,
      right: end ? 0 : null,
      width: 36,
      // Screen readers walk the whole strip as it is.
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: RdScrollStrip.chevronKey(end: end),
            behavior: HitTestBehavior.opaque,
            onTap: () => _page(end ? 1 : -1),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: end ? Alignment.centerLeft : Alignment.centerRight,
                  end: end ? Alignment.centerRight : Alignment.centerLeft,
                  colors: [background.withValues(alpha: 0), background],
                  stops: const [0, 0.55],
                ),
              ),
              child: Align(
                alignment: end ? Alignment.centerRight : Alignment.centerLeft,
                child: Icon(
                  end ? Icons.chevron_right : Icons.chevron_left,
                  size: 20,
                  color: RdColors.text2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
