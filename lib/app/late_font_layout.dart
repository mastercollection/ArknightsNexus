import 'package:flutter/widgets.dart';

/// Measures texts again when a font arrives after the first layout.
///
/// On the web the fonts of Korean, Japanese and Chinese are downloaded while
/// the page already shows. Flutter then lays every text out again, but the
/// intrinsic sizes of a text come from a second painter that keeps the old
/// font (`RenderParagraph.systemFontsDidChange` resets only the first), so
/// everything under an [IntrinsicHeight] keeps a height for other line
/// breaks. A text scaler that is not equal to the last one resets both.
class LateFontLayout extends StatefulWidget {
  const LateFontLayout({required this.child, super.key});

  final Widget child;

  @override
  State<LateFontLayout> createState() => _LateFontLayoutState();
}

class _LateFontLayoutState extends State<LateFontLayout> {
  int _changes = 0;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    super.dispose();
  }

  void _onFonts() => setState(() => _changes++);

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: _changes == 0
          ? media
          : media.copyWith(
              textScaler: _RemeasuringScaler(media.textScaler, _changes),
            ),
      child: widget.child,
    );
  }
}

/// [base], unequal to itself after another font [change].
@immutable
class _RemeasuringScaler extends TextScaler {
  const _RemeasuringScaler(this.base, this.change);

  final TextScaler base;
  final int change;

  @override
  double scale(double fontSize) => base.scale(fontSize);

  @override
  // [MediaQueryData] compares this value and not the scaler, so it has to
  // differ too, by an amount that no layout shows. Texts use [scale].
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor + change * 1e-9;

  @override
  bool operator ==(Object other) =>
      other is _RemeasuringScaler &&
      other.base == base &&
      other.change == change;

  @override
  int get hashCode => Object.hash(base, change);
}
