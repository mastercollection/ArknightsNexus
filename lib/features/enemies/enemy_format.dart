/// `1.0`, `0.65`: one decimal at least, two at most.
String formatStageDecimal(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(1)
    : '${(value * 100).round() / 100}';

/// `20`, `0.5`: no decimals for whole numbers.
String formatStageWhole(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : formatStageDecimal(value);
