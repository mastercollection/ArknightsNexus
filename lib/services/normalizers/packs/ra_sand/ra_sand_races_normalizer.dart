import '../../../../domain/packs/ra_sand.dart';
import '../../../../raw_models/ra_sand_table.dart';

/// The races of the originium slugs.
RaSandRaces normalizeRaSandRaces(RawSandRow season) {
  final racing = season.row('racingData');
  final constants = racing.row('constData');
  final most = constants.numbers('racerMaxValue');
  final sites = season.rows('stageData');
  final itemOfWild = racing.texts('enemyItemMap');
  final wild = {
    for (final MapEntry(:key, :value) in itemOfWild.entries) value: key,
  };
  final racers = racing.rows('racerBasicInfo')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return RaSandRaces(
    attributes: [
      for (final (index, name)
          in constants.strings('attributeNameList').indexed)
        (name.trim(), index < most.length ? most[index] : 0),
    ],
    racers: [
      for (final row in racers)
        RaSandRacer(
          id: row.text('racerId'),
          name: row.text('racerName'),
          itemId: row.text('itemId'),
          wildId: wild[row.text('itemId')] ?? '',
          values: row.numbers('attributeMaxValue'),
        ),
    ],
    bornName: constants.text('bornTalentTitle'),
    learnedName: constants.text('learnedTalentTitle'),
    traits: [
      for (final row in racing.rows('racerTalentInfo'))
        RaSandRaceTrait(
          text: row.text('desc'),
          isBorn: row.text('talentType') == 'BORN',
        ),
    ],
    items: [
      for (final row in racing.rows('racingItemInfo'))
        RaSandRaceItem(
          name: row.text('name'),
          text: _raceItemText(row.text('name'), sites),
          seconds: _seconds(row),
        ),
    ],
    medals: [
      for (final row in racing.rows('racerMedalInfo'))
        RaSandMedal(
          name: row.text('name'),
          text: row.text('desc'),
          siteId: _raceOf(row.text('desc'), sites),
        ),
    ],
  );
}

/// What an item of the races does stands only in the texts of the sites with
/// a race, a line per item: `<@lv.description><Booster></> Speeds up ...`.
String _raceItemText(String name, List<RawSandRow> sites) {
  if (name.isEmpty) {
    return '';
  }
  final mark = '<$name></>';
  for (final site in sites) {
    for (final line in site.text('description').split('\n')) {
      final at = line.indexOf(mark);
      if (at >= 0) {
        return line.substring(at + mark.length).trim();
      }
    }
  }
  return '';
}

num _seconds(RawSandRow row) {
  for (final entry in row.rows('blackboard')) {
    if (entry.text('key') == 'duration') {
      final value = entry.json['value'];
      return value is num ? value : 0;
    }
  }
  return 0;
}

/// The site a medal is won at: the only one whose name its text has.
String _raceOf(String text, List<RawSandRow> sites) {
  final found = [
    for (final site in sites)
      if (site.text('name').isNotEmpty && text.contains(site.text('name')))
        site.text('stageId'),
  ];
  return found.length == 1 ? found.single : '';
}

/// The part of the effects' ids that stands for a class.
const _effectClasses = {
  'WARRIOR': 'guard',
  'SPECIAL': 'special',
  'SNIPER': 'sniper',
  'PIONEER': 'pioneer',
  'MEDIC': 'medic',
  'TANK': 'tank',
  'CASTER': 'caster',
  'SUPPORT': 'support',
};

RaSandLogistics normalizeRaSandLogistics(RawSandRow season) {
  final constants = season.row('basicConst');
  final rows = season.rows('logisticsData')
    ..sort((a, b) => a.number('sortId').compareTo(b.number('sortId')));
  return RaSandLogistics(
    baseLevel: constants.number('logisticsUnlockLevel'),
    places: constants.number('logisticsPosLimit'),
    drinks: constants.number('logisticsDrinkCost'),
    effects: [
      for (final row in rows)
        RaSandLogisticsEffect(
          profession: row.text('profession'),
          text: row.text('desc'),
          values: row.strings('levelParams'),
          inBattle: _logisticsEffects(
            season,
            _effectClasses[row.text('profession')],
            row.strings('levelParams').length,
          ),
        ),
    ],
    ranks: _ranks(season.row('logisticsCharMapping')),
  );
}

/// The effects of a class by level. The table does not link them:
/// `entry_guard_3` is read as the third level of the guards.
List<String> _logisticsEffects(RawSandRow season, String? name, int levels) {
  final effects = [
    for (var level = 1; level <= levels; level++)
      name == null ? '' : season.effectText('entry_${name}_$level'),
  ];
  return effects.every((text) => text.isEmpty) ? const [] : effects;
}

/// Rarity from 0, then elite, then the steps of the level. Steps that change
/// nothing are one.
List<RaSandLogisticsRank> _ranks(RawSandRow mapping) {
  final ranks = <RaSandLogisticsRank>[];
  for (final MapEntry(key: rarity, value: elites)
      in {for (final id in mapping.json.keys) id: mapping.row(id)}.entries) {
    for (final elite in elites.json.keys) {
      for (final row in elites.rows(elite)) {
        final rank = RaSandLogisticsRank(
          stars: (int.tryParse(rarity) ?? 0) + 1,
          elite: int.tryParse(elite) ?? 0,
          maxLevel: row.number('levelUpperLimit'),
          value: row.number('charUpperLimit'),
        );
        final last = ranks.lastOrNull;
        if (last != null &&
            last.stars == rank.stars &&
            last.elite == rank.elite &&
            last.value == rank.value) {
          ranks.removeLast();
        }
        ranks.add(rank);
      }
    }
  }
  return ranks;
}
