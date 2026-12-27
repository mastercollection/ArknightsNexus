import '../../game_text.dart';

/// `<@ba.vup>（已消耗{showtag_value_1}资金）</>`: how far the player is, in
/// brackets and with its tags.
final _progress = RegExp(
  r'<@[^<>]*>\s*[(（][^()（）<>]*\{showtag_value_\d+\}[^()（）<>]*[)）]\s*</>',
);
final _shownValue = RegExp(r'\{showtag_value_\d+\}');

/// `{@tag}`, `{@unlock}`: where the game puts a counter.
final _counterMark = RegExp(r'\{@\w+\}');

/// [text] of the season's tables to read outside the game, where nothing
/// counts along: without its marks for counters and without how far the
/// player is. A number that only starts at some value and grows during the
/// run becomes that [value].
String autochessText(String text, {num? value}) {
  final clean = gameText(text).trim();
  if (!clean.contains('{')) {
    return clean;
  }
  final standing = clean.replaceAll(_progress, '');
  return (value == null
          ? standing
          : standing.replaceAll(_shownValue, _number(value)))
      .replaceAll(_counterMark, '')
      .trim();
}

String _number(num value) =>
    value == value.toInt() ? '${value.toInt()}' : '$value';

/// How the placeholder [index] of [text] writes its number: `{0:0.0%}` is a
/// percentage with one decimal.
({bool percent, int decimals}) autochessNumberFormat(String text, int index) {
  final format =
      RegExp('\\{$index:([^{}]*)\\}').firstMatch(text)?.group(1) ?? '';
  final point = format.indexOf('.');
  return (
    percent: format.contains('%'),
    decimals:
        point < 0 ? 0 : '0'.allMatches(format.substring(point + 1)).length,
  );
}
