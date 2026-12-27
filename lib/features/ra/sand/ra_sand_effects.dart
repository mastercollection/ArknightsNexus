import 'ra_sand_search.dart';

/// [inBattle] when it says more than the texts the page [shown]s anyway,
/// else empty: the game words most effects twice, and only some of the
/// second ones have numbers of their own. A leading [name] does not count,
/// nor do spaces and punctuation.
///
/// With [numbersOnly] it has to add a number: weathers, dishes and the like
/// are worded anew each time and mean the same.
String raSandMoreInBattle(
  String inBattle, {
  required Iterable<String> shown,
  String name = '',
  bool numbersOnly = false,
}) {
  var text = inBattle;
  if (name.isNotEmpty && text.startsWith(name)) {
    final rest = text.substring(name.length).trimLeft();
    if (rest.startsWith(':') || rest.startsWith('：')) {
      text = rest.substring(1).trimLeft();
    }
  }
  if (numbersOnly) {
    final known = {for (final other in shown) ..._numbers(other)};
    return known.containsAll(_numbers(text)) ? '' : text;
  }
  final bare = _bare(text);
  return bare.isEmpty || shown.any((other) => _bare(other).contains(bare))
      ? ''
      : text;
}

// A sign, a percent and a decimal point are part of a number.
final _filler = RegExp(r'[^\p{L}\p{N}+\-%.]|\.(?!\p{N})', unicode: true);

String _bare(String text) => raSandPlain(text)
    .toLowerCase()
    .replaceAll('％', '%')
    .replaceAll('＋', '+')
    .replaceAll(_filler, '');

final _number = RegExp(r'\d+(\.\d+)?');

Set<String> _numbers(String text) => {
      for (final match in _number.allMatches(raSandPlain(text))) match[0]!,
    };
