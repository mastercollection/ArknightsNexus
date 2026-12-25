import '../../domain/recruit_data.dart';
import '../../raw_models/character.dart';

/// Reads public recruitment from `gacha_table.json`.
///
/// The table names the recruitable operators only in the rules text the
/// game shows (`recruitDetail`): one line of names per rarity under a line
/// of stars. The names are matched to the character table here, so the
/// snapshot holds ids.
class RecruitNormalizer {
  const RecruitNormalizer();

  /// [gachaTable] is the decoded table, or null when the region has none.
  ///
  /// Never throws: recruitment is one tool, and a table that is missing or
  /// has changed shape must not cost the region its snapshot. What could not
  /// be read is said in [RecruitData.problem].
  RecruitData normalize(Object? gachaTable, RawCharacterTable characters) {
    if (gachaTable == null) {
      return const RecruitData(problem: 'gacha_table.json is missing');
    }
    try {
      return _normalize(gachaTable, characters);
    } catch (error) {
      return RecruitData(problem: 'gacha_table.json could not be read: $error');
    }
  }

  RecruitData _normalize(Object gachaTable, RawCharacterTable characters) {
    if (gachaTable is! Map) {
      return const RecruitData(problem: 'gacha_table.json is not an object');
    }
    final problems = <String>[];

    final tags = _tags(gachaTable['gachaTags']);
    if (tags.isEmpty) {
      problems.add('no gachaTags');
    }
    final special = _specialTagRarities(gachaTable['specialTagRarityTable']);
    final bands = _bands(gachaTable['recruitRarityTable']);
    if (bands.isEmpty) {
      problems.add('no recruitRarityTable');
    }

    final pool = <RecruitPoolEntry>[];
    final detail = gachaTable['recruitDetail'];
    if (detail is! String || detail.trim().isEmpty) {
      problems.add('no recruitDetail');
    } else {
      final names = _poolNames(detail);
      if (names.isEmpty) {
        problems.add('recruitDetail lists no operators');
      }
      final unmatched = _match(names, characters, tags, special, pool);
      if (unmatched.isNotEmpty) {
        problems.add(
          '${unmatched.length} pool '
          '${unmatched.length == 1 ? 'name matches' : 'names match'} '
          'no operator: ${unmatched.join(', ')}',
        );
      }
    }

    // The table also lists tags recruitment never offers (a male and a
    // female one in four regions). A tag nobody in the pool answers to
    // would be a choice that finds no one.
    final answered = {for (final entry in pool) ...entry.tagIds};
    return RecruitData(
      tags: [
        for (final tag in tags)
          if (answered.contains(tag.id)) tag,
      ],
      pool: pool,
      bands: bands,
      specialTagRarities: special,
      problem: problems.isEmpty ? null : problems.join('; '),
    );
  }

  List<RecruitTag> _tags(Object? gachaTags) {
    final tags = <RecruitTag>[];
    if (gachaTags is! List) {
      return tags;
    }
    for (final tag in gachaTags) {
      if (tag is! Map) {
        continue;
      }
      final id = tag['tagId'];
      final name = tag['tagName'];
      final group = tag['tagGroup'];
      if (id is num && name is String && name.trim().isNotEmpty) {
        tags.add(
          RecruitTag(
            id: id.toInt(),
            name: name.trim(),
            group: group is num ? group.toInt() : 0,
          ),
        );
      }
    }
    return tags;
  }

  Map<int, List<int>> _specialTagRarities(Object? table) {
    final result = <int, List<int>>{};
    if (table is! Map) {
      return result;
    }
    for (final MapEntry(:key, :value) in table.entries) {
      final id = int.tryParse('$key');
      if (id == null || value is! List) {
        continue;
      }
      result[id] = [
        for (final rarity in value)
          if (rarity is num) rarity.toInt() + _rarityOffset,
      ];
    }
    return result;
  }

  /// One band per run of recruitment times with the same rarities; the
  /// table has an entry every ten minutes.
  List<RecruitBand> _bands(Object? table) {
    if (table is! Map) {
      return const [];
    }
    final rows = <(int, int, int)>[];
    for (final MapEntry(:key, :value) in table.entries) {
      final minutes = int.tryParse('$key');
      if (minutes == null || value is! Map) {
        continue;
      }
      final start = value['rarityStart'];
      final end = value['rarityEnd'];
      if (start is num && end is num) {
        rows.add((minutes, start.toInt(), end.toInt()));
      }
    }
    rows.sort((left, right) => left.$1.compareTo(right.$1));

    final bands = <RecruitBand>[];
    for (final (minutes, start, end) in rows) {
      final minRarity = start + _rarityOffset;
      final maxRarity = end + _rarityOffset;
      final last = bands.isEmpty ? null : bands.last;
      if (last != null &&
          last.minRarity == minRarity &&
          last.maxRarity == maxRarity) {
        bands[bands.length - 1] = RecruitBand(
          minMinutes: last.minMinutes,
          maxMinutes: minutes,
          minRarity: minRarity,
          maxRarity: maxRarity,
        );
      } else {
        bands.add(
          RecruitBand(
            minMinutes: minutes,
            maxMinutes: minutes,
            minRarity: minRarity,
            maxRarity: maxRarity,
          ),
        );
      }
    }
    return bands;
  }

  /// The names of [detail] with the rarity (1 to 6) of the star line above
  /// them, in the text's order.
  List<(int, String)> _poolNames(String detail) {
    final names = <(int, String)>[];
    // The CN table writes the break after the stars as a literal `\n`.
    final lines =
        detail.replaceAll(r'\n', '\n').replaceAll('\r', '').split('\n');
    int? rarity;
    for (final rawLine in lines) {
      final line = rawLine.replaceAll(_markup, '').trim();
      if (line.isEmpty) {
        continue;
      }
      if (_stars.hasMatch(line)) {
        rarity = line.length;
        continue;
      }
      if (_separator.hasMatch(line)) {
        rarity = null;
        continue;
      }
      if (rarity == null) {
        continue;
      }
      for (final name in line.split('/')) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) {
          names.add((rarity, trimmed));
        }
      }
    }
    return names;
  }

  /// Adds a [pool] entry per name that is an operator and returns the names
  /// that are not.
  ///
  /// A name is an operator's when exactly one obtainable operator has it;
  /// when several do, the one of the star line's rarity. A name no operator
  /// has is given to the one operator of that rarity, not otherwise in the
  /// pool, whose name
  /// - is the same apart from punctuation and spaces (the EN rules text
  ///   writes Justice Knight for the operator its character table calls
  ///   'Justice Knight'), or else
  /// - is as long and differs in a single character (the TW rules text
  ///   writes 奧斯塔 for the operator its character table calls 奥斯塔).
  List<String> _match(
    List<(int, String)> names,
    RawCharacterTable characters,
    List<RecruitTag> tags,
    Map<int, List<int>> special,
    List<RecruitPoolEntry> pool,
  ) {
    final byName = <String, List<String>>{};
    for (final MapEntry(key: id, value: character)
        in characters.characters.entries) {
      if (_isOperator(character)) {
        (byName[character.name.trim()] ??= []).add(id);
      }
    }

    final matched = <String>{};
    final pending = <(int, String)>[];
    for (final (rarity, name) in names) {
      final ids = byName[name] ?? const <String>[];
      final sameRarity = [
        for (final id in ids)
          if (characters.characters[id]!.rarity == rarity) id,
      ];
      final id = ids.length == 1
          ? ids.single
          : sameRarity.length == 1
              ? sameRarity.single
              : null;
      if (id == null) {
        pending.add((rarity, name));
      } else {
        matched.add(id);
      }
    }

    final unmatched = <String>[];
    for (final (rarity, name) in pending) {
      List<String> candidates(bool Function(String operatorName) alike) => [
            for (final MapEntry(key: id, value: character)
                in characters.characters.entries)
              if (_isOperator(character) &&
                  character.rarity == rarity &&
                  !matched.contains(id) &&
                  alike(character.name.trim()))
                id,
          ];

      final bare = _bare(name);
      final runes = name.runes.toList();
      var found = candidates(
        (operatorName) => bare.isNotEmpty && _bare(operatorName) == bare,
      );
      if (found.isEmpty) {
        found = candidates(
          (operatorName) => _differsByOne(runes, operatorName.runes.toList()),
        );
      }
      if (found.length == 1) {
        matched.add(found.single);
      } else {
        unmatched.add(name);
      }
    }

    final tagIdsByName = {for (final tag in tags) tag.name: tag.id};
    final knownTagIds = {for (final tag in tags) tag.id};
    // In the character table's order, so the block does not depend on how
    // the rules text happens to list the names.
    for (final MapEntry(key: id, value: character)
        in characters.characters.entries) {
      if (!matched.contains(id)) {
        continue;
      }
      final tagIds = <int>{
        if (_professionTagIds[character.profession] case final tagId?) tagId,
        if (_positionTagIds[character.position] case final tagId?) tagId,
        for (final MapEntry(key: tagId, value: rarities) in special.entries)
          if (rarities.contains(character.rarity)) tagId,
        for (final tagName in character.tagList)
          if (tagIdsByName[tagName.trim()] case final tagId?) tagId,
      }.where(knownTagIds.contains).toList()
        ..sort();
      pool.add(
        RecruitPoolEntry(
          operatorId: id,
          rarity: character.rarity,
          tagIds: tagIds,
        ),
      );
    }
    return unmatched;
  }

  bool _isOperator(RawCharacterEntry character) =>
      !character.isNotObtainable &&
      character.profession != 'TOKEN' &&
      character.profession != 'TRAP';

  /// [name] without punctuation and spaces.
  String _bare(String name) => name.replaceAll(_notLetterOrDigit, '');

  /// Whether the names are at least three characters, equally long and
  /// differ at exactly one place.
  bool _differsByOne(List<int> left, List<int> right) {
    if (left.length != right.length || left.length < 3) {
      return false;
    }
    var differences = 0;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) {
        differences++;
      }
    }
    return differences == 1;
  }
}

/// The table counts rarity from 0; operators carry 1 to 6.
const _rarityOffset = 1;

final _markup = RegExp(r'<@[^>]*>|</>');
final _stars = RegExp(r'^★+$');
final _separator = RegExp(r'^-{3,}$');
final _notLetterOrDigit = RegExp(r'[^\p{L}\p{N}]', unicode: true);

/// The class tags' ids, which are the same on every server. The table names
/// the tags only in the region's language, so nothing in it links a tag to
/// the character table's profession value.
const _professionTagIds = {
  'WARRIOR': 1,
  'SNIPER': 2,
  'TANK': 3,
  'MEDIC': 4,
  'SUPPORT': 5,
  'CASTER': 6,
  'SPECIAL': 7,
  'PIONEER': 8,
};

/// The position tags' ids, as for [_professionTagIds].
const _positionTagIds = {'MELEE': 9, 'RANGED': 10};
