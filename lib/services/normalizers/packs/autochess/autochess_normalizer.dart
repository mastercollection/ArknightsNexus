import 'package:collection/collection.dart';

import '../../../../domain/packs/autochess.dart';
import '../../../../raw_models/autochess_table.dart';
import '../../operator_normalizer.dart' show humanizeProfession;
import 'autochess_text.dart';

/// A season that is planned for longer than this stays: the tables write the
/// year 2099 for its end.
const _permanentSeconds = 5 * 365 * 24 * 60 * 60;

/// The points of the reward track of a season that stays, as an item.
const _missionPointItem = 'autochess_mission_point';

/// The copies the table asks for where an item cannot be upgraded. It names
/// a golden form there all the same, with the text of the normal one.
const _neverUpgraded = 100;

/// Name and dates of the season [id]; null when [table] has only one of them
/// and the season's data.
AutochessSeasonInfo? autochessSeasonInfo(
  String id,
  RawAutochessTable table, {
  String? unreleasedSource,
}) {
  final activity = table.activities[id];
  if (activity == null || !table.seasons.containsKey(id)) {
    return null;
  }
  final start = activity.integer('startTime');
  final end = activity.integer('endTime');
  return AutochessSeasonInfo(
    id: id,
    name: autochessText(activity.string('name')),
    startTime: start,
    endTime: end - start > _permanentSeconds ? null : end,
    unreleasedSource: unreleasedSource,
  );
}

/// The season [info] of [table].
///
/// [names] are those of the region the pack is for, [sourceNames] those of
/// the region the season comes from, where that is another one. An operator
/// the region has keeps the name its players know; everything else of the
/// season is in the language of its texts, which speak of it.
AutochessSeason normalizeAutochessSeason(
  AutochessSeasonInfo info,
  RawAutochessTable table, {
  required RawAutochessNames names,
  RawAutochessNames? sourceNames,
}) =>
    _SeasonNormalizer(
      info,
      table.seasons[info.id]!,
      table.shared,
      own: names,
      source: sourceNames ?? names,
    ).normalize();

class _SeasonNormalizer {
  _SeasonNormalizer(
    this.info,
    this.block,
    this.shared, {
    required this.own,
    required this.source,
  });

  final AutochessSeasonInfo info;
  final RawAutochessBlock block;
  final RawAutochessBlock shared;
  final RawAutochessNames own;
  final RawAutochessNames source;

  late final RawAutochessRow _constants = block.row('constData');
  late final Map<String, RawAutochessRow> _effects =
      block.table('effectInfoDataDict');
  late final Map<String, List<RawAutochessRow>> _buffs =
      block.rowsById('effectBuffInfoDataDict');

  /// The mode rows, in the game's order within a kind of mode: the ids it
  /// sorts by are not unique.
  late final List<RawAutochessRow> _modeRows = _sorted(
    block.table('modeDataDict').values,
    [
      (row) => _modeType(row).index,
      (row) => row.integer('sortId'),
    ],
  );
  late final Set<String> _modeIds = {
    for (final row in _modeRows) row.string('modeId'),
  };

  AutochessSeason normalize() {
    final pieces = _pieces();
    final shop = block.row('seasonShop');
    final rewards = _rewards();
    final tokenId = shop.row('price').id('id') ?? _constants.id('milestoneId');
    final tokenName = tokenId == null ? '' : _itemName(tokenId);
    return AutochessSeason(
      info: info,
      rules: _rules(),
      modes: [for (final row in _modeRows) _mode(row)],
      pieces: pieces,
      bonds: _bonds(pieces),
      items: _items(),
      bands: _bands(),
      choices: _choices(),
      bosses: _bosses(),
      enemies: _enemies(),
      enemyTypes: _enemyTypes(),
      standIns: _standIns(),
      stages: _stages(),
      rewards: rewards.track,
      rewardsRenew: rewards.renew,
      shop: _shop(shop),
      shopPrizes: _shopPrizes(shop),
      tokenId: tokenId,
      tokenName: tokenName,
      pointName: rewards.renew ? _itemName(_missionPointItem) : tokenName,
      tips: [
        for (final row in shared.rows('gameTipsList'))
          if (autochessText(row.string('tip')) case final tip
              when tip.isNotEmpty)
            tip,
      ],
    );
  }

  AutochessRules _rules() => AutochessRules(
        maxDeck: _constants.integer('maxDeckChessCnt'),
        maxBoard: _constants.integer('maxBattleChessCnt'),
        storeSize: _constants.integer('storeCntMax'),
        refreshPrice: _constants.integer('shopRefreshPrice'),
        maxEquipment: _constants.optInteger('maxDeckEquipmentChessCnt'),
        diyLimits: {
          for (final MapEntry(:key, :value)
              in _constants.numbers('diyCharLimitForLevels').entries)
            if (int.tryParse(key) case final tier?) tier: value.toInt(),
        },
        piecePrices: {
          for (final MapEntry(:key, :value)
              in block.rowsById('shopCharChessInfoData').entries)
            if (int.tryParse(key) case final tier?)
              if (value.firstWhereOrNull((row) => !row.flag('isGolden'))
                  case final row?)
                tier: row.integer('purchasePrice'),
        },
      );

  /// Shared by all seasons, unlike the other numbers of `constData`.
  List<AutochessStandIn> _standIns() {
    final constants = shared.row('constData');
    return [
      for (final (suffix, air) in const [('', false), ('Fly', true)])
        for (final (name, kind) in const [
          ('Normal', AutochessStandInKind.normal),
          ('Elite', AutochessStandInKind.elite),
          ('Special', AutochessStandInKind.special),
        ])
          if (constants.id('templateEnemy$name$suffix') case final id?)
            AutochessStandIn(enemyId: id, kind: kind, air: air),
    ];
  }

  // Modes.

  static AutochessModeType _modeType(RawAutochessRow row) =>
      switch (row.string('modeType')) {
        'LOCAL' => AutochessModeType.local,
        'SINGLE' => AutochessModeType.single,
        'MULTI' => AutochessModeType.multi,
        _ => AutochessModeType.other,
      };

  AutochessMode _mode(RawAutochessRow row) {
    final id = row.string('modeId');
    return AutochessMode(
      id: id,
      name: autochessText(row.string('name')),
      code: row.string('code'),
      description: autochessText(row.string('desc')),
      effects: [
        for (final line in row.strings('effectDescList')) autochessText(line),
      ],
      type: _modeType(row),
      difficulty: switch (row.string('modeDifficulty')) {
        'TRAINING' => AutochessDifficulty.training,
        'FUNNY' => AutochessDifficulty.funny,
        'FAST' => AutochessDifficulty.fast,
        'NORMAL' => AutochessDifficulty.normal,
        'HARD' => AutochessDifficulty.hard,
        'ABYSS' => AutochessDifficulty.abyss,
        _ => AutochessDifficulty.other,
      },
      difficultyText: row.string('difficultyDesc'),
      factor: row.optDecimal('factor'),
      bondIds: row.strings('activeBondIdList'),
      inactiveEnemyIds: row.strings('inactiveEnemyKey'),
      rounds: _rounds(id),
      shopLevels: _shopLevels(id),
      unlockText: autochessText(row.string('unlockText')),
    );
  }

  List<AutochessRound> _rounds(String modeId) => [
        for (final MapEntry(:key, :value)
            in block.row('battleDataDict').rowsById(modeId).entries)
          if (int.tryParse(key) case final number?)
            AutochessRound(
              number: number,
              battles: [
                for (final battle in value)
                  AutochessBattle(
                    levelId: battle.string('levelId'),
                    bossId: battle.id('bossId'),
                  ),
              ],
            ),
      ]..sortBy<num>((round) => round.number);

  List<AutochessShopLevel> _shopLevels(String modeId) {
    final rows = _sorted(
      block.row('shopLevelDataDict').table(modeId).values,
      [(row) => row.integer('shopLevel')],
    );
    return [
      for (final (index, row) in rows.indexed)
        AutochessShopLevel(
          level: row.integer('shopLevel'),
          // The last one has a filler: there is no next level to buy.
          upgradePrice:
              index == rows.length - 1 ? 0 : row.integer('initialUpgradePrice'),
          pieceCount: row.integer('charChessCount'),
          itemCount: row.integer('itemCount'),
        ),
    ];
  }

  // Pieces and bonds.

  List<AutochessPiece> _pieces() {
    final forms = block.table('charChessDataDict');
    final traits = block.table('garrisonDataDict');
    final rows = _sorted(
      block
          .table('charShopChessDatas')
          .values
          .where((row) => !row.flag('isHidden')),
      [
        (row) => row.integer('chessLevel'),
        (row) => row.integer('shopLevelSortId'),
      ],
    );
    return [for (final row in rows) _piece(row, forms, traits)];
  }

  AutochessPiece _piece(
    RawAutochessRow row,
    Map<String, RawAutochessRow> forms,
    Map<String, RawAutochessRow> traits,
  ) {
    final id = row.string('chessId');
    final goldenId = row.string('goldenChessId');
    final kind = switch (row.string('chessType')) {
      'PRESET' => AutochessPieceKind.preset,
      'NORMAL' => AutochessPieceKind.normal,
      'DIY' => AutochessPieceKind.diy,
      _ => AutochessPieceKind.other,
    };
    final charId = row.id('charId');
    final tmplId = row.id('tmplId');
    final moduleId = row.id('defaultUniEquipId');
    final backupId = row.id('backupCharId');
    final hasBackup = backupId != null && backupId != charId;
    final formId = tmplId ?? charId;
    final character = formId == null ? null : _character(formId);

    AutochessPieceForm form(String id) => _form(
          forms[id] ?? const RawAutochessRow({}),
          traits,
          // The table gives a stage to operators without a module, too.
          hasModule: moduleId != null || kind == AutochessPieceKind.diy,
        );

    return AutochessPiece(
      id: id,
      goldenId: goldenId,
      kind: kind,
      tier: row.integer('chessLevel'),
      charId: charId,
      tmplId: tmplId,
      moduleId: moduleId,
      backupCharId: hasBackup ? backupId : null,
      name: autochessText(character?.string('name') ?? ''),
      skillIndex: row.integer('defaultSkillIndex'),
      normal: form(id),
      golden: form(goldenId),
      bondIds: forms[id]?.strings('bondIds') ?? const [],
      upgradeCount: forms[id]?.integer('upgradeNum') ?? 0,
      profession: switch (character?.id('profession')) {
        final profession? => humanizeProfession(profession),
        null => null,
      },
      backupName: hasBackup
          ? autochessText(_character(backupId)?.string('name') ?? '')
          : '',
    );
  }

  AutochessPieceForm _form(
    RawAutochessRow row,
    Map<String, RawAutochessRow> traits, {
    required bool hasModule,
  }) {
    final status = row.row('status');
    return AutochessPieceForm(
      elite: status.phase('evolvePhase'),
      level: status.integer('charLevel'),
      skillLevel: status.integer('skillLevel'),
      moduleLevel: hasModule ? status.integer('equipLevel') : 0,
      traits: [
        for (final id in row.strings('garrisonIds'))
          if (traits[id] case final trait?)
            AutochessTrait(
              text: autochessText(
                trait.string('garrisonDesc'),
                value: _blackboard([trait])['count'],
              ),
              triggerKind: trait.string('eventType'),
              triggerText: autochessText(trait.string('eventTypeDesc')),
            ),
      ],
      equipSlots: row.optInteger('equipSlotNum'),
    );
  }

  /// The operator, form or device [id] of the region itself, else of the one
  /// the season comes from.
  RawAutochessRow? _character(String id) =>
      own.character(id) ?? source.character(id);

  List<AutochessBond> _bonds(List<AutochessPiece> pieces) {
    final sharedBonds = shared.table('bondInfoDict');
    final steps = block.table('effectDescParamDataDict');
    RawAutochessRow sharedRow(RawAutochessRow row) =>
        sharedBonds[row.string('bondId')] ?? const RawAutochessRow({});
    final rows = _sorted(block.table('bondInfoDict').values, [
      (row) => _isCore(sharedRow(row)) ? 0 : 1,
      (row) => sharedRow(row).integer('bondOrder'),
    ]);
    return [
      for (final row in rows)
        _bond(row, sharedRow(row), steps[row.string('effectId')], pieces),
    ];
  }

  static bool _isCore(RawAutochessRow sharedRow) =>
      sharedRow.string('bondType') == 'SEASON' && sharedRow.flag('isPower');

  AutochessBond _bond(
    RawAutochessRow row,
    RawAutochessRow sharedRow,
    RawAutochessRow? steps,
    List<AutochessPiece> pieces,
  ) {
    final id = row.string('bondId');
    final effectId = row.string('effectId');
    final condition = row.string('activeCondition');
    final counts = row.integers('activeParamList');
    final members = row.strings('chessIdList').toSet();
    // A placeholder says which value it shows, so the text keeps its own.
    final text = autochessText(_effects[effectId]?.string('effectDesc') ?? '');
    return AutochessBond(
      id: id,
      name: autochessText(row.string('name')),
      kind:
          sharedRow.string('bondType') == 'SEASON' && sharedRow.flag('isPower')
              ? AutochessBondKind.core
              : AutochessBondKind.regular,
      counts: counts.isEmpty ? [row.integer('activeCount')] : counts,
      scope: condition == 'BOARD_AND_DECK' || row.flag('isActiveInDeck')
          ? AutochessBondScope.boardAndDeck
          : condition == 'BOARD_ALL_CHESS'
              ? AutochessBondScope.boardAllPieces
              : AutochessBondScope.board,
      rule: switch (row.string('activeConditionTemplate')) {
        '' || 'count_threshold_upward' => AutochessBondRule.atLeast,
        'count_threshold_downward' => AutochessBondRule.below,
        'count_threshold_upward_golden' => AutochessBondRule.goldenAtLeast,
        _ => AutochessBondRule.other,
      },
      phases: steps == null ? null : _phases(steps),
      text: text,
      values: _values(row, steps, _blackboard(_buffs[effectId] ?? []), text),
      // Pieces the season does not offer are still in the table's list, and
      // so is each golden form.
      pieceIds: [
        for (final piece in pieces)
          if (members.contains(piece.id) || members.contains(piece.goldenId))
            piece.id,
      ],
      maxInactive: row.optInteger('maxInactiveBondCount') ?? -1,
      order: sharedRow.integer('bondOrder'),
    );
  }

  static AutochessPhases? _phases(RawAutochessRow steps) {
    final kind = switch (steps.string('phaseType')) {
      'PEOPLE_COUNT' => AutochessPhaseKind.people,
      'STACK_COUNT' => AutochessPhaseKind.stacks,
      '' || 'NONE' => null,
      _ => AutochessPhaseKind.other,
    };
    final counts = [
      for (final count in steps.integers('bondPhaseCountList'))
        if (count > 0) count,
    ];
    return kind == null || counts.isEmpty
        ? null
        : AutochessPhases(kind: kind, counts: counts);
  }

  /// The numbers of a bond's [text]. The tables name the keys of [numbers] in
  /// one of two places.
  static List<AutochessTextValue> _values(
    RawAutochessRow row,
    RawAutochessRow? steps,
    Map<String, double> numbers,
    String text,
  ) {
    final infos = steps?.rows('descParamInfos') ?? const [];
    final perStack = row.strings('descParamPerStackList');
    final keys = infos.isNotEmpty
        ? [
            for (final info in infos)
              (
                base: info.string('descParamBase'),
                perStack: info.string('descParamPerStack'),
                max: info.decimal('descParamMax'),
              ),
          ]
        : [
            for (final (index, base)
                in row.strings('descParamBaseList').indexed)
              (
                base: base,
                perStack: index < perStack.length ? perStack[index] : '',
                max: 0.0,
              ),
          ];
    return [
      for (final (index, key) in keys.indexed)
        if (autochessNumberFormat(text, index) case final format)
          AutochessTextValue(
            base: numbers[key.base] ?? 0,
            perStack: numbers[key.perStack] ?? 0,
            max: key.max == 0 ? null : key.max,
            percent: format.percent,
            decimals: format.decimals,
          ),
    ];
  }

  static Map<String, double> _blackboard(List<RawAutochessRow> rows) => {
        for (final row in rows)
          for (final entry in row.rows('blackboard'))
            entry.string('key'): entry.decimal('value'),
      };

  // Items and strategies.

  List<AutochessItem> _items() {
    final data = block.table('trapChessDataDict');
    final rows = _sorted(block.table('trapShopChessDatas').values, [
      (row) => row.integer('itemLevel'),
      (row) => row.integer('shopLevelSortId'),
    ]);
    return [
      for (final row in rows)
        _item(
          row,
          data[row.string('itemId')] ?? const RawAutochessRow({}),
          data[row.string('goldenItemId')],
        ),
    ];
  }

  AutochessItem _item(
    RawAutochessRow row,
    RawAutochessRow data,
    RawAutochessRow? golden,
  ) {
    final effectId = data.string('effectId');
    final givesBond = data.flag('canGiveBond');
    final copies = data.integer('upgradeNum');
    final canUpgrade = copies > 0 && copies < _neverUpgraded;
    return AutochessItem(
      id: row.string('itemId'),
      name: autochessText(
        source.character(row.string('trapId'))?.id('name') ??
            _effects[effectId]?.string('effectName') ??
            '',
      ),
      text: _effectText(effectId),
      goldenText: golden != null && canUpgrade
          ? _effectText(golden.string('effectId'))
          : '',
      kind: switch (row.string('itemType')) {
        'EQUIP' => AutochessItemKind.equipment,
        'MAGIC' => AutochessItemKind.magic,
        _ => AutochessItemKind.other,
      },
      tier: row.integer('itemLevel'),
      price: data.optInteger('purchasePrice'),
      inShop: !row.flag('hideInShop'),
      usedUp: row.string('itemType') == 'EQUIP' &&
          (_buffs[effectId] ?? []).any((buff) => _usesUp(buff.string('key'))),
      givesBond: givesBond,
      damaztiBondId: givesBond ? null : data.id('giveBondId'),
      fuseWithId: data.id('fuseWith'),
      fuseResultId: data.id('fuseResult'),
    );
  }

  /// Whether the buff [key] belongs to equipment that is destroyed. No table
  /// has a flag for it; these are the keys of the items whose texts say so,
  /// in every season there was so far.
  static bool _usesUp(String key) =>
      // The table's own spelling.
      key.startsWith('equip_destory_') ||
      key.startsWith('use_equip_') ||
      key.startsWith('equip_use_') ||
      const {
        'gain_coin_when_round_start',
        'equip_tier_recr_gift',
        // Destroyed with the next round, when it promotes its wearer.
        'equip_round_start_upgrade_char',
      }.contains(key);

  String _effectText(String effectId) => autochessText(
        _effects[effectId]?.string('effectDesc') ?? '',
        value: _blackboard(_buffs[effectId] ?? [])['value'],
      );

  List<AutochessBand> _bands() {
    final names = shared.table('bandDataDict');
    final skills = block.table('skillInfoDataDict');
    final rows = _sorted(
      block.table('bandDataListDict').values,
      [(row) => row.integer('sortId')],
    );
    return [
      for (final row in rows)
        AutochessBand(
          id: row.string('bandId'),
          name: autochessText(
            names[row.string('bandId')]?.string('bandName') ?? '',
          ),
          text: autochessText(row.string('bandDesc')),
          totalHp: row.integer('totalHp'),
          modeIds: _bandModes(row),
          relatedBondIds: row.strings('relateBondList'),
          skills: _skills(row, skills),
        ),
    ];
  }

  /// One season says in which kinds of mode a strategy is, another in which
  /// modes it is not.
  List<String> _bandModes(RawAutochessRow row) {
    if (row.keys.contains('modeTypeList')) {
      final types = row.strings('modeTypeList');
      return [
        for (final mode in _modeRows)
          if (types.contains(mode.string('modeType'))) mode.string('modeId'),
      ];
    }
    final inactive = row.strings('inactiveModeIdList');
    return [
      for (final id in _modeIds)
        if (!inactive.contains(id)) id,
    ];
  }

  /// The stages of the strategy's skill, from its own effect on.
  static List<AutochessBandSkill> _skills(
    RawAutochessRow band,
    Map<String, RawAutochessRow> skills,
  ) {
    final own = {
      for (final MapEntry(:key, :value) in skills.entries)
        if (value.string('bandId') == band.string('bandId')) key: value,
    };
    final ordered = <RawAutochessRow>[];
    var next = own.remove(band.string('effectId'));
    while (next != null) {
      ordered.add(next);
      next = own.remove(next.string('unlockEffectId'));
    }
    return [
      for (final row in [...ordered, ...own.values])
        AutochessBandSkill(
          text: autochessText(row.string('skillDesc')),
          kind: row.string('skillType'),
          cost: row.integer('skillCost'),
          uses: row.integer('skillAvailCount'),
          limit: switch (row.string('skillAvailType')) {
            'DEFAULT' => '',
            final limit => limit,
          },
        ),
    ];
  }

  /// The table repeats a choice for each stage it comes from.
  List<AutochessChoice> _choices() {
    final seen = <(String, String, String)>{};
    return [
      for (final row in block.table('effectChoiceInfoDict').values)
        if ((
          row.string('choiceType'),
          autochessText(row.string('name')),
          autochessText(row.string('desc')),
        )
            case final choice when seen.add(choice))
          AutochessChoice(type: choice.$1, name: choice.$2, text: choice.$3),
    ];
  }

  // Enemies and maps.

  List<AutochessBoss> _bosses() {
    final ids = shared.table('bossInfoDict');
    final rows = _sorted(
      block.table('bossInfoDict').values,
      [(row) => row.integer('sortId')],
    );
    return [
      for (final row in rows)
        if (ids[row.string('bossId')] case final enemy?)
          AutochessBoss(
            id: row.string('bossId'),
            enemyId: enemy.string('enemyId'),
            handbookId: enemy.id('handbookEnemyId') ?? enemy.string('enemyId'),
            hpByMode: _bossHp(row),
            hidden: row.flag('isHidingBoss'),
          ),
    ];
  }

  /// One season has a number per mode, another one per difficulty.
  Map<String, num> _bossHp(RawAutochessRow row) {
    final byMode = row.numbers('bloodDataDict');
    return {
      for (final mode in _modeRows)
        if (mode.string('modeId') case final id)
          if (byMode[id] ??
                  switch (mode.string('modeDifficulty')) {
                    'FUNNY' => row.optDecimal('bloodPoint')?.toInt(),
                    'NORMAL' => row.optInteger('bloodPointNormal'),
                    'HARD' => row.optInteger('bloodPointHard'),
                    'ABYSS' => row.optInteger('bloodPointAbyss'),
                    _ => null,
                  }
              case final hp? when hp > 0)
            id: hp,
    };
  }

  Map<String, List<AutochessEnemy>> _enemies() {
    final rows = block.table('specialEnemyInfoDict').values;
    return {
      for (final type in _enemyTypes())
        type.id: [
          for (final row in rows)
            if (row.string('type') == type.id)
              AutochessEnemy(
                enemyId: row.string('specialEnemyKey'),
                firstHalf: row.flag('isInFirstHalf'),
                escortIds: row.strings('attachedNormalEnemyKeys'),
                eliteEscortIds: row.strings('attachedEliteEnemyKeys'),
              ),
        ],
    };
  }

  /// The types the season has enemies of.
  List<AutochessEnemyType> _enemyTypes() {
    final used = {
      for (final row in block.table('specialEnemyInfoDict').values)
        row.string('type'),
    };
    final rows = shared.table('enemyTypeDatas');
    final known = _sorted(
      rows.values.where((row) => used.contains(row.string('type'))),
      [(row) => row.integer('sortId')],
    );
    return [
      for (final row in known)
        AutochessEnemyType(
          id: row.string('type'),
          name: autochessText(row.string('name')),
          description: autochessText(row.string('description')),
        ),
      for (final type in used)
        if (!rows.containsKey(type)) AutochessEnemyType(id: type, name: type),
    ];
  }

  List<AutochessStage> _stages() => [
        for (final row in block.table('stageDatasDict').values)
          if (row.string('stageId') case final id)
            AutochessStage(
              id: id,
              levelId: source.stage(id)?.string('levelId') ?? '',
              modeIds: [
                for (final mode in _modeIds)
                  if (row.strings('mode').contains(mode)) mode,
              ],
            ),
      ];

  // Rewards.

  ({List<AutochessReward> track, bool renew}) _rewards() {
    final periodical = _sorted(
      block.table('periodicalRewards').values,
      [(row) => row.integer('sortIndex')],
    );
    if (periodical.isEmpty) {
      return (
        track: [
          for (final row in _sorted(
            block.rows('milestoneList'),
            [(row) => row.integer('milestoneLvl')],
          ))
            _reward(
              row.row('rewardItem'),
              points: row.integer('tokenNum'),
              level: row.integer('milestoneLvl'),
            ),
        ],
        renew: false,
      );
    }
    // Here the table has what each step costs, not the sum so far.
    var points = 0;
    final track = <AutochessReward>[];
    for (final row in periodical) {
      points += row.integer('periodicalPointCost');
      for (final item in row.rows('rewards')) {
        track.add(
          _reward(item, points: points, level: row.integer('sortIndex')),
        );
      }
    }
    return (track: track, renew: true);
  }

  AutochessReward _reward(
    RawAutochessRow item, {
    required int points,
    int? level,
  }) =>
      AutochessReward(
        points: points,
        level: level,
        itemId: item.string('id'),
        itemType: item.string('type'),
        name: _missingItemName(item.string('id')),
        count: item.integer('count'),
      );

  List<AutochessShopGood> _shop(RawAutochessRow shop) => [
        for (final group in _sorted(
          shop.table('shopGroup').values,
          [(row) => row.integer('sortId')],
        ))
          for (final good in _sorted(
            group.table('shopGood').values,
            [(row) => row.integer('sortId')],
          ))
            if (good.row('item') case final item)
              AutochessShopGood(
                itemId: item.string('id'),
                itemType: item.string('type'),
                name: _optText(good.string('displayName')) ??
                    _missingItemName(item.string('id')),
                count: item.integer('count'),
                price: good.integer('price'),
                stock: switch (good.integer('availCount')) {
                  > 0 && final stock => stock,
                  _ => null,
                },
              ),
      ];

  List<AutochessReward> _shopPrizes(RawAutochessRow shop) => [
        for (final row in _sorted(
          shop.table('accumulativePrizeGoods').values,
          [(row) => row.integer('costTotal')],
        ))
          AutochessReward(
            points: row.integer('costTotal'),
            itemId: row.string('itemId'),
            itemType: row.string('itemType'),
            name: _optText(row.string('displayName')) ??
                _missingItemName(row.string('itemId')),
            count: row.integer('count'),
          ),
      ];

  static String? _optText(String text) {
    final clean = autochessText(text);
    return clean.isEmpty ? null : clean;
  }

  /// The name of an item only the season's own region has. The app names the
  /// others itself.
  String? _missingItemName(String id) => own.item(id) == null
      ? _optText(source.item(id)?.string('name') ?? '')
      : null;

  String _itemName(String id) => autochessText(
        (own.item(id) ?? source.item(id))?.string('name') ?? '',
      );
}

/// [rows] by the first of [keys] that differs, else in the table's order.
List<RawAutochessRow> _sorted(
  Iterable<RawAutochessRow> rows,
  List<int Function(RawAutochessRow row)> keys,
) {
  final indexed = rows.indexed.toList()
    ..sort((a, b) {
      for (final key in keys) {
        final order = key(a.$2).compareTo(key(b.$2));
        if (order != 0) {
          return order;
        }
      }
      return a.$1.compareTo(b.$1);
    });
  return [for (final (_, row) in indexed) row];
}
