import '../../game_text.dart';

/// `[name="X"]text`, the arguments after the name (`,delay=0.1`) included.
final _speaker = RegExp(
  r'''^\[\s*name\s*=\s*(?:"([^"]*)"|'([^']*)')\s*[,\]]''',
  caseSensitive: false,
);

/// `[multiline(name="X")]text`: one line of a speech in several.
final _multiline = RegExp(
  r'''^\[\s*multiline\s*\((?:[^\]]*?[\s,])?name\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  caseSensitive: false,
);

/// What a name is made of that says nothing: a voice nobody knows yet is
/// `???`, with full-width marks in CN, TW and JP. Some scripts write only
/// dots.
final _unknown = RegExp(r'[\s?？.．…‥·・]+');

/// Some names have a no-break space (U+00A0) where the others have a space.
final _blanks = RegExp(r'\s+');

/// How many lines each speaker has in [script], the text of a story script,
/// in the order they first speak.
///
/// It reads the two commands that name a speaker and nothing else; the
/// reader of the app has a parser of its own (`story_script_parser.dart`),
/// which a pack must not use. A line of a speech in several counts by itself.
/// Voices without a name, or with one of question marks or dots only, are left
/// out.
Map<String, int> storySpeakers(String script) {
  final lines = <String, int>{};
  for (final raw in script.split('\n')) {
    final line = raw.replaceAll('\uFEFF', '').trimLeft();
    if (!line.startsWith('[')) {
      continue;
    }
    final match = _speaker.firstMatch(line) ?? _multiline.firstMatch(line);
    if (match == null) {
      continue;
    }
    final name =
        gameText(match[1] ?? match[2]!).replaceAll(_blanks, ' ').trim();
    if (name.replaceAll(_unknown, '').isNotEmpty) {
      lines[name] = (lines[name] ?? 0) + 1;
    }
  }
  return lines;
}
