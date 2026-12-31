import '../../../../domain/packs/rogue_mechanics.dart';
import '../../../../raw_models/raw_helpers.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_mechanics_rows.dart';
import 'rogue_theme.dart';

/// Phantom: the plays and what the castle makes one see.
List<RogueMechanicSection> rogueMechanics1(RogueTheme theme) => [
      ...rogueSection('plays', [
        for (final id in rawMap(theme.raw.lists['capsuleDict']).keys)
          if (theme.named(id) case final item?) rogueItemEntry(item),
      ]),
      ...rogueSection(
        'hallucinations',
        rogueVariationEntries(
          theme.raw.lists['variationData'],
          byArea: true,
        ),
      ),
      ...rogueSection(
        'fusions',
        rogueVariationEntries(theme.raw.lists['fusionData'], byArea: true),
      ),
    ];

/// Mizuki: the light, the dice and what the sea does to the squad.
List<RogueMechanicSection> rogueMechanics2(RogueTheme theme) {
  final rolls = _DiceRolls(theme);
  final ranges = rogueRows(theme.module('sanCheck', 'sanRanges'))
    ..sort((a, b) => rawInt(b, 'sanMax').compareTo(rawInt(a, 'sanMax')));
  final lights = <RogueMechanic>[];
  final lightRolls = <String>{};
  for (var i = 0; i < ranges.length; i++) {
    final description = rogueString(ranges[i], 'description');
    final named = _nameInFront.firstMatch(description);
    final top = rawInt(ranges[i], 'sanMax');
    final bottom =
        i + 1 < ranges.length ? rawInt(ranges[i + 1], 'sanMax') + 1 : 0;
    final roll = rogueString(ranges[i], 'diceGroupId');
    lightRolls.add(roll);
    lights.add(
      RogueMechanic(
        id: 'light_$top',
        name: named?[1]!.trim() ?? '',
        text: named == null ? description : description.substring(named.end),
        facts: {
          'light': _range(bottom, top),
          ...rolls.factsOf(roll),
        },
        levels: rolls.outcomesOf(roll),
      ),
    );
  }
  return [
    ...rogueSection('light', lights),
    ...rogueSection('dice', _diceOf(theme)),
    ...rogueSection('rolls', [
      for (final roll in rolls.groups)
        if (!lightRolls.contains(roll))
          RogueMechanic(
            id: roll,
            name: rolls.choicesOf(roll).join(' / '),
            facts: {
              if (rolls.sceneOf(roll) case final scene when scene.isNotEmpty)
                'scene': scene,
              ...rolls.factsOf(roll),
            },
            levels: rolls.outcomesOf(roll),
          ),
    ]),
    ...rogueSection(
      'rejections',
      rogueVariationEntries(theme.raw.lists['charBuffData']),
    ),
    ...rogueSection(
      'enlightenment',
      rogueVariationEntries(theme.raw.lists['squadBuffData']),
    ),
    ...rogueSection(
      'echoes',
      rogueVariationEntries(theme.raw.lists['variationData']),
    ),
    ...rogueSection('commissions', [
      for (final row in rogueRows(theme.raw.lists['taskData']))
        RogueMechanic(
          id: rogueString(row, 'taskId'),
          name: rogueString(row, 'taskName'),
          group: switch (rogueString(row, 'taskRarity')) {
            '' => '',
            final rarity => '@rarity.$rarity',
          },
          effect: rogueString(row, 'taskDesc'),
        ),
    ]),
  ];
}

/// `<Dim> Behind a speck of light`: the name of a light in front of its text.
final _nameInFront = RegExp(r'^\s*<([^>]+)>\s*');

String _range(int from, int to) => from == to ? '$to' : '$from–$to';

/// The dice that differ in their faces. The table has each once per squad
/// that starts with it, all with the same name and text.
Iterable<RogueMechanic> _diceOf(RogueTheme theme) {
  final dice = {
    for (final row in rogueRows(theme.module('dice', 'dice')))
      rogueString(row, 'diceId'): row,
  };
  int facesOf(String id) => rawInt(dice[id] ?? const {}, 'diceFaceCount');
  final entries = [
    for (final MapEntry(key: id, value: row) in dice.entries)
      if (theme.named(id) case final item?)
        RogueMechanic(
          id: id,
          name: item.name,
          text: rogueString(row, 'description'),
          facts: {
            'faces': '${facesOf(id)}',
            if (facesOf(rogueString(row, 'upgradeDiceId')) case final faces
                when faces > 0)
              'upgradedFaces': '$faces',
          },
        ),
  ];
  return rogueDistinct(entries, (die) => (die.name, '${die.facts}'));
}

/// The results of every kind of roll.
final class _DiceRolls {
  _DiceRolls(RogueTheme theme)
      : _rules = {
          for (final row in rogueRows(theme.module('dice', 'diceRuleGroups')))
            rogueString(row, 'ruleGroupId'): rawInt(row, 'minGoodNum'),
        },
        _events = rogueRowsBy(
          rogueRows(theme.module('dice', 'diceEvents')),
          'diceGroupId',
        ) {
    final titles = {
      for (final choice in theme.raw.choices) choice.id: choice.title,
    };
    for (final MapEntry(key: choice, value: roll)
        in rawMap(theme.module('dice', 'diceChoices')).entries) {
      if (titles[choice] case final title? when title.isNotEmpty) {
        (_choices['$roll'] ??= {}).add(title);
      }
    }
    // The text of a result names who it hits with a placeholder; the one
    // for the end of the run says the same without. In four rolls that one
    // is off by a row, so a result takes the first the table has for it.
    for (final row in _events.values.expand((rows) => rows)) {
      _plain.putIfAbsent(
        _outcome(row),
        () => rogueString(row, 'diceEndingDesc'),
      );
    }
  }

  final Map<String, int> _rules;
  final Map<String, List<RogueRow>> _events;
  final _choices = <String, Set<String>>{};
  final _plain = <(String, String), String>{};

  Iterable<String> get groups => _rules.keys;

  /// The titles of the choices that lead to [roll].
  Set<String> choicesOf(String roll) => _choices[roll] ?? const {};

  String sceneOf(String roll) => switch (_events[roll]) {
        [final row, ...] => rogueString(row, 'diceEndingScene'),
        _ => '',
      };

  Map<String, String> factsOf(String roll) => {
        // Without the light the number is above what the dice can show.
        if (_rules[roll] case final min?
            when min > 0 &&
                (_events[roll] ?? const [])
                    .any((row) => rawInt(row, 'dicePointMax') >= min))
          'goodFrom': '$min+',
      };

  /// The highest points first.
  List<RogueMechanicLevel> outcomesOf(String roll) {
    final rows = [...?_events[roll]]..sort(
        (a, b) =>
            rawInt(b, 'dicePointMax').compareTo(rawInt(a, 'dicePointMax')),
      );
    return [
      for (var i = 0; i < rows.length; i++)
        RogueMechanicLevel(
          label: _range(
            i + 1 < rows.length ? rawInt(rows[i + 1], 'dicePointMax') + 1 : 1,
            rawInt(rows[i], 'dicePointMax'),
          ),
          effect: switch (rogueString(rows[i], 'resultDesc')) {
            final text when text.contains('{0}') => _plain[_outcome(rows[i])]!,
            final text => text,
          },
          facts: {
            if (rogueString(rows[i], 'diceResultClass') case final result
                when result.isNotEmpty)
              'result': '@result.$result',
          },
        ),
    ];
  }

  static (String, String) _outcome(RogueRow row) =>
      (rogueString(row, 'diceResultClass'), rogueString(row, 'resultDesc'));
}

/// Sami: the foldartals, the collapse and how far the squad sees.
List<RogueMechanicSection> rogueMechanics3(RogueTheme theme) {
  final flairs = rogueRows(theme.module('totemBuff', 'subBuffs'));
  final collapseTexts = rawMap(theme.module('chaos', 'moduleConsts'));
  final paradigms = {
    for (final row in rogueRows(theme.module('chaos', 'chaosDatas')))
      rogueString(row, 'chaosId'): row,
  };
  final titles = {for (final choice in theme.raw.choices) choice.id: choice};
  return [
    ...rogueSection(
      'foldartals',
      [
        for (final row
            in rogueRows(theme.module('totemBuff', 'totemBuffDatas')))
          if (theme.named(rogueString(row, 'totemId')) case final item?)
            RogueMechanic(
              id: item.id,
              name: item.name,
              group: '@place.${rogueString(row, 'pos')}',
              effect: switch (rogueString(row, 'archiveDesc')) {
                '' => rogueString(row, 'normalDesc'),
                final text => text,
              },
              text: rogueString(row, 'rhythm'),
              facts: {
                // Those of the final operations have no colour.
                if (rogueString(row, 'color') case final color
                    when color.isNotEmpty && color != 'NONE')
                  'color': '@color.$color',
              },
            ),
      ],
    ),
    ...rogueSection(
      'flairs',
      [
        for (final row in flairs)
          RogueMechanic(
            id: rogueString(row, 'subBuffId'),
            name: rogueString(row, 'name'),
            effect: rogueString(row, 'desc'),
          ),
      ],
      text: flairs.isEmpty ? '' : rogueString(flairs.first, 'info'),
    ),
    ...rogueSection(
      'paradigms',
      [
        for (final row in paradigms.values)
          if (!paradigms.containsKey(rogueString(row, 'prevChaosId')))
            RogueMechanic(
              id: rogueString(row, 'chaosId'),
              name: rogueString(row, 'name'),
              levels: [
                for (final step in _chain(row, paradigms))
                  RogueMechanicLevel(
                    label: rogueString(step, 'name'),
                    effect: rogueString(step, 'functionDesc'),
                    text: rogueString(step, 'desc'),
                  ),
              ],
            ),
      ],
      text: [
        rogueString(collapseTexts, 'chaosNotMaxDescription'),
        rogueString(collapseTexts, 'chaosMaxDescription'),
      ].where((text) => text.isNotEmpty).join('\n'),
    ),
    ...rogueSection('collapse', [
      for (final MapEntry(key: rule, value: levels)
          in rawMap(theme.module('chaos', 'levelInfoDict')).entries)
        RogueMechanic(
          id: rule,
          levels: [
            for (final MapEntry(key: level, :value) in rawMap(levels).entries)
              RogueMechanicLevel(
                label: level,
                facts: {'collapse': _collapseOf(rawMap(value))},
              ),
          ],
        ),
    ]),
    ...rogueSection('sight', [
      for (final row in rogueRows(theme.module('vision', 'visionDatas')))
        RogueMechanic(
          id: 'sight_${rawInt(row, 'sightNum')}',
          name: rogueString(row, 'status'),
          effect: rogueString(row, 'desc1'),
          facts: {'sight': '${rawInt(row, 'sightNum')}'},
        ),
    ]),
    ...rogueSection(
      'sightChoices',
      rogueDistinct(
        [
          for (final MapEntry(key: id, value: need)
              in rawMap(theme.module('vision', 'visionChoices')).entries)
            if (titles[id] case final choice? when choice.title.isNotEmpty)
              RogueMechanic(
                id: id,
                name: choice.title,
                effect: choice.description,
                text: choice.lock,
                facts: {'sightAbove': '${rawInt(rawMap(need), 'value')}'},
              ),
        ],
        (choice) => (choice.name, choice.effect, choice.text),
      ),
    ),
  ];
}

/// [row] and what it grows into.
Iterable<RogueRow> _chain(RogueRow row, Map<String, RogueRow> rows) sync* {
  final seen = <RogueRow>{};
  RogueRow? next = row;
  while (next != null && seen.add(next)) {
    yield next;
    next = rows[rogueString(next, 'nextChaosId')];
  }
}

/// The collapse value of a level. The last one has an end the value never
/// gets to.
String _collapseOf(RogueRow level) {
  const open = 999;
  final from = rawInt(level, 'chaosLevelBeginNum');
  final end = rawInt(level, 'chaosLevelEndNum');
  return end >= open ? '$from+' : _range(from, end - 1);
}
