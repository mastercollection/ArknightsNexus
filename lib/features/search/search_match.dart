/// Text matching of the search palette, without any UI: how a text is
/// folded, how good a match is, and the prepared list a source searches.
library;

/// How well an entry matches, best first. The order is this app's own
/// choice: a whole name or code, then its start, then the start of a word in
/// it, then anywhere; then the same four for what describes the entry
/// (class, tag, zone, ...); ids that only contain the needle come last.
enum SearchRank {
  exact,
  prefix,
  wordStart,
  contained,
  detailExact,
  detailPrefix,
  detailWordStart,
  detailContained,
  idPart;

  /// The rank of the same kind of match in a describing text.
  SearchRank get inDetail =>
      index < detailExact.index ? values[index + detailExact.index] : this;
}

const _foldedLetters = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'æ': 'ae',
  'ć': 'c',
  'ç': 'c',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ï': 'i',
  'ı': 'i',
  'ł': 'l',
  'ñ': 'n',
  'ó': 'o',
  'ö': 'o',
  'ø': 'o',
  'ś': 's',
  'š': 's',
  'ú': 'u',
  'ü': 'u',
  'ū': 'u',
  '’': "'",
  '‘': "'",
  'ʻ': "'",
  '“': '"',
  '”': '"',
  '‐': '-',
  '–': '-',
  '²': '2',
  'а': 'a',
  'б': 'b',
  'в': 'v',
  'г': 'g',
  'д': 'd',
  'е': 'e',
  'ё': 'e',
  'ж': 'zh',
  'з': 'z',
  'и': 'i',
  'й': 'y',
  'к': 'k',
  'л': 'l',
  'м': 'm',
  'н': 'n',
  'о': 'o',
  'п': 'p',
  'р': 'r',
  'с': 's',
  'т': 't',
  'у': 'u',
  'ф': 'f',
  'х': 'kh',
  'ц': 'ts',
  'ч': 'ch',
  'ш': 'sh',
  'щ': 'shch',
  'ъ': '',
  'ы': 'y',
  'ь': '',
  'э': 'e',
  'ю': 'yu',
  'я': 'ya',
};

final _joiners = RegExp('[\'"-]');
final _whitespace = RegExp(r'[\s\u00a0\u3000]+');
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _allDigits = RegExp(r'^\d+$');

/// [text] as the search compares it, so what a keyboard types finds what the
/// tables spell: lower case, one space for any white space, full-width
/// letters and digits as plain ones (`１－７`), Latin letters without their
/// marks (`Młynar`), Cyrillic ones in Latin (some code names are written
/// `Зима`), curly quotes as straight ones, and hiragana as katakana.
String searchFold(String text) {
  final out = StringBuffer();
  for (final unit
      in text.replaceAll(_whitespace, ' ').trim().toLowerCase().codeUnits) {
    if (unit >= 0xff01 && unit <= 0xff5e) {
      // Full-width capitals are lower case already.
      out.writeCharCode(unit - 0xfee0);
    } else if (unit >= 0x3041 && unit <= 0x3096) {
      out.writeCharCode(unit + 0x60);
    } else {
      final letter = String.fromCharCode(unit);
      out.write(_foldedLetters[letter] ?? letter);
    }
  }
  return out.toString();
}

/// The ways a [searchFold]ed text is typed: as it is, and without its
/// apostrophes, quotation marks and hyphens (`Ch'en` as `chen`, `THRM-EX` as
/// `thrmex`).
List<String> searchSpellings(String folded) {
  final plain =
      folded.replaceAll(_joiners, '').replaceAll(_whitespace, ' ').trim();
  return [folded, if (plain.isNotEmpty && plain != folded) plain];
}

/// How [needle] matches [text], both folded; null when it is not in it.
SearchRank? searchRankOf(String text, String needle) {
  if (needle.isEmpty) {
    return null;
  }
  var at = text.indexOf(needle);
  if (at < 0) {
    return null;
  }
  if (at == 0) {
    return text.length == needle.length ? SearchRank.exact : SearchRank.prefix;
  }
  while (at > 0) {
    if (!_letterOrDigit.hasMatch(text[at - 1])) {
      return SearchRank.wordStart;
    }
    at = text.indexOf(needle, at + 1);
  }
  return SearchRank.contained;
}

/// One entry of a [SearchIndex], with its texts folded once.
class SearchEntry<T> {
  SearchEntry(
    this.value, {
    required this.id,
    required Iterable<String> names,
    Iterable<String> codes = const [],
    Iterable<String> details = const [],
    Iterable<String> keywords = const [],
  })  : _id = searchFold(id),
        _names = [
          for (final name in names)
            if (name.trim().isNotEmpty) ...searchSpellings(searchFold(name)),
          for (final code in codes)
            if (code.trim().isNotEmpty) searchFold(code),
        ],
        details = [
          for (final detail in details)
            if (detail.trim().isNotEmpty) detail,
        ] {
    _details = [
      for (final detail in this.details)
        for (final text in searchSpellings(searchFold(detail))) (text, detail),
      for (final keyword in keywords)
        if (keyword.trim().isNotEmpty) (searchFold(keyword), null),
    ];
  }

  final T value;
  final String id;

  /// What describes the entry, as the data spells it.
  final List<String> details;

  final String _id;

  /// Every spelling of the names, and the codes as they are: `17` is not the
  /// stage `1-7`.
  final List<String> _names;

  /// Every spelling of [details], each with the detail it spells, then the
  /// keywords: words that find the entry like a detail but say nothing on its
  /// row (the English class name).
  late final List<(String, String?)> _details;

  /// How one word (or the whole needle) matches.
  SearchMatch? _match(String needle) {
    SearchRank? best;
    for (final name in _names) {
      final rank = searchRankOf(name, needle);
      if (rank != null && (best == null || rank.index < best.index)) {
        best = rank;
      }
    }
    if (_id == needle) {
      best = SearchRank.exact;
    }
    if (best != null) {
      return SearchMatch(best);
    }
    String? detail;
    for (final (text, shown) in _details) {
      final rank = searchRankOf(text, needle)?.inDetail;
      if (rank != null && (best == null || rank.index < best.index)) {
        best = rank;
        detail = shown;
      }
    }
    if (best != null) {
      return SearchMatch(best, detail: detail);
    }
    return _matchesId(needle) ? const SearchMatch(SearchRank.idPart) : null;
  }

  /// A part of an id counts only when the needle looks like one: every
  /// enemy's id starts with `enemy`, and nobody types that for an enemy.
  bool _matchesId(String needle) =>
      needle.contains('_') && _id.contains(needle) ||
      needle.length >= 3 &&
          _allDigits.hasMatch(needle) &&
          _id.startsWith(needle);

  /// How [needle] (from [searchFold]) matches: as a whole, else every word
  /// of it somewhere, as good as its weakest word but never as good as a
  /// name that starts with the needle.
  SearchMatch? match(String needle) {
    final whole = _match(needle);
    if (whole != null || !needle.contains(' ')) {
      return whole;
    }
    var weakest = const SearchMatch(SearchRank.wordStart);
    for (final word in needle.split(' ')) {
      final match = _match(word);
      if (match == null) {
        return null;
      }
      if (match.rank.index > weakest.rank.index) {
        weakest = match;
      }
    }
    return weakest;
  }
}

/// How an entry matched.
class SearchMatch {
  const SearchMatch(this.rank, {this.detail});

  final SearchRank rank;

  /// The describing text that matched, when no name did.
  final String? detail;
}

/// A source's entries, built once per snapshot.
class SearchIndex<T> {
  SearchIndex(Iterable<SearchEntry<T>> entries)
      : entries = List.unmodifiable(entries),
        _byId = {for (final entry in entries) entry.id: entry};

  /// In the order equal matches are listed.
  final List<SearchEntry<T>> entries;
  final Map<String, SearchEntry<T>> _byId;

  SearchEntry<T>? operator [](String id) => _byId[id];

  /// The entries [needle] matches, best first.
  List<(SearchEntry<T>, SearchMatch)> search(String needle) {
    if (needle.isEmpty) {
      return const [];
    }
    // One list per rank keeps the entries' own order without a stable sort.
    final byRank = [
      for (final _ in SearchRank.values) <(SearchEntry<T>, SearchMatch)>[],
    ];
    for (final entry in entries) {
      if (entry.match(needle) case final match?) {
        byRank[match.rank.index].add((entry, match));
      }
    }
    return [for (final matches in byRank) ...matches];
  }
}
