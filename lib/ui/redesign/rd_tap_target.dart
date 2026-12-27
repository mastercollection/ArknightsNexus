import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'rd_tokens.dart';

/// Room for a finger around a control drawn lower than [height]: on phones
/// and tablets it takes that height, the control keeps its size in the
/// middle, and a tap beside it counts. A wide window has a mouse and the
/// control alone.
class RdTapTarget extends StatelessWidget {
  const RdTapTarget({required this.child, super.key});

  static const height = 40.0;

  /// How much taller than drawn a control of [drawn] is: what a list of them
  /// can take off its gaps.
  static double extra(BuildContext context, double drawn) =>
      context.rdLayout == RdLayout.expanded ? 0 : math.max(0, height - drawn);

  final Widget child;

  @override
  Widget build(BuildContext context) => _TapTarget(
        minHeight: context.rdLayout == RdLayout.expanded ? 0 : height,
        child: child,
      );
}

class _TapTarget extends SingleChildRenderObjectWidget {
  const _TapTarget({required this.minHeight, required Widget super.child});

  final double minHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTapTarget(minHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderTapTarget renderObject,
  ) =>
      renderObject.minHeight = minHeight;
}

class _RenderTapTarget extends RenderShiftedBox {
  _RenderTapTarget(this._minHeight) : super(null);

  double get minHeight => _minHeight;
  double _minHeight;
  set minHeight(double value) {
    if (value != _minHeight) {
      _minHeight = value;
      markNeedsLayout();
    }
  }

  double _room(double child) => math.max(child, minHeight);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _room(super.computeMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _room(super.computeMaxIntrinsicHeight(width));

  Size _sizeFor(BoxConstraints constraints, Size child) =>
      constraints.constrain(Size(child.width, _room(child.height)));

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(constraints, child!.getDryLayout(constraints));

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final own = child!.getDryBaseline(constraints, baseline);
    if (own == null) {
      return null;
    }
    final inner = child!.getDryLayout(constraints);
    return own + (_sizeFor(constraints, inner).height - inner.height) / 2;
  }

  @override
  void performLayout() {
    final child = this.child!..layout(constraints, parentUsesSize: true);
    size = _sizeFor(constraints, child.size);
    (child.parentData! as BoxParentData).offset =
        Offset(0, (size.height - child.size.height) / 2);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) {
      return true;
    }
    final child = this.child;
    if (child == null || !size.contains(position)) {
      return false;
    }
    // Above or below the control: the same place at half its height.
    final inside = Offset(position.dx, child.size.height / 2);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(inside),
      position: inside,
      hitTest: (result, position) => child.hitTest(result, position: inside),
    );
  }
}
