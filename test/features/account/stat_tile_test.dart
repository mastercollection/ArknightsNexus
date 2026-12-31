import 'dart:convert';

import 'package:arknight_nexus/data_sources/region_code.dart';
import 'package:arknight_nexus/domain/account_profile.dart';
import 'package:arknight_nexus/features/account/roster.dart';
import 'package:arknight_nexus/features/account/stat_tile.dart';
import 'package:arknight_nexus/features/account/stat_tile_labels.dart';
import 'package:arknight_nexus/features/operators/operators_list_controller.dart';
import 'package:arknight_nexus/i18n/nexus_i18n.dart';
import 'package:arknight_nexus/services/operator_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'account_fixtures.dart';

StatTile _filters(
  Map<OperatorFilterDimension, Set<String>> selected, {
  bool? owned,
}) =>
    StatTile(filters: OperatorFilters(selected: selected, owned: owned));

void main() {
  late StatTileMatcher matcher;
  setUpAll(() async {
    final operators = await CachedOperatorService(await accountCache())
        .listOperators(const OperatorQuery(region: RegionCode.kr));
    matcher = StatTileMatcher(
      roster: Roster.of(accountOperators, accountProfile.operators),
      operators: operators,
    );
  });

  List<String> names(StatTile tile) => [
        for (final operator in matcher.matches(tile)) operator.detail.codename,
      ];

  test('counts by the conditions of the operator list', () {
    expect(
      names(
        _filters({
          OperatorFilterDimension.rarity: {'6'},
        }),
      ),
      ['surtr', 'angel', 'svrash'],
    );
    expect(
      names(
        _filters(
          {
            OperatorFilterDimension.rarity: {'5', '6'},
            OperatorFilterDimension.profession: {'Guard'},
          },
          owned: false,
        ),
      ),
      ['ghost', 'svrash'],
    );
    // A branch narrows its own class and leaves the other one whole.
    final lord = matcher.options
        .valuesOf('char_172_svrash', OperatorFilterDimension.subProfession)
        .single;
    expect(
      names(
        _filters({
          OperatorFilterDimension.profession: {'Guard', 'Sniper'},
          OperatorFilterDimension.subProfession: {lord},
        }),
      ),
      ['lolxh', 'angel', 'svrash'],
    );
    expect(
      names(
        _filters({
          OperatorFilterDimension.obtain: {'limited'},
        }),
      ),
      ['lolxh'],
    );
    expect(
      names(
        _filters(
          {
            OperatorFilterDimension.module: {'Y'},
          },
          owned: true,
        ),
      ),
      ['lolxh', 'surtr', 'amiya', 'angel'],
    );
  });

  test('counts by the training of the account', () {
    expect(names(const StatTile(elites: {0, 1})), ['lolxh', 'cast3', 'fang']);
    expect(
      names(const StatTile(elites: {2}, minLevel: 80)),
      ['amiya', 'angel'],
    );
    expect(names(const StatTile(potentials: {5})), ['amiya', 'angel', 'fang']);
    expect(names(const StatTile(masteries: {3})), ['surtr', 'amiya', 'angel']);
    expect(names(const StatTile(masteries: {0})), ['lolxh', 'cast3', 'fang']);
    expect(names(const StatTile(moduleStages: {3})), ['amiya', 'angel']);
    expect(names(const StatTile(moduleStages: {2})), ['surtr']);
    // Only who has a module can have it locked.
    expect(names(const StatTile(moduleStages: {0})), ['lolxh']);
    expect(
      names(
        const StatTile(
          filters: OperatorFilters(
            selected: {
              OperatorFilterDimension.rarity: {'6'},
            },
          ),
          moduleStages: {3},
        ),
      ),
      ['angel'],
    );
  });

  test('counts an owned unreleased operator only by its training', () async {
    final ahead = StatTileMatcher(
      roster: Roster.of(accountOperators, const [
        AccountOperator(operatorId: 'char_4241_renatu', elite: 2, level: 1),
      ]),
      operators: await CachedOperatorService(await accountCache())
          .listOperators(const OperatorQuery(region: RegionCode.kr)),
    );
    expect(ahead.matches(const StatTile(elites: {2})), hasLength(1));
    expect(ahead.matches(_filters({}, owned: true)), isEmpty);
  });

  test('opens the operator list only when it can filter the same', () {
    expect(
      matcher.opensList(
        _filters({
          OperatorFilterDimension.rarity: {'6'},
        }),
      ),
      isTrue,
    );
    expect(matcher.opensList(const StatTile(elites: {2})), isFalse);
    expect(
      matcher.opensList(
        _filters({
          OperatorFilterDimension.subProfession: {'gone'},
        }),
      ),
      isFalse,
    );
  });

  group('a branch only an unreleased operator has', () {
    final dispatcher = _filters({
      OperatorFilterDimension.subProfession: {'dispatcher'},
    });

    Future<StatTileMatcher> matcherOf({required bool includeUnreleased}) async {
      final data = accountSnapshot(operators: accountOperatorsAhead);
      return StatTileMatcher(
        roster: Roster.of(
          accountOperatorsAhead,
          accountProfile.operators,
          includeUnreleased: includeUnreleased,
        ),
        operators: await CachedOperatorService(await accountCache(data: data))
            .listOperators(const OperatorQuery(region: RegionCode.kr)),
        includeUnreleased: includeUnreleased,
      );
    }

    test('opens the list while the preference shows them', () async {
      final shown = await matcherOf(includeUnreleased: true);
      expect(shown.matches(dispatcher), isEmpty);
      expect(shown.opensList(dispatcher), isTrue);
      expect(shown.unreleasedSourceOf(dispatcher), 'CN');
    });

    test('does not open the list, which drops it, while they are hidden',
        () async {
      final hidden = await matcherOf(includeUnreleased: false);
      expect(hidden.matches(dispatcher), isEmpty);
      expect(hidden.opensList(dispatcher), isFalse);
      // The stored tile keeps its name and its badge.
      expect(hidden.all.branchNames['dispatcher'], '调度者');
      expect(hidden.unreleasedSourceOf(dispatcher), 'CN');
      // It still narrows its own class: not the specialist of the region.
      final counted = hidden.matches(
        _filters({
          OperatorFilterDimension.profession: {'Specialist', 'Sniper'},
          OperatorFilterDimension.subProfession: {'dispatcher'},
        }),
      );
      expect(
        [for (final operator in counted) operator.detail.codename],
        ['angel'],
      );
    });

    test('is the only kind of value with a source', () {
      expect(
        matcher.unreleasedSourceOf(
          _filters({
            OperatorFilterDimension.rarity: {'6'},
            OperatorFilterDimension.subProfession: {'lord', 'gone'},
          }),
        ),
        isNull,
      );
    });
  });

  test('is stored and read back', () {
    final tiles = [
      _filters(
        {
          OperatorFilterDimension.rarity: {'6', '5'},
          OperatorFilterDimension.module: {'X'},
        },
        owned: true,
      ),
      const StatTile(
        elites: {2},
        minLevel: 80,
        potentials: {0, 5},
        masteries: {3},
        moduleStages: {0},
      ),
    ];
    final json = jsonDecode(jsonEncode(statTilesToJson(tiles)));
    expect(statTilesOf(json as Map<String, Object?>), tiles);
  });

  test('reads whatever is stored', () {
    expect(statTilesOf(null), isEmpty);
    expect(statTilesOf(const {'tiles': 'no'}), isEmpty);
    expect(
      statTilesOf(const {
        'tiles': [
          3,
          <String, Object?>{},
          {'later': 1},
          {
            'elite': [2, 7, 'x'],
            'level': -4,
            'mastery': 'x',
          },
          // Training of operators that are not owned.
          {
            'owned': false,
            'rarity': ['6', 4],
            'elite': [2],
          },
        ],
      }),
      [
        const StatTile(elites: {2}),
        _filters(
          {
            OperatorFilterDimension.rarity: {'6'},
          },
          owned: false,
        ),
      ],
    );
    expect(
      statTilesOf({
        'tiles': [
          for (var level = 1; level < 40; level++) {'level': level},
        ],
      }),
      hasLength(maxStatTiles),
    );
  });

  test('names its conditions', () {
    final labels = StatTileLabels(
      const NexusI18n(RegionCode.en),
      matcher.options.branchNames,
    );
    expect(
      labels.of(
        const StatTile(
          filters: OperatorFilters(
            selected: {
              OperatorFilterDimension.rarity: {'5', '6'},
              OperatorFilterDimension.module: {'X'},
              OperatorFilterDimension.obtain: {'recruit'},
            },
            owned: true,
          ),
          elites: {1, 2},
          minLevel: 80,
          potentials: {5},
          masteries: {0, 3},
          moduleStages: {0, 3},
        ),
      ),
      '6★/5★ · Recruitment · X module · Owned · Elite 1/Elite 2 · '
      'Lv.80 or higher · Pot. 6 · No mastery/Mastery 3 · '
      'No module unlocked/Module stage 3',
    );
  });
}
