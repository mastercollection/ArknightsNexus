import 'dart:math' as math;

import '../domain/recruit_data.dart';

/// A word a recogniser read, with its place in the picture's pixels.
class TextWord {
  const TextWord({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
}

/// The words of one line, from left to right. A recogniser of Chinese or
/// Japanese may give every character as a word.
class TextLine {
  const TextLine(this.words);

  final List<TextWord> words;

  String get text => words.map((word) => word.text).join(' ');
}

/// A recruitment tag that a text in a picture was taken for.
class RecruitTagReading {
  const RecruitTagReading({
    required this.tagId,
    required this.text,
    required this.distance,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int tagId;

  /// What stands in the picture according to the recogniser.
  final String text;

  /// The letters in which [text] differs from the tag's name.
  final int distance;

  /// Where [text] stands, in the picture's pixels.
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Whether [text] is the tag's name, apart from spaces and signs.
  bool get isExact => distance == 0;
}

/// The part of a tag's name that may be misread: a third of its letters.
/// This limit is ours. A Korean syllable counts as the two or three letters
/// it is written with, because that is what a recogniser confuses.
const recruitTagMisreadShare = 1 / 3;

/// A gap this wide, measured by the height of the line, ends a word. Ours:
/// it joins the characters of a Chinese name, which come as single words,
/// and keeps apart what stands on two buttons.
const _wordGap = 0.25;

/// Up to this gap, measured alike, two words belong to one text; those of two
/// buttons are further apart. Ours.
const _textGap = 1.0;

/// The most words a tag is put together from; "코스트+" can come as four.
const _maxWords = 6;

/// The recruitment tags among the [lines] of a picture, each once, in reading
/// order (rows from the top, each from the left).
///
/// The same place can be in [lines] several times, when the picture was read
/// more than once: the best reading of a place wins. A text that is not the
/// name of a tag counts as the nearest one within [recruitTagMisreadShare],
/// and as none when two tags of the same length are equally near.
///
/// A name read right is still uncertain with an unknown word beside it, for a
/// button says nothing but the name: the word may be the misread rest of a
/// longer one ("Top Operator" in Korean is "Senior Operator" with a word in
/// front), or the whole may be some other text of the screen.
List<RecruitTagReading> matchRecognizedTags(
  List<TextLine> lines,
  List<RecruitTag> tags,
) {
  final names = [
    for (final tag in tags)
      if (_letters(tag.name) case final letters when letters.isNotEmpty)
        (tag.id, letters),
  ];
  final split = [
    for (final line in lines)
      if (line.words.isNotEmpty) _tokens(line),
  ];
  final candidates = <_Candidate>[];
  final doubted = <_Candidate>[];
  for (final tokens in split) {
    for (var start = 0; start < tokens.length; start++) {
      final last = math.min(tokens.length, start + _maxWords);
      for (var end = start + 1; end <= last; end++) {
        final candidate = _nearest(tokens.sublist(start, end), names);
        if (candidate == null) {
          continue;
        }
        final doubt = _doubt(candidate, tokens, start, end, names);
        if (doubt != null) {
          doubted.add(doubt);
        }
        candidates.add(doubt ?? candidate);
      }
    }
    // A long name on two lines of its button.
    for (final below in split) {
      if (_continues(tokens, below)) {
        if (_nearest([...tokens, ...below], names) case final candidate?) {
          candidates.add(candidate);
        }
      }
    }
  }
  // Another reading of the same place may have lost the unknown words.
  candidates.removeWhere(
    (candidate) =>
        candidate.reading.isExact &&
        doubted.any(
          (doubt) =>
              doubt.reading.tagId == candidate.reading.tagId &&
              doubt.overlaps(candidate),
        ),
  );

  candidates.sort((a, b) => b.score.compareTo(a.score));
  final kept = <_Candidate>[];
  for (final candidate in candidates) {
    if (!kept.any(
      (other) =>
          other.reading.tagId == candidate.reading.tagId ||
          other.overlaps(candidate),
    )) {
      kept.add(candidate);
    }
  }
  return _inReadingOrder([for (final candidate in kept) candidate.reading]);
}

/// Consecutive words of a line that were taken for a tag.
class _Candidate {
  const _Candidate(this.reading, this.score);

  final RecruitTagReading reading;

  /// The letters of the tag less those that differ, counted twice: a long
  /// name with a slip beats the short name inside it, and a short name read
  /// right beats a long one that needs the word beside it.
  final int score;

  bool overlaps(_Candidate other) {
    final (a, b) = (reading, other.reading);
    return a.left < b.right &&
        b.left < a.right &&
        a.top < b.bottom &&
        b.top < a.bottom;
  }
}

/// [candidate], the words from [start] to [end] of [tokens], as an uncertain
/// reading together with the unknown words beside it; null when it is no exact
/// one or has none beside it.
_Candidate? _doubt(
  _Candidate candidate,
  List<TextWord> tokens,
  int start,
  int end,
  List<(int, List<int>)> names,
) {
  final reading = candidate.reading;
  if (!reading.isExact) {
    return null;
  }
  final reach = (reading.bottom - reading.top) * _textGap;
  bool unknown(TextWord word) {
    final letters = _letters(word.text);
    return letters.isNotEmpty &&
        !names.any((name) => _distance(letters, name.$2) == 0);
  }

  var (from, to) = (start, end);
  if (start > 0 &&
      reading.left - tokens[start - 1].right < reach &&
      unknown(tokens[start - 1])) {
    from--;
  }
  if (end < tokens.length &&
      tokens[end].left - reading.right < reach &&
      unknown(tokens[end])) {
    to++;
  }
  if (from == start && to == end) {
    return null;
  }
  final text = tokens.sublist(from, to).map((word) => word.text).join(' ');
  final name = names.firstWhere((name) => name.$1 == reading.tagId).$2;
  final distance = _distance(_letters(text), name);
  final limit = (name.length * recruitTagMisreadShare).floor();
  return _Candidate(
    RecruitTagReading(
      tagId: reading.tagId,
      text: text,
      distance: distance,
      // The unknown word can as well belong to the tag beside this one.
      left: reading.left,
      top: reading.top,
      right: reading.right,
      bottom: reading.bottom,
    ),
    // Behind every longer name the whole text is near enough to.
    name.length - 2 * math.min(distance, limit + 1),
  );
}

/// Whether the line [below] is centred right under [above].
bool _continues(List<TextWord> above, List<TextWord> below) {
  final height = above.first.height;
  final gap = below.first.top - above.first.bottom;
  final shift = (above.first.left + above.last.right) -
      (below.first.left + below.last.right);
  return below.first.top > above.first.top &&
      gap < height &&
      shift.abs() / 2 < height;
}

/// The tag nearest to what [words] say together, the longer one of two that
/// are equally near (letters get lost more often than added); null when none
/// is near enough, two of the same length are equally near, or the text is a
/// part that several names share ("Operator").
_Candidate? _nearest(List<TextWord> words, List<(int, List<int>)> names) {
  final text = words.map((word) => word.text).join(' ');
  final letters = _letters(text);
  if (letters.isEmpty) {
    return null;
  }
  int? tagId;
  var length = 0;
  var best = 1 << 30;
  var tied = false;
  for (final (id, name) in names) {
    final limit = (name.length * recruitTagMisreadShare).floor();
    if ((name.length - letters.length).abs() > limit) {
      continue;
    }
    final distance = _distance(letters, name);
    if (distance > limit ||
        distance > best ||
        distance == best && name.length < length) {
      continue;
    }
    tied = distance == best && name.length == length;
    if (!tied) {
      tagId = id;
      length = name.length;
      best = distance;
    }
  }
  if (tagId == null || tied) {
    return null;
  }
  if (best > 0) {
    final part = String.fromCharCodes(letters);
    final sharing = names.where(
      (name) => String.fromCharCodes(name.$2).contains(part),
    );
    if (sharing.length > 1) {
      return null;
    }
  }
  return _Candidate(
    RecruitTagReading(
      tagId: tagId,
      text: text,
      distance: best,
      left: words.map((word) => word.left).reduce(math.min),
      top: words.map((word) => word.top).reduce(math.min),
      right: words.map((word) => word.right).reduce(math.max),
      bottom: words.map((word) => word.bottom).reduce(math.max),
    ),
    length - 2 * best,
  );
}

/// The words of [line], where words without a gap between them are one.
List<TextWord> _tokens(TextLine line) {
  final height =
      line.words.fold(0.0, (max, word) => math.max(max, word.height));
  final tokens = <TextWord>[];
  for (final word in line.words) {
    final before = tokens.lastOrNull;
    if (before != null && word.left - before.right < height * _wordGap) {
      final top = math.min(before.top, word.top);
      tokens.last = TextWord(
        text: before.text + word.text,
        left: before.left,
        top: top,
        width: math.max(before.right, word.right) - before.left,
        height: math.max(before.bottom, word.bottom) - top,
      );
    } else {
      tokens.add(word);
    }
  }
  return tokens;
}

List<RecruitTagReading> _inReadingOrder(List<RecruitTagReading> readings) {
  double middle(RecruitTagReading reading) =>
      (reading.top + reading.bottom) / 2;
  final rest = [...readings]..sort((a, b) => middle(a).compareTo(middle(b)));
  final ordered = <RecruitTagReading>[];
  while (rest.isNotEmpty) {
    final bottom = rest.first.bottom;
    final row = [
      for (final reading in rest)
        if (middle(reading) < bottom) reading,
    ]..sort((a, b) => a.left.compareTo(b.left));
    ordered.addAll(row);
    rest.removeRange(0, row.length);
  }
  return ordered;
}

/// The letters of [text] that count: in lower case, without spaces, dashes
/// and stops, Hangul syllables as their single letters.
List<int> _letters(String text) {
  final letters = <int>[];
  for (var rune in text.toLowerCase().runes) {
    // Full-width forms of ASCII.
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      rune = String.fromCharCode(rune - 0xFEE0).toLowerCase().codeUnitAt(0);
    }
    rune = _lookAlikes[rune] ?? rune;
    if (rune >= 0xAC00 && rune <= 0xD7A3) {
      final syllable = rune - 0xAC00;
      letters
        ..add(0x1100 + syllable ~/ 588)
        ..add(0x1161 + syllable % 588 ~/ 28);
      if (syllable % 28 case final tail when tail > 0) {
        letters.add(0x11A7 + tail);
      }
    } else if (!_ignored.contains(rune)) {
      letters.add(rune);
    }
  }
  return letters;
}

/// Spaces, dashes and other small signs. The long vowel sign and the
/// character for one belong to them because a recogniser confuses both with
/// a dash, and no two tags differ only by them.
final _ignored = ' \t\u3000-‐‑‒–—―－ー一_.,·・、。:;\'"|'.runes.toSet();

/// Characters that look the same in print: the full-width plus and the
/// character for ten as the plus sign, characters as the katakana they are
/// confused with. Ours; both sides of a comparison are changed alike.
final _lookAlikes = {
  for (final (from, to) in const [
    ('十', '+'),
    ('夕', 'タ'),
    ('工', 'エ'),
    ('口', 'ロ'),
    ('卜', 'ト'),
    ('力', 'カ'),
    ('ニ', '二'),
  ])
    from.runes.single: to.runes.single,
};

/// How many letters must be changed, added or removed to get from [a] to
/// [b].
int _distance(List<int> a, List<int> b) {
  var previous = List<int>.generate(b.length + 1, (index) => index);
  for (var i = 0; i < a.length; i++) {
    final current = List<int>.filled(b.length + 1, i + 1);
    for (var j = 0; j < b.length; j++) {
      current[j + 1] = math.min(
        math.min(previous[j + 1], current[j]) + 1,
        previous[j] + (a[i] == b[j] ? 0 : 1),
      );
    }
    previous = current;
  }
  return previous.last;
}
