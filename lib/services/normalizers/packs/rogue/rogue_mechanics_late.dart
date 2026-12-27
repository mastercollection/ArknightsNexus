import '../../../../domain/packs/rogue_mechanics.dart';
import '../../../../raw_models/raw_helpers.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_mechanics_rows.dart';
import 'rogue_theme.dart';

/// Sarkaz: the ages, the thoughts and what the squad makes of them.
List<RogueMechanicSection> rogueMechanics4(RogueTheme theme) {
  final types = {
    for (final row in rogueRows(theme.module('fragment', 'fragmentTypeData')))
      rogueString(row, 'type'): row,
  };
  String typeName(String type) => rogueString(types[type] ?? {}, 'typeName');
  String pairOf(RogueRow row) =>
      rawStringList(row['fragmentTypeList']).map(typeName).join(' + ');

  final recipes = rawMapOf(
    theme.module('fragment', 'alchemyData'),
    (row) => row,
  );
  final upgradeCost = {
    for (final node
        in rogueRows(theme.module('nodeUpgrade', 'nodeUpgradeDataMap')))
      for (final upgrade in rogueRows(node['permItemList']))
        rogueString(upgrade, 'costItemId'),
  };
  String costOf(RogueRow upgrade) {
    final item = theme.named(rogueString(upgrade, 'costItemId'));
    return '${item == null ? '' : '${item.name} '}'
        '×${rawInt(upgrade, 'costItemCount')}';
  }

  return [
    ...rogueSection(
      'ages',
      rogueSteppedEntries(
        rogueRows(theme.module('disaster', 'disasterData')),
        by: 'type',
      ),
    ),
    ...rogueSection(
      'thoughts',
      [
        for (final row in rogueRows(theme.module('fragment', 'fragmentData')))
          if (theme.named(rogueString(row, 'id')) case final item?)
            rogueItemEntry(
              item,
              group: typeName(rogueString(row, 'type')),
              facts: {
                'rarity': '${rawInt(row, 'value')}',
                'toil': '${rawInt(row, 'weight')}',
              },
            ),
      ],
      text: _typeTexts(types.values),
    ),
    ...rogueSection('interpretation', [
      for (final MapEntry(key: pair, value: rows)
          in _recipesByPair(recipes.values, pairOf).entries)
        RogueMechanic(
          id: rows.first.id,
          name: pair,
          facts: {
            if (_overrideOf(theme, rows.first.row, recipes, pairOf)
                case final text?)
              'instead': text,
          },
          levels: [
            for (final (id: _, :row) in rows)
              RogueMechanicLevel(
                label: '@rarity.${rogueString(row, 'poolRarity')}',
                facts: {
                  if (rawInt(row, 'fragmentSquareSum') case final sum
                      when sum > 0)
                    'raritySquares': '≥ $sum',
                  for (final (fact, key) in const [
                    ('relicChance', 'relicProp'),
                    ('shieldChance', 'shieldProp'),
                    ('hopeChance', 'populationProp'),
                  ])
                    if (rawDouble(row, key) case final chance when chance > 0)
                      fact: '${(chance * 100).round()}%',
                },
              ),
          ],
        ),
    ]),
    ...rogueSection('formulas', [
      for (final MapEntry(key: id, value: row) in rawMapOf(
        theme.module('fragment', 'alchemyFormulaData'),
        (row) => row,
      ).entries)
        if (theme.named(rogueString(row, 'rewardId')) case final reward?)
          RogueMechanic(
            id: id,
            name: reward.name,
            effect: reward.usage,
            facts: {
              'from': [
                for (final part in rawStringList(row['fragmentIds']))
                  if (theme.named(part) case final item?) item.name,
              ].join(' + '),
            },
            relicIds: [
              if (theme.relicOf(reward.id) case final relic?) relic,
            ],
          ),
    ]),
    if (upgradeCost.isNotEmpty)
      ...rogueSection('upgrades', [
        for (final node
            in rogueRows(theme.module('nodeUpgrade', 'nodeUpgradeDataMap')))
          for (final (kind, table) in const [
            ('permanent', 'permItemList'),
            ('thisRun', 'tempItemList'),
          ])
            RogueMechanic(
              id: '${rogueString(node, 'nodeType')}_$kind',
              name: theme.raw.nodeTypes[rogueString(node, 'nodeType')]?.name ??
                  '',
              group: '@upgrade.$kind',
              levels: [
                for (final upgrade in rogueRows(node[table]))
                  RogueMechanicLevel(
                    effect: rogueString(upgrade, 'desc'),
                    facts: {'cost': costOf(upgrade)},
                  ),
              ],
            ),
      ]),
  ];
}

typedef _Recipe = ({String id, RogueRow row});

/// The recipes of a pair, the one for the rarest thoughts first.
Map<String, List<_Recipe>> _recipesByPair(
  Iterable<RogueRow> recipes,
  String Function(RogueRow row) pairOf,
) {
  final pairs = <String, List<_Recipe>>{};
  for (final row in recipes) {
    (pairs[pairOf(row)] ??= []).add(
      (id: rawStringList(row['fragmentTypeList']).join('_'), row: row),
    );
  }
  for (final rows in pairs.values) {
    rows.sort(
      (a, b) => rawInt(b.row, 'fragmentSquareSum')
          .compareTo(rawInt(a.row, 'fragmentSquareSum')),
    );
  }
  return pairs;
}

/// The recipe some squads get instead, and which squads do.
String? _overrideOf(
  RogueTheme theme,
  RogueRow recipe,
  Map<String, RogueRow> recipes,
  String Function(RogueRow row) pairOf,
) {
  final other = recipes[rogueString(recipe, 'overrideRecipeId')];
  final squads = {
    for (final id in rawStringList(recipe['overrideConditionBandIds']))
      if (theme.named(id) case final item?) item.name,
  };
  if (other == null || squads.isEmpty) {
    return null;
  }
  return '${squads.join(', ')} → ${pairOf(other)}, '
      '≥ ${rawInt(other, 'fragmentSquareSum')}';
}

String _typeTexts(Iterable<RogueRow> types) => [
      for (final type in types)
        if (rogueString(type, 'typeDesc') case final text when text.isNotEmpty)
          '${rogueString(type, 'typeName')}: $text',
    ].join('\n');

/// Sui: the Tongbao, what is stamped on them and the hours of Sui.
List<RogueMechanicSection> rogueMechanics5(RogueTheme theme) {
  final wrath = rogueRows(theme.module('wrath', 'wrathData'));
  final archive = rawMap(rawMap(theme.raw.lists['archiveComp'])['copper']);
  final divinations = rogueRowsBy(
    rogueRows(theme.module('copper', 'copperDivineData')),
    'groupId',
  );
  return [
    ...rogueSection('coins', _coinsOf(theme, archive)),
    ...rogueSection('gildings', [
      for (final row in rogueRows(theme.module('copper', 'copperGildTypeData')))
        RogueMechanic(
          id: rogueString(row, 'gildTypeId'),
          name: rogueString(row, 'gildName'),
          effect: rogueString(row, 'gildDesc'),
        ),
    ]),
    ...rogueSection('luck', [
      for (final row in rogueRows(archive['luckyLevels']))
        RogueMechanic(
          id: rogueString(row, 'luckyLevel'),
          name: rogueString(row, 'luckyName'),
          effect: rogueString(row, 'luckyUsage'),
          text: rogueString(row, 'luckyDesc'),
        ),
    ]),
    // The table names neither the encounter a toss is in nor the zone, so
    // tosses with the same results cannot be told apart: each is listed once.
    ...rogueSection(
      'tosses',
      rogueDistinct(
        [
          for (final MapEntry(key: id, value: rows) in divinations.entries)
            RogueMechanic(
              id: id,
              group: '@toss.${rogueString(rows.first, 'divineType')}',
              levels: [
                for (final MapEntry(key: result, value: ways)
                    in rogueRowsBy(rows, 'resultType').entries)
                  RogueMechanicLevel(
                    label: '@result.$result',
                    effect: {
                      for (final way in ways) rogueString(way, 'showDesc'),
                    }.join('\n'),
                  ),
              ],
            ),
        ],
        (toss) => (
          toss.group,
          [
            for (final level in toss.levels) '${level.label}: ${level.effect}',
          ].join('\n'),
        ),
      ),
    ),
    ...rogueSection(
      'hours',
      rogueSteppedEntries(
        // The pacified state has level 0 and is what they end in.
        [
          ...wrath.where((row) => row['isPacified'] != true),
          ...wrath.where((row) => row['isPacified'] == true),
        ],
        by: 'group',
      ),
    ),
  ];
}

/// One entry per Tongbao. The table has a row for each together with every
/// gilding and every state, 2,334 for 103; their texts only add the line of
/// the gilding, which [rogueMechanics5] lists once.
Iterable<RogueMechanic> _coinsOf(RogueTheme theme, RogueRow archive) sync* {
  final kinds = rawMapOf(
    archive['copperTypes'],
    (row) => rogueString(row, 'typeName'),
  );
  final kindOf = rawMapOf(
    archive['coppers'],
    (row) => rogueString(row, 'copperType'),
  );
  final luck = rawMapOf(
    archive['luckyLevels'],
    (row) => rogueString(row, 'luckyName'),
  );
  final coins = rogueRowsBy(
    rogueRows(theme.module('copper', 'copperData')),
    'groupId',
  );
  for (final MapEntry(key: id, value: rows) in coins.entries) {
    final plain = [
      for (final row in rows)
        if (rogueString(row, 'gildTypeId').isEmpty) row,
    ];
    final states = rogueDistinct(
      [
        // A few only exist gilded.
        for (final row in plain.isEmpty ? rows : plain)
          if (theme.named(rogueString(row, 'id')) case final item?)
            (
              name: item.name,
              effect: item.usage.replaceFirst(_gildingLine, ''),
              text: item.description,
            ),
      ],
      (state) => (state.name, state.effect),
    );
    if (states.isEmpty) {
      continue;
    }
    yield RogueMechanic(
      id: id,
      name: states.first.name,
      group: kinds[kindOf[id]] ?? '',
      effect: states.length == 1 ? states.first.effect : '',
      text: states.first.text,
      levels: [
        if (states.length > 1)
          for (final state in states)
            RogueMechanicLevel(label: state.name, effect: state.effect),
      ],
      facts: {
        'luck': {
          for (final row in rows)
            if (luck[rogueString(row, 'luckyLevel')] case final name?) name,
        }.join(' / '),
      },
    );
  }
}

/// What a gilding adds to the text of a Tongbao.
final _gildingLine = RegExp(r'<color=[^>]*>\s*\n.*$', dotAll: true);

/// Practopia: the weather and the parts.
List<RogueMechanicSection> rogueMechanics6(RogueTheme theme) {
  final kinds = rogueRows(theme.module('scrap', 'scrapTypeData'));
  final kindNames = {
    for (final row in kinds)
      rogueString(row, 'type'): rogueString(row, 'typeName'),
  };
  Iterable<RogueMechanic> partsOf(String kind, String table) => [
        for (final row in rogueRows(theme.module('scrap', table)))
          if (theme.named(rogueString(row, 'scrapId')) case final item?)
            rogueItemEntry(
              item,
              group: kindNames[kind] ?? '',
              facts: {
                if (item.rarity.isNotEmpty && item.rarity != 'NONE')
                  'rarity': '@rarity.${item.rarity}',
                'value': '${rawInt(row, 'sellPrice')}',
              },
            ),
      ];
  return [
    ...rogueSection(
      'weather',
      rogueSteppedEntries(
        rogueRows(theme.module('weather', 'mainWeatherData')),
        by: 'type',
      ),
    ),
    ...rogueSection(
      'policies',
      rogueVariationEntries(theme.module('weather', 'subWeatherData')),
    ),
    ...rogueSection(
      'parts',
      [
        ...partsOf('MOVE', 'moveScrapData'),
        ...partsOf('GOODS', 'goodsScrapData'),
        ...partsOf('PASSIVE', 'passiveScrapData'),
      ],
      text: _typeTexts(kinds),
    ),
    ...rogueSection(
      'legacy',
      // One row per way to get it.
      rogueDistinct(
        [
          for (final row in rogueRows(theme.raw.lists['legacyItems']))
            if (theme.named(rogueString(row, 'legacyId')) case final item?)
              rogueItemEntry(item),
        ],
        (item) => (item.name, item.effect),
      ),
    ),
    ...rogueSection(
      'variations',
      rogueVariationEntries(theme.raw.lists['variationData'], byArea: true),
    ),
  ];
}
