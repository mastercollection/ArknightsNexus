import '../domain/story_script.dart';

/// Reads a script of the game (`gamedata/story/<storyTxt>.txt`).
///
/// A line is a command, `[name(key="value", ...)]` or `[name]`, with or
/// without text after it; a speaker, `[name="X"]text`; a comment, `//`; or
/// plain narration. What is known to show something becomes a block. Every
/// other command, known or not, is left out, but never the text after it:
/// scripts have misspelt commands and new ones come with every update.
StoryScript parseStoryScript(String source) {
  final parser = _Parser();
  for (final line in source.split('\n')) {
    parser.line(line);
  }
  return parser.finish();
}

/// Backgrounds that are one colour: the end of a scene, not a picture.
const _plainBackgrounds = {'bg_black', 'bg_white'};

final _speaker = RegExp(
  r'''^\[\s*name\s*=\s*(?:"([^"]*)"|'([^']*)')\s*\]''',
  caseSensitive: false,
);
final _commandName = RegExp(r'^\[\s*([A-Za-z_]\w*)\s*(\(|\])');
final _gridPlace = RegExp(r'_[lr]\d$');
final _argument = RegExp(
  r'''(\w+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^,)\s]+))''',
);
final _tag = RegExp(
  r'<(?:(/?)(i|b)|color=\s*#?([0-9A-Fa-f]+)|(/color)|(/)|p=[^>]*|/p)>',
  caseSensitive: false,
);

/// A choice whose branches are still being read.
class _Frame {
  _Frame(this.options, this.values);

  final List<StoryText> options;
  final List<String> values;
  final branches = <StoryBranch>[];

  /// The answers each open or closed branch can end with: its own values, or
  /// those of the last choice made inside it, which replace them.
  final ends = <Set<String>>[];

  /// Every answer that can be the last one given when this choice is over.
  Set<String> get allEnds {
    final covered = {
      for (final branch in branches)
        for (final option in branch.options) values[option],
    };
    return {
      ...values.where((value) => !covered.contains(value)),
      for (final end in ends) ...end,
    };
  }
}

class _Parser {
  final _blocks = <StoryBlock>[];

  /// The choices the current line is inside of, outermost first.
  final _frames = <_Frame>[];

  /// The sticker texts on screen by id, as the block they are in, so that
  /// `multi=true` can go on with one.
  final _stickers = <String, _OpenCaption>{};

  /// A `multiline` speech that goes on in the next one of the same speaker.
  _OpenSpeech? _speech;

  String? _background;
  List<String>? _picture;

  /// Where the next block goes: the open branch, else the script. A choice
  /// without an open branch is one whose answers have had no block yet: what
  /// comes before the first `predicate` follows every answer.
  List<StoryBlock> get _target {
    for (final frame in _frames.reversed) {
      if (frame.branches.isNotEmpty) {
        return frame.branches.last.blocks;
      }
    }
    return _blocks;
  }

  void _add(StoryBlock block) {
    _speech = null;
    _target.add(block);
  }

  StoryScript finish() {
    return StoryScript(blocks: _tidy(_blocks));
  }

  void line(String raw) {
    var line = raw.replaceAll('\uFEFF', '').trim();
    if (line.isEmpty || line.startsWith('//')) {
      return;
    }
    // The bracket of a line that closes twice.
    if (line.endsWith(']') && !line.startsWith('[')) {
      line = _withoutStrayBracket(line);
    }

    if (_speaker.firstMatch(line) case final match?) {
      final name = (match.group(1) ?? match.group(2)!).trim();
      final text = _text(line.substring(match.end));
      if (text != null) {
        _add(name.isEmpty ? StoryNarration(text) : StoryLine(name, text));
      }
      return;
    }
    if (!line.startsWith('[')) {
      if (_text(line) case final text?) {
        _add(StoryNarration(text));
      }
      return;
    }
    _command(line);
  }

  void _command(String line) {
    final match = _commandName.firstMatch(line);
    if (match == null) {
      // `[delay=0.51]`, `[]`: nothing the reader knows.
      final end = line.indexOf(']');
      _rest(end < 0 ? '' : line.substring(end + 1));
      return;
    }
    final name = match.group(1)!.toLowerCase();
    var arguments = '';
    var end = match.end;
    if (match.group(2) == '(') {
      final close = _closingBracket(line, match.end);
      arguments = line.substring(match.end, close);
      final bracket = line.indexOf(']', close);
      end = bracket < 0 ? line.length : bracket + 1;
    }
    final rest = line.substring(end);

    switch (name) {
      case 'header':
        // A note of the studio in Chinese (`第一关（前）`), in every region;
        // the episode's name is in the tables.
        break;
      case 'multiline':
        _multiline(_arguments(arguments), rest);
      case 'subtitle':
        _caption(_arguments(arguments)['text']);
        _rest(rest);
      case 'sticker':
        _sticker(_arguments(arguments));
        _rest(rest);
      case 'animtext' || 'spellsticker':
        _caption(rest.replaceAll(_paragraphBreak, r'\n'));
      case 'decision':
        _decision(_arguments(arguments));
        _rest(rest);
      case 'predicate':
        _predicate(_arguments(arguments));
        _rest(rest);
      case 'image':
        _image(_arguments(arguments)['image']);
        _rest(rest);
      case 'largebg' || 'gridbg' || 'verticalbg':
        final values = _arguments(arguments);
        _image(
          values['imagegroup'] ?? values['cggroup'],
          layout: switch (name) {
            'verticalbg' => StoryPictureLayout.column,
            'gridbg' => StoryPictureLayout.grid,
            _ => StoryPictureLayout.row,
          },
        );
        _rest(rest);
      case 'background':
        _scene(_arguments(arguments)['image']);
        _rest(rest);
      case 'stickerclear':
        _stickers.clear();
        _rest(rest);
      default:
        _rest(rest);
    }
  }

  /// Text after a command that has none of its own.
  void _rest(String text) {
    if (_text(_withoutStrayBracket(text)) case final text?) {
      _add(StoryNarration(text));
    }
  }

  void _caption(String? raw) {
    if (_text(raw ?? '') case final text?) {
      _add(StoryCaption(text));
    }
  }

  void _sticker(Map<String, String> arguments) {
    final id = arguments['id'] ?? '';
    final raw = arguments['text'];
    if (raw == null) {
      _stickers.remove(id);
      return;
    }
    final open = _stickers[id];
    if (arguments['multi'] == 'true' && open != null) {
      open.raw += raw;
      if (_text(open.raw) case final text?) {
        final index = open.target.indexOf(open.block);
        open.target[index] = open.block = StoryCaption(text);
      }
      return;
    }
    if (_text(raw) case final text?) {
      final block = StoryCaption(text);
      _stickers[id] = _OpenCaption(_target, block, raw);
      _add(block);
    }
  }

  void _multiline(Map<String, String> arguments, String rest) {
    final name = (arguments['name'] ?? '').trim();
    final open = _speech;
    final ends = arguments['end'] == 'true';
    if (open != null && open.name == name) {
      open.raw += _withoutStrayBracket(rest);
      if (_text(open.raw) case final text?) {
        open.target.last = StoryLine(name, text);
      }
      if (ends) {
        _speech = null;
      }
      return;
    }
    final text = _text(rest);
    if (text == null) {
      return;
    }
    if (name.isEmpty) {
      _add(StoryNarration(text));
      return;
    }
    _add(StoryLine(name, text));
    if (!ends) {
      _speech = _OpenSpeech(_target, name, rest);
    }
  }

  void _image(
    String? value, {
    StoryPictureLayout layout = StoryPictureLayout.row,
  }) {
    final ids = [
      for (final id in (value ?? '').split('/'))
        if (id.trim().isNotEmpty)
          layout == StoryPictureLayout.grid ? _gridPart(id.trim()) : id.trim(),
    ];
    if (ids.isEmpty) {
      _picture = null;
      return;
    }
    // Asked for again to move it.
    if (_picture?.join('/') == ids.join('/')) {
      return;
    }
    _picture = ids;
    _add(StoryPicture(ids, layout: layout));
  }

  /// Scripts write `38_g20_skyblue_r1` for the file `38_g20_skyblue_R1`; the
  /// image source tells the two apart.
  static String _gridPart(String id) => id.replaceFirstMapped(
        _gridPlace,
        (match) => match.group(0)!.toUpperCase(),
      );

  void _scene(String? id) {
    final background = (id ?? '').trim();
    if (background.isEmpty || background == _background) {
      return;
    }
    _background = background;
    _add(
      StoryScene(
        _plainBackgrounds.contains(background.toLowerCase())
            ? null
            : background,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Choices
  // -------------------------------------------------------------------------

  void _decision(Map<String, String> arguments) {
    final options = <StoryText>[];
    final values = <String>[];
    final names = _list(arguments['values']);
    for (final (index, option)
        in (arguments['options'] ?? '').split(';').indexed) {
      if (_text(option) case final text?) {
        options.add(text);
        values.add(index < names.length ? names[index] : '${index + 1}');
      }
    }
    if (options.isEmpty) {
      return;
    }
    // A choice nothing asked about any more: it has no branches.
    while (_frames.isNotEmpty && _frames.last.branches.isEmpty) {
      _frames.removeLast();
    }
    if (_frames.isNotEmpty) {
      _frames.last.ends.last = values.toSet();
    }
    final frame = _Frame(options, values);
    _add(StoryChoice(options, branches: frame.branches));
    _frames.add(frame);
  }

  /// The text up to the next `predicate` follows the answers it names.
  ///
  /// The game only knows the last answer given, and a choice inside a branch
  /// numbers its answers as it likes, again from 1 or on from there. So the
  /// innermost choice that has the answers is the one meant, and one that
  /// names every answer a choice can end with closes it.
  void _predicate(Map<String, String> arguments) {
    _speech = null;
    final references = _list(arguments['references']).toSet();
    var closed = false;
    while (_frames.isNotEmpty && references.containsAll(_frames.last.allEnds)) {
      _frames.removeLast();
      closed = true;
    }
    if (closed || _frames.isEmpty) {
      return;
    }
    while (_frames.isNotEmpty) {
      final frame = _frames.last;
      final options = [
        for (final (index, value) in frame.values.indexed)
          if (references.contains(value)) index,
      ];
      if (options.isNotEmpty) {
        frame.branches.add(StoryBranch(options, []));
        frame.ends.add({for (final option in options) frame.values[option]});
        return;
      }
      // Answers this choice does not have: some script's slip when no outer
      // one has them either. The text then follows every answer.
      _frames.removeLast();
    }
  }
}

final _paragraphBreak = RegExp(r'</>\s*(?=<p=)', caseSensitive: false);

class _OpenCaption {
  _OpenCaption(this.target, this.block, this.raw);

  final List<StoryBlock> target;
  StoryBlock block;
  String raw;
}

class _OpenSpeech {
  _OpenSpeech(this.target, this.name, this.raw);

  final List<StoryBlock> target;
  final String name;
  String raw;
}

List<String> _list(String? value) => [
      for (final part in (value ?? '').split(';'))
        if (part.trim().isNotEmpty) part.trim(),
    ];

/// The place of the `)` that ends the arguments beginning at [start], past
/// any inside quotes; the end of the line when it has none.
int _closingBracket(String line, int start) {
  String? quote;
  for (var index = start; index < line.length; index++) {
    final char = line[index];
    if (quote != null) {
      if (char == quote) {
        quote = null;
      }
    } else if (char == '"') {
      quote = char;
    } else if (char == "'" &&
        line.substring(0, index).trimRight().endsWith('=')) {
      quote = char;
    } else if (char == ')') {
      return index;
    }
  }
  return line.length;
}

Map<String, String> _arguments(String source) => {
      for (final match in _argument.allMatches(source))
        match.group(1)!.toLowerCase():
            match.group(2) ?? match.group(3) ?? match.group(4)!,
    };

/// [text] without a `]` at its end that nothing opened.
String _withoutStrayBracket(String text) {
  final trimmed = text.trimRight();
  return trimmed.endsWith(']') &&
          ']'.allMatches(trimmed).length > '['.allMatches(trimmed).length
      ? trimmed.substring(0, trimmed.length - 1)
      : trimmed;
}

/// [raw] with its tags read; null when there is nothing to show.
StoryText? _text(String raw) {
  final source = _withoutStrayBracket(raw)
      .replaceAll('{@nbs}', '\u00a0')
      .replaceAll(r'\r', '')
      .replaceAll(r'\n', '\n');
  final spans = <StorySpan>[];
  // What is open, innermost last: 'i', 'b', 'p' or a colour.
  final open = <Object>[];
  void add(String text) {
    if (text.isEmpty) {
      return;
    }
    final color = open.whereType<int>().lastOrNull;
    final span = StorySpan(
      text,
      italic: open.contains('i'),
      bold: open.contains('b'),
      color: color,
    );
    final last = spans.lastOrNull;
    if (last != null &&
        last.italic == span.italic &&
        last.bold == span.bold &&
        last.color == span.color) {
      spans.last = StorySpan(
        last.text + text,
        italic: span.italic,
        bold: span.bold,
        color: span.color,
      );
    } else {
      spans.add(span);
    }
  }

  void close(bool Function(Object tag) which) {
    final index = open.lastIndexWhere(which);
    if (index >= 0) {
      open.removeAt(index);
    }
  }

  var from = 0;
  for (final match in _tag.allMatches(source)) {
    add(source.substring(from, match.start));
    from = match.end;
    if (match.group(2)?.toLowerCase() case final style?) {
      if (match.group(1) == '/') {
        close((tag) => tag == style);
      } else {
        open.add(style);
      }
    } else if (match.group(3) case final color?) {
      // `RRGGBB`, or with the opacity after it.
      open.add(
        int.parse(color.length > 6 ? color.substring(0, 6) : color, radix: 16),
      );
    } else if (match.group(4) != null) {
      close((tag) => tag is int);
    } else if (match.group(5) != null) {
      close((_) => true);
    } else if (match.group(0)!.startsWith('</')) {
      close((tag) => tag == 'p');
    } else {
      open.add('p');
    }
  }
  add(source.substring(from));
  return _trimmed(spans);
}

/// [spans] without white space at their ends; null when nothing is left.
StoryText? _trimmed(List<StorySpan> spans) {
  StorySpan withText(StorySpan span, String text) => StorySpan(
        text,
        italic: span.italic,
        bold: span.bold,
        color: span.color,
      );
  while (spans.isNotEmpty) {
    final first = withText(spans.first, spans.first.text.trimLeft());
    if (first.text.isNotEmpty) {
      spans.first = first;
      break;
    }
    spans.removeAt(0);
  }
  while (spans.isNotEmpty) {
    final last = withText(spans.last, spans.last.text.trimRight());
    if (last.text.isNotEmpty) {
      spans.last = last;
      return StoryText(spans);
    }
    spans.removeLast();
  }
  return null;
}

/// [blocks] with one scene change where nothing separates several, and
/// without one at the end. An answer that leads to nothing of its own (a
/// `predicate` straight after another) has no branch.
List<StoryBlock> _tidy(List<StoryBlock> blocks) {
  final tidy = <StoryBlock>[];
  for (final block in blocks) {
    if (block is StoryScene && tidy.lastOrNull is StoryScene) {
      // A fade to black and what it leads to are one change.
      tidy.last = block;
      continue;
    }
    tidy.add(
      block is StoryChoice
          ? StoryChoice(
              block.options,
              branches: [
                for (final branch in block.branches)
                  if (_tidy(branch.blocks) case final blocks
                      when blocks.isNotEmpty)
                    StoryBranch(branch.options, blocks),
              ],
            )
          : block,
    );
  }
  while (tidy.lastOrNull is StoryScene) {
    tidy.removeLast();
  }
  return tidy;
}
