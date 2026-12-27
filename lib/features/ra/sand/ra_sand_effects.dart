import 'ra_sand_search.dart';

/// [inBattle] when it has a number the texts the page [shown]s lack, else
/// empty: the game words most effects twice, and the second wording alone
/// says nothing new. A leading [name] is dropped, and so are the ids of
/// ranges, which mean something to the game only.
String raSandMoreInBattle(
  String inBattle, {
  required Iterable<String> shown,
  String name = '',
}) {
  var text = inBattle;
  if (name.isNotEmpty && text.startsWith(name)) {
    final rest = text.substring(name.length).trimLeft();
    if (rest.startsWith(':') || rest.startsWith('：')) {
      text = rest.substring(1).trimLeft();
    }
  }
  final known = {for (final other in shown) ..._numbers(other)};
  final own = _numbers(
    raSandPlain(text)
        .replaceFirst(_closingRemark, '')
        .replaceAll(_beforeRange, ''),
  );
  return known.containsAll(own) ? '' : text.replaceAll(_range, '');
}

/// How long it lasts or that it is used up, which the page says elsewhere.
final _closingRemark = RegExp(r'[(（][^()（）]*[)）][.。]?\s*$');

/// `x-6`, an id of the range table, with the space before it.
final _range = RegExp(r'\s*(?<![A-Za-z0-9])x-\d+(?![0-9])');

/// The part of a sentence that ends in such an id: how the range was before,
/// or how many there are.
final _beforeRange = RegExp('[^,，、;；.。]*${_range.pattern}');

final _number = RegExp(r'\d+(\.\d+)?');

Set<String> _numbers(String text) => {
      for (final match in _number.allMatches(raSandPlain(text))) match[0]!,
    };
