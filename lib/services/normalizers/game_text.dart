import 'dart:convert';

final _italics = RegExp('</?i>');

/// [text] as the game means it to read. Some tables, CN's most of all, write
/// a line break as the two characters `\n` or as `\r\n`, and the English
/// ones set words in `<i>`, a tag the app's pages do not draw. All other
/// markup stays for the page that shows the text.
String gameText(String text) {
  if (!text.contains(r'\n') && !text.contains('\r') && !text.contains('i>')) {
    return text;
  }
  return text
      .replaceAll(r'\n', '\n')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '')
      .replaceAll(_italics, '');
}

/// The decoded [table] with [gameText] applied to every text in it, like
/// [decodeGameTable] gives it. [table] itself stays as it is (the packs of a
/// region share their tables), and what has nothing to clean is not copied.
Map<String, Object?> cleanGameTable(Map<String, Object?> table) =>
    _clean(table)! as Map<String, Object?>;

Object? _clean(Object? node) {
  switch (node) {
    case final String text:
      return gameText(text);
    case final Map<String, Object?> map:
      Map<String, Object?>? copy;
      for (final MapEntry(:key, :value) in map.entries) {
        final cleaned = _clean(value);
        if (!identical(cleaned, value)) {
          (copy ??= Map.of(map))[key] = cleaned;
        }
      }
      return copy ?? map;
    case final List<Object?> list:
      List<Object?>? copy;
      for (var index = 0; index < list.length; index++) {
        final cleaned = _clean(list[index]);
        if (!identical(cleaned, list[index])) {
          (copy ??= List.of(list))[index] = cleaned;
        }
      }
      return copy ?? list;
    default:
      return node;
  }
}

/// A game table with [gameText] applied to every text in it.
Object? decodeGameTable(String body) => jsonDecode(
      body,
      reviver: (_, value) => value is String ? gameText(value) : value,
    );
