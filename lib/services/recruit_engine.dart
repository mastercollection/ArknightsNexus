import '../domain/recruit_data.dart';

/// Tags one recruitment slot offers, so the most a player can mark.
const recruitTagLimit = 5;

/// Tags the game lets a player keep for one recruitment.
const recruitCombinationSize = 3;

/// The four blocks the calculator sorts the tags into.
enum RecruitTagGroup { rarity, position, profession, affix }

/// The tags that stand for one rarity: Top Operator, Senior Operator,
/// Starter and Robot. Like the class and position tags they have the same id
/// on every server (see `recruit_normalizer.dart`); the table itself only
/// names the first two, in `specialTagRarityTable`.
const _rarityTagIds = {11, 14, 17, 28};
const _professionTagIds = {1, 2, 3, 4, 5, 6, 7, 8};
const _positionTagIds = {9, 10};

/// What a set of chosen tags can return.
class RecruitCombination {
  RecruitCombination({
    required this.tagIds,
    required this.band,
    required this.minMinutes,
    required this.maxMinutes,
    required this.shorterTime,
    required this.anyShorterTime,
    required this.candidates,
  }) : assert(candidates.isNotEmpty);

  /// In the order of the region's tag list.
  final List<int> tagIds;

  /// The time band the tags were judged in.
  final RecruitBand band;

  /// The recruitment times the tags return exactly [candidates] for: those
  /// of [band] and of every band next to it that gives the same.
  final int minMinutes;
  final int maxMinutes;

  /// Whether the result does not hold for the longest recruitment, so the
  /// timer has to stay at or below [maxMinutes]. Without a chosen time that
  /// is the case when the tags match nobody the longest recruitment can
  /// return.
  final bool shorterTime;

  /// Whether the result holds from the shortest recruitment on, so "at most
  /// [maxMinutes]" says it all. When false, a time below [minMinutes]
  /// returns other operators.
  final bool anyShorterTime;

  /// Everyone the tags can return in [band], highest rarity first.
  final List<RecruitPoolEntry> candidates;

  /// The rarity the tags guarantee at least.
  int get guaranteedRarity => candidates.last.rarity;

  int get bestRarity => candidates.first.rarity;

  /// Whether every candidate has the guaranteed rarity.
  bool get singleRarity => guaranteedRarity == bestRarity;

  bool contains(String operatorId) =>
      candidates.any((entry) => entry.operatorId == operatorId);
}

/// How the operators coming to a region's recruitment change what a set of
/// tags returns.
class RecruitChange {
  const RecruitChange({required this.before, required this.added});

  /// What the tags return without the coming operators; null when they match
  /// nobody.
  final RecruitCombination? before;

  /// The coming operators among the candidates.
  final List<RecruitPoolEntry> added;
}

/// Works out what tag combinations of a region's public recruitment return.
///
/// The rules, all read from the region's [RecruitData]:
/// - a recruitment returns an operator who answers to every kept tag;
/// - the recruitment time picks a band of rarities, and a tag listed in
///   `specialTagRarities` adds its own (so a six-star, which no band
///   reaches, only comes with Top Operator);
/// - a combination is judged at the longest band it matches anyone in. Only
///   tags of operators below that band's rarities (Robot, Starter) fall to
///   a shorter one, which the result says;
/// - a result names the times it holds for, as the same tags can return
///   other operators in another band.
///
/// The game can cancel a kept tag; every result assumes it does not.
class RecruitEngine {
  RecruitEngine(this.data)
      : _tagOrder = {
          for (var index = 0; index < data.tags.length; index++)
            data.tags[index].id: index,
        },
        _tagsById = {for (final tag in data.tags) tag.id: tag},
        _entriesById = {for (final entry in data.pool) entry.operatorId: entry},
        _bands = data.bands.isEmpty ? [_anyTime(data)] : data.bands {
    for (var index = 0; index < data.pool.length; index++) {
      final entry = data.pool[index];
      final tagIds = entry.tagIds.toSet();
      _entryTags.add(tagIds);
      for (final tagId in tagIds) {
        (_entriesByTag[tagId] ??= []).add(index);
      }
    }
  }

  final RecruitData data;
  final Map<int, int> _tagOrder;
  final Map<int, RecruitTag> _tagsById;
  final Map<String, RecruitPoolEntry> _entriesById;
  final List<RecruitBand> _bands;

  /// The tags of `data.pool[index]`.
  final List<Set<int>> _entryTags = [];

  /// Tag id to the indices in `data.pool` that answer to it.
  final Map<int, List<int>> _entriesByTag = {};
  final Map<int, List<RecruitCombination>> _guaranteed = {};

  /// A region whose time table could not be read still has tags and a pool:
  /// one band without a time. It allows every rarity of the pool but the
  /// highest when a tag forces that one, which is how the real table treats
  /// six-stars; the rest of the real table cannot be guessed.
  static RecruitBand _anyTime(RecruitData data) {
    final forced = {
      for (final rarities in data.specialTagRarities.values) ...rarities,
    };
    final rarities = {for (final entry in data.pool) entry.rarity}.toList()
      ..sort();
    if (rarities.length > 1 && forced.contains(rarities.last)) {
      rarities.removeLast();
    }
    return RecruitBand(
      minMinutes: 0,
      maxMinutes: 0,
      minRarity: rarities.isEmpty ? 0 : rarities.first,
      maxRarity: rarities.isEmpty ? 0 : rarities.last,
    );
  }

  /// Ordered by time; the last one is the longest recruitment. Never empty:
  /// without a time table it is one band with `maxMinutes` 0.
  List<RecruitBand> get bands => _bands;

  RecruitBand get longestBand => _bands.last;

  /// Whether the region's time table was read, so times can be shown.
  bool get hasTimes => data.bands.isNotEmpty;

  /// The band a timer set to [minutes] falls in when that is not the
  /// longest one; null for the longest, for no time and without a time
  /// table.
  RecruitBand? shorterBand(int? minutes) {
    if (minutes == null || !hasTimes) {
      return null;
    }
    for (final band in _bands) {
      if (minutes <= band.maxMinutes) {
        return identical(band, _bands.last) ? null : band;
      }
    }
    return null;
  }

  RecruitTag? tag(int tagId) => _tagsById[tagId];

  RecruitPoolEntry? entry(String operatorId) => _entriesById[operatorId];

  RecruitTagGroup groupOf(int tagId) {
    if (_rarityTagIds.contains(tagId) ||
        data.specialTagRarities.containsKey(tagId)) {
      return RecruitTagGroup.rarity;
    }
    if (_positionTagIds.contains(tagId)) {
      return RecruitTagGroup.position;
    }
    if (_professionTagIds.contains(tagId)) {
      return RecruitTagGroup.profession;
    }
    return RecruitTagGroup.affix;
  }

  /// The region's tags of [group], in the table's order.
  List<RecruitTag> tagsIn(RecruitTagGroup group) => [
        for (final tag in data.tags)
          if (groupOf(tag.id) == group) tag,
      ];

  /// The tags that force a rarity, with the rarities, in the table's order.
  List<(RecruitTag, List<int>)> get specialTags => [
        for (final tag in data.tags)
          if (data.specialTagRarities[tag.id] case final rarities?
              when rarities.isNotEmpty)
            (tag, rarities),
      ];

  /// The tags that match nobody the longest recruitment returns, each with
  /// what it gives at the longest time that does (Robot, Starter).
  List<RecruitCombination> get shorterTimeTags => [
        for (final tag in data.tags)
          if (evaluate([tag.id]) case final result? when result.shorterTime)
            result,
      ];

  /// What [tagIds] return, or null when they match nobody at any time.
  ///
  /// With [atMost] (one of [bands]) the timer is set in that band, so the
  /// longer ones are not tried. With [including], the longest band in which
  /// that operator is among the candidates is used instead, and the result
  /// is null when there is none.
  RecruitCombination? evaluate(
    Iterable<int> tagIds, {
    String? including,
    RecruitBand? atMost,
  }) {
    final tags = _ordered(tagIds);
    if (tags.isEmpty) {
      return null;
    }
    final matching = _matching(tags);
    if (matching.isEmpty) {
      return null;
    }
    final forced = <int>{
      for (final tagId in tags) ...?data.specialTagRarities[tagId],
    };
    List<RecruitPoolEntry> inBand(int index) {
      final band = _bands[index];
      return [
        for (final entry in matching)
          if ((entry.rarity >= band.minRarity &&
                  entry.rarity <= band.maxRarity) ||
              forced.contains(entry.rarity))
            entry,
      ];
    }

    final last = _bands.length - 1;
    final chosen = atMost == null ? -1 : _bands.indexOf(atMost);
    for (var index = chosen < 0 ? last : chosen; index >= 0; index--) {
      final candidates = inBand(index);
      if (candidates.isEmpty ||
          (including != null &&
              !candidates.any((entry) => entry.operatorId == including))) {
        continue;
      }
      // The neighbouring bands that return the same operators.
      var shortest = index;
      while (shortest > 0 && _sameEntries(inBand(shortest - 1), candidates)) {
        shortest--;
      }
      var longest = index;
      while (longest < last && _sameEntries(inBand(longest + 1), candidates)) {
        longest++;
      }
      // Operators of one rarity keep the pool's order.
      final rarities = {for (final entry in candidates) entry.rarity}.toList()
        ..sort((left, right) => right.compareTo(left));
      return RecruitCombination(
        tagIds: tags,
        band: _bands[index],
        minMinutes: _bands[shortest].minMinutes,
        maxMinutes: _bands[longest].maxMinutes,
        shorterTime: longest != last,
        anyShorterTime: shortest == 0,
        candidates: [
          for (final rarity in rarities)
            for (final entry in candidates)
              if (entry.rarity == rarity) entry,
        ],
      );
    }
    return null;
  }

  /// What sets [result], which this engine gave, apart from what [earlier]
  /// (the same region's without the coming operators) gives for the same
  /// tags; null when both give the same operators at the same times.
  /// [including] and [atMost] are the ones [result] was asked for with.
  RecruitChange? changeSince(
    RecruitEngine earlier,
    RecruitCombination result, {
    String? including,
    RecruitBand? atMost,
  }) {
    final before = earlier.evaluate(
      result.tagIds,
      including: including,
      atMost: atMost,
    );
    final known = {
      for (final entry in before?.candidates ?? const <RecruitPoolEntry>[])
        entry.operatorId,
    };
    final added = [
      for (final entry in result.candidates)
        if (!known.contains(entry.operatorId)) entry,
    ];
    final same = before != null &&
        added.isEmpty &&
        before.candidates.length == result.candidates.length &&
        before.minMinutes == result.minMinutes &&
        before.maxMinutes == result.maxMinutes;
    return same ? null : RecruitChange(before: before, added: added);
  }

  /// What is left of the combinations [earlier] lists in [guaranteed] for
  /// [minRarity] and that no longer guarantee it, in the order of that list.
  List<RecruitCombination> lostGuarantees(
    RecruitEngine earlier,
    int minRarity,
  ) =>
      [
        for (final before in earlier.guaranteed(minRarity))
          if (evaluate(before.tagIds) case final now?
              when now.shorterTime || now.guaranteedRarity < minRarity)
            now,
      ];

  /// Every combination of one to [recruitCombinationSize] of the [selected]
  /// tags that matches someone: highest guarantee first, then the fewest
  /// candidates (the result that says most), then the fewest tags. [atMost]
  /// is the band the timer is set in, as for [evaluate].
  List<RecruitCombination> combinations(
    Iterable<int> selected, {
    RecruitBand? atMost,
  }) {
    final results = [
      for (final subset in _subsets(_ordered(selected)))
        if (evaluate(subset, atMost: atMost) case final result?) result,
    ];
    results.sort(_byGuarantee);
    return results;
  }

  /// The shortest tag combinations that guarantee [minRarity] or better at
  /// the longest recruitment: no smaller part of one does so too. The tags
  /// that force a rarity are left out, as each is such a combination by
  /// itself.
  List<RecruitCombination> guaranteed(int minRarity) {
    return _guaranteed[minRarity] ??= _findGuaranteed(minRarity);
  }

  List<RecruitCombination> _findGuaranteed(int minRarity) {
    final tags = [
      for (final tag in data.tags)
        if (!data.specialTagRarities.containsKey(tag.id)) tag.id,
    ];
    final found = <RecruitCombination>[];
    // By size, so every smaller part of a combination was judged before it.
    final qualifying = <String>{};
    for (var size = 1; size <= recruitCombinationSize; size++) {
      final ofSize = <String>[];
      for (final subset in _subsets(tags, exactly: size)) {
        if (_subsets(subset)
            .any((part) => qualifying.contains(part.join(',')))) {
          continue;
        }
        final result = evaluate(subset);
        if (result != null &&
            !result.shorterTime &&
            result.guaranteedRarity >= minRarity) {
          found.add(result);
          ofSize.add(subset.join(','));
        }
      }
      qualifying.addAll(ofSize);
    }
    // A list to look a tag up in: by rarity, then in the tag order.
    found.sort((left, right) {
      final byRarity = right.guaranteedRarity.compareTo(left.guaranteedRarity);
      return byRarity != 0 ? byRarity : _byTags(left, right);
    });
    return found;
  }

  /// The tag combinations that can return [operatorId], the narrowest
  /// first. A combination is left out when a part of it has the same
  /// candidates: the extra tag would only be one more to lose.
  ///
  /// Each is judged in the longest band that returns the operator. A
  /// two-star operator also comes at shorter times, where the same tags can
  /// have other candidates: the result's `minMinutes` says where it ends.
  List<RecruitCombination> combinationsFor(String operatorId) {
    final entry = _entriesById[operatorId];
    if (entry == null) {
      return const [];
    }
    final all = <String, RecruitCombination>{
      for (final subset in _subsets(_ordered(entry.tagIds)))
        if (evaluate(subset, including: operatorId) case final result?)
          subset.join(','): result,
    };
    final results = [
      for (final result in all.values)
        if (!_subsets(result.tagIds).any((part) {
          final smaller = all[part.join(',')];
          return part.length < result.tagIds.length &&
              smaller != null &&
              smaller.band == result.band &&
              smaller.candidates.length == result.candidates.length;
        }))
          result,
    ];
    results.sort((left, right) {
      final byCandidates =
          left.candidates.length.compareTo(right.candidates.length);
      if (byCandidates != 0) {
        return byCandidates;
      }
      final byTime = right.band.maxMinutes.compareTo(left.band.maxMinutes);
      if (byTime != 0) {
        return byTime;
      }
      return _byTags(left, right);
    });
    return results;
  }

  /// [tagIds] without unknown ids and repeats, in the tag list's order.
  List<int> _ordered(Iterable<int> tagIds) {
    return {
      for (final tagId in tagIds)
        if (_tagOrder.containsKey(tagId)) tagId,
    }.toList()
      ..sort((left, right) => _tagOrder[left]!.compareTo(_tagOrder[right]!));
  }

  /// The pool entries that answer to every one of [tags].
  List<RecruitPoolEntry> _matching(List<int> tags) {
    final first = _entriesByTag[tags.first] ?? const <int>[];
    return [
      for (final index in first)
        if (tags.skip(1).every(_entryTags[index].contains)) data.pool[index],
    ];
  }

  /// Both lists come from one filter over the same entries, so equal
  /// lists have equal entries at every place.
  static bool _sameEntries(
    List<RecruitPoolEntry> left,
    List<RecruitPoolEntry> right,
  ) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index++) {
      if (!identical(left[index], right[index])) {
        return false;
      }
    }
    return true;
  }

  /// The non-empty parts of [tags] with at most [recruitCombinationSize]
  /// tags (or [exactly] that many), each in the order of [tags].
  Iterable<List<int>> _subsets(List<int> tags, {int? exactly}) sync* {
    final count = tags.length;
    for (var first = 0; first < count; first++) {
      if (exactly == null || exactly == 1) {
        yield [tags[first]];
      }
      for (var second = first + 1; second < count; second++) {
        if (exactly == null || exactly == 2) {
          yield [tags[first], tags[second]];
        }
        if (exactly != null && exactly != 3) {
          continue;
        }
        for (var third = second + 1; third < count; third++) {
          yield [tags[first], tags[second], tags[third]];
        }
      }
    }
  }

  int _byGuarantee(RecruitCombination left, RecruitCombination right) {
    final byRarity = right.guaranteedRarity.compareTo(left.guaranteedRarity);
    if (byRarity != 0) {
      return byRarity;
    }
    final byCandidates =
        left.candidates.length.compareTo(right.candidates.length);
    return byCandidates != 0 ? byCandidates : _byTags(left, right);
  }

  int _byTags(RecruitCombination left, RecruitCombination right) {
    final bySize = left.tagIds.length.compareTo(right.tagIds.length);
    if (bySize != 0) {
      return bySize;
    }
    for (var index = 0; index < left.tagIds.length; index++) {
      final byTag = _tagOrder[left.tagIds[index]]!
          .compareTo(_tagOrder[right.tagIds[index]]!);
      if (byTag != 0) {
        return byTag;
      }
    }
    return 0;
  }
}

/// The tags a typed [input] names, in the order typed.
///
/// The input is split at spaces and commas. A word names the tag whose name
/// it is (ignoring case, spaces and hyphens) or else the only tag whose name
/// starts with it; a word several tags start with names none. Words are
/// first tried together against the names that have as many words, so a
/// name of several words ("Top Operator") is one tag and its second word is
/// not read again, while two words that each name nothing ("s n") do not
/// add up to a tag ("Sniper").
List<int> matchRecruitTags(String input, List<RecruitTag> tags) {
  final words = [
    for (final word in input.split(_wordBreak))
      if (_bare(word).isNotEmpty) _bare(word),
  ];
  final names = {for (final tag in tags) tag.id: _bare(tag.name)};
  final wordCounts = {
    for (final tag in tags)
      tag.id:
          tag.name.split(_nameBreak).where((word) => word.isNotEmpty).length,
  };
  // The tag [text] names among those whose name has [wordCount] words or
  // more.
  int? named(String text, int wordCount) {
    int? prefixed;
    var prefixCount = 0;
    for (final MapEntry(key: id, value: name) in names.entries) {
      if (wordCounts[id]! < wordCount) {
        continue;
      }
      if (name == text) {
        return id;
      }
      if (name.startsWith(text)) {
        prefixed = id;
        prefixCount++;
      }
    }
    return prefixCount == 1 ? prefixed : null;
  }

  final found = <int>{};
  var index = 0;
  while (index < words.length) {
    var taken = 1;
    for (var length = words.length - index; length >= 1; length--) {
      final id = named(words.sublist(index, index + length).join(), length);
      if (id != null) {
        found.add(id);
        taken = length;
        break;
      }
    }
    index += taken;
  }
  return found.toList();
}

final _wordBreak = RegExp(r'[\s,，、/]+');

/// What parts the words of a tag's name: spaces and hyphens.
final _nameBreak = RegExp(r'[\s\-‐-―]+');

/// [text] in lower case without spaces and hyphens.
String _bare(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[\s\-‐-―]'), '');
