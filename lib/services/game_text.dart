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

/// A game table with [gameText] applied to every text in it.
Object? decodeGameTable(String body) => jsonDecode(
      body,
      reviver: (_, value) => value is String ? gameText(value) : value,
    );
