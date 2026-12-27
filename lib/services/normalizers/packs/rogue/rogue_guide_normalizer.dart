import '../../../../domain/packs/rogue_events.dart';
import '../../../../domain/packs/rogue_guide.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_theme.dart';

/// The guide of [theme]. [events] are its encounters, which the collectibles
/// link back to.
RogueGuide normalizeRogueGuide(RogueTheme theme, RogueEvents events) {
  final raw = theme.raw;
  final operations = _Operations(theme);
  return RogueGuide(
    floors: _floors(theme),
    nodeTypes: [
      for (final MapEntry(key: id, value: type) in raw.nodeTypes.entries)
        if (theme.nodeTypeIds[id] == id)
          RogueNodeType(id: id, name: type.name, text: type.description),
    ],
    operations: operations.build(),
    relics: _relics(theme, events, operations.swaps),
    squads: _squads(raw),
    modes: _modes(raw),
    endings: _endings(raw, operations),
    resources: {
      for (final MapEntry(key: resource, value: type) in _resourceTypes.entries)
        for (final item in raw.items.values)
          if (item.type == type && item.name.isNotEmpty) resource: item.name,
    },
  );
}

// ---- floors ----

final _floorZonePattern = RegExp(r'^zone_(\d+)$');

List<RogueFloor> _floors(RogueTheme theme) {
  final groups = <(String, int?), List<RawRogueZone>>{};
  // Every number first, so that a copy without one finds its floor.
  final numbers = <String, int>{};
  for (final zone in theme.raw.zones) {
    final number = _floorZonePattern.firstMatch(zone.id)?[1];
    if (number != null) {
      numbers.putIfAbsent(zone.name, () => int.parse(number));
    }
  }
  for (final zone in theme.raw.zones) {
    if (zone.name.trim().isEmpty) {
      continue;
    }
    final own = _floorZonePattern.firstMatch(zone.id)?[1];
    final number = own == null ? numbers[zone.name] : int.parse(own);
    (groups[(zone.name, number)] ??= []).add(zone);
  }

  final floors = [
    for (final MapEntry(key: (name, number), value: zones) in groups.entries)
      RogueFloor(
        name: name,
        number: number,
        texts: {
          for (final zone in zones)
            if (zone.description.trim().isNotEmpty) zone.description.trim(),
        }.toList(),
        // A copy of a floor can carry another flag than the floor.
        isHidden: zones
            .firstWhere(
              (zone) => _floorZonePattern.hasMatch(zone.id),
              orElse: () => zones.first,
            )
            .isHidden,
        nodeTypes: {
          for (final zone in zones)
            for (final id
                in theme.raw.floorNodeTypes[zone.id] ?? const <String>[])
              if (theme.nodeTypeIds[id] case final listed?) listed,
        }.toList(),
      ),
  ];
  final numbered = [
    for (final floor in floors)
      if (floor.number != null) floor,
  ]..sort((a, b) => a.number!.compareTo(b.number!));
  return [
    ...numbered,
    for (final floor in floors)
      if (floor.number == null) floor,
  ];
}

// ---- operations ----

final _floorStagePattern = RegExp(r'^ro\d+_[ne]_(\d+)_');
final _otherStagePattern = RegExp(r'^ro\d+_([a-z]+)_');

/// Joins the stage rows into the operations the guide lists: an emergency
/// operation goes with its normal one, and rows that differ only in their
/// level file become the layouts of one operation.
final class _Operations {
  _Operations(RogueTheme theme) : _theme = theme {
    final emergencies = {
      for (final stage in theme.raw.stages)
        if (stage.isEmergency) stage.normalId: stage,
    };
    final byContent = <Object, _Operation>{};
    for (final stage in theme.raw.stages) {
      if (stage.isEmergency ||
          stage.name.trim().isEmpty ||
          stage.levelId.isEmpty) {
        continue;
      }
      final (group, floor) = _placeOf(stage.id);
      final operation = byContent.putIfAbsent(
        (group, floor, stage.name, stage.description),
        () => _Operation(stage, group, floor),
      );
      operation.add(stage, emergencies[stage.id]);
      _byStage[stage.id] = operation;
    }

    for (final swap in theme.raw.stageSwaps) {
      final from = _byStage[swap.from];
      final to = _byStage[swap.to];
      // A theme also carries swaps of another theme's operations.
      if (from == null || to == null || identical(from, to)) {
        continue;
      }
      final relicId = theme.relicOf(swap.itemId);
      if (swaps.add((relicId, from.id, to.id))) {
        from.swaps.add(
          RogueSwap(operationId: to.id, isReplacement: true, relicId: relicId),
        );
        to.swaps.add(
          RogueSwap(
            operationId: from.id,
            isReplacement: false,
            relicId: relicId,
          ),
        );
      }
    }
  }

  final RogueTheme _theme;
  final _byStage = <String, _Operation>{};

  /// Collectible (null for a hidden rule), from, to.
  final swaps = <(String?, String, String)>{};

  late final _operations = {..._byStage.values}.toList();

  /// The operations a run to [ending] ends with.
  List<String> endingOperations(RawRogueEnding ending) => [
        if (ending.bossId.isNotEmpty)
          for (final operation in _operations)
            if (operation.bossIds.contains(ending.bossId)) operation.id,
      ];

  List<RogueOperation> build() => [
        for (final operation in _operations)
          operation.build([
            for (final ending in _theme.raw.endings)
              if (operation.bossIds.contains(ending.bossId)) ending.id,
          ]),
      ];

  static (RogueOperationGroup, int?) _placeOf(String stageId) {
    final floor = _floorStagePattern.firstMatch(stageId)?[1];
    if (floor != null) {
      return (RogueOperationGroup.floor, int.parse(floor));
    }
    final group = switch (_otherStagePattern.firstMatch(stageId)?[1]) {
      'b' => RogueOperationGroup.boss,
      'ev' => RogueOperationGroup.encounter,
      _ => RogueOperationGroup.other,
    };
    return (group, null);
  }
}

final class _Operation {
  _Operation(this.first, this.group, this.floor);

  final RawRogueStage first;
  final RogueOperationGroup group;
  final int? floor;
  final layouts = <String, RogueLayout>{};
  final bossIds = <String>{};
  final swaps = <RogueSwap>[];
  var emergencyText = '';

  String get id => first.id;

  void add(RawRogueStage stage, RawRogueStage? emergency) {
    for (final levelId in [stage.levelId, ...stage.levelVariants]) {
      layouts.putIfAbsent(
        levelId,
        () => RogueLayout(
          id: stage.id,
          levelId: levelId,
          emergencyId: emergency?.id,
        ),
      );
    }
    if (stage.bossId.isNotEmpty) {
      bossIds.add(stage.bossId);
    }
    if (emergencyText.isEmpty) {
      emergencyText = emergency?.eliteDescription ?? '';
    }
  }

  RogueOperation build(List<String> endings) => RogueOperation(
        id: id,
        code: first.code,
        name: first.name,
        text: first.description,
        group: group,
        floor: floor,
        emergencyText: emergencyText,
        layouts: layouts.values.toList(),
        swaps: swaps,
        endings: endings,
      );
}

// ---- collectibles ----

/// A condition the game itself keeps hidden.
final _hiddenCondition = RegExp(r'^[?？\s]*$');

List<RogueRelic> _relics(
  RogueTheme theme,
  RogueEvents events,
  Set<(String?, String, String)> swaps,
) {
  final raw = theme.raw;
  final versions = {
    for (final group in raw.relicGrades)
      if (sortedRelicGrades(group) case final sorted when sorted.length > 1)
        sorted.first.relicId: sorted,
  };
  final sources = <String, List<String>>{};
  for (final event in events.events) {
    for (final relicId in {
      for (final choice in event.choices) ...choice.relicIds,
    }) {
      (sources[relicId] ??= []).add(event.id);
    }
  }

  final items = [
    for (final item in raw.items.values)
      if (theme.relicOf(item.id) == item.id) item,
  ];
  // By archive number, which is what the pages show and a player looks for:
  // the archive's own sort ids jump between numbers. The lettered numbers of
  // the first theme (`PCS01`) come after the plain ones, and what the archive
  // does not list goes last.
  const last = 1 << 30;
  int orderOf(RawRogueItem item) {
    final number = raw.archiveRelics[item.id]?.number;
    return number == null ? last : int.tryParse(number) ?? last - 1;
  }

  final position = {for (var i = 0; i < items.length; i++) items[i].id: i};
  items.sort((a, b) {
    final order = orderOf(a).compareTo(orderOf(b));
    return order != 0 ? order : position[a.id]!.compareTo(position[b.id]!);
  });

  return [
    for (final item in items)
      RogueRelic(
        id: item.id,
        number: raw.archiveRelics[item.id]?.number ?? '',
        name: item.name,
        effect: item.usage,
        text: item.description,
        rarity: switch (item.rarity) {
          'SUPER_RARE' => RogueRarity.superRare,
          'RARE' => RogueRarity.rare,
          _ => RogueRarity.normal,
        },
        isCursed: item.subType == 'CURSE',
        unlock: _hiddenCondition.hasMatch(item.unlock) ? '' : item.unlock,
        grades: [
          for (final version
              in versions[item.id] ?? const <RawRogueRelicGrade>[])
            if (raw.items[version.relicId] case final versionItem?)
              RogueRelicGrade(
                id: version.relicId,
                grade: version.grade,
                effect: versionItem.usage,
              ),
        ],
        events: sources[item.id] ?? const [],
        swaps: [
          for (final (relicId, from, to) in swaps)
            if (relicId == item.id) (from, to),
        ],
      ),
  ];
}

// ---- squads ----

List<RogueSquad> _squads(RawRogueDetail raw) {
  final squads = {
    for (final item in raw.items.values)
      if (item.type == 'BAND' && item.name.isNotEmpty) item.id: item,
  };
  final upgrades = <String, List<RawRogueItem>>{};
  final outcomes = <String, List<RawRogueItem>>{};
  for (final item in squads.values) {
    final band = raw.bands[item.id];
    final base =
        band != null && squads.containsKey(band.baseId) ? band.baseId : item.id;
    if (base == item.id || band!.level > 0) {
      (upgrades[base] ??= []).add(item);
    } else {
      // On the base level but not the base: what the base can turn into.
      (outcomes[base] ??= []).add(item);
    }
  }
  return [
    for (final MapEntry(key: baseId, value: levels) in upgrades.entries)
      RogueSquad(
        id: baseId,
        name: squads[baseId]!.name,
        levels: [
          for (final item in levels
            ..sort(
              (a, b) => (raw.bands[a.id]?.level ?? 0)
                  .compareTo(raw.bands[b.id]?.level ?? 0),
            ))
            RogueSquadLevel(
              id: item.id,
              name: item.name,
              effect: item.usage,
              unlock: item.unlock,
            ),
        ],
        outcomes: {
          for (final item in outcomes[baseId] ?? const <RawRogueItem>[])
            if (item.usage != squads[baseId]!.usage) item.usage,
        }.toList(),
      ),
  ];
}

// ---- difficulties ----

/// The item type that names a resource.
const _resourceTypes = {
  RogueResource.hp: 'HP',
  RogueResource.maxHp: 'HPMAX',
  RogueResource.shield: 'SHIELD',
  RogueResource.hope: 'POPULATION',
  RogueResource.gold: 'GOLD',
  RogueResource.key: 'KEY_POINT',
  RogueResource.squadCapacity: 'SQUAD_CAPACITY',
};

List<RogueMode> _modes(RawRogueDetail raw) {
  final byMode = <String, List<RawRogueDifficulty>>{};
  for (final row in raw.difficulties) {
    if (row.name.isNotEmpty) {
      (byMode[row.mode] ??= []).add(row);
    }
  }
  final starts = {
    for (final start in raw.starts)
      if (start.predefinedId.isEmpty) (start.mode, start.grade): start,
  };
  return [
    for (final MapEntry(key: mode, value: rows) in byMode.entries)
      RogueMode(
        id: mode,
        name: rows.first.name,
        text: rows.first.subName,
        grades: [
          for (final row in rows..sort((a, b) => a.grade.compareTo(b.grade)))
            RogueGrade(
              grade: row.grade,
              rule: row.rule,
              summary: row.summary == row.rule ? '' : row.summary,
              scorePercent: (row.scoreFactor * 100).round(),
              unlock: row.unlock,
              start: _startOf(starts[(mode, row.grade)]),
              growth: _growthOf(row),
            ),
        ],
      ),
  ];
}

final _percentPattern = RegExp(r'(\d+)\s*[%％]');

/// The percentages in the first line of a grade's summary: enemies gain them
/// with every floor. Two numbers are ATK, then HP; with one both are the
/// same. The table's own `growth` number only says whether there is a line to
/// read, since the line tells ATK and HP apart and the number does not. The
/// first theme has numbers and no line.
RogueGrowth? _growthOf(RawRogueDifficulty row) {
  if (row.growth <= 0) {
    return null;
  }
  final percents = [
    for (final match in _percentPattern.allMatches(
      row.summary.split('\n').first,
    ))
      int.parse(match[1]!),
  ];
  return percents.isEmpty
      ? null
      : RogueGrowth(atkPercent: percents.first, hpPercent: percents.last);
}

Map<RogueResource, int> _startOf(RawRogueStart? start) {
  if (start == null) {
    return const {};
  }
  return {
    RogueResource.hp: start.hp,
    // Said only when a run does not start at full HP.
    if (start.maxHp > 0 && start.maxHp != start.hp)
      RogueResource.maxHp: start.maxHp,
    if (start.shield > 0) RogueResource.shield: start.shield,
    RogueResource.hope: start.hope,
    RogueResource.gold: start.gold,
    if (start.key > 0) RogueResource.key: start.key,
    RogueResource.squadCapacity: start.squadCapacity,
  };
}

// ---- endings ----

/// Endings the game shows apart from the others have this priority, and a
/// placeholder instead of a turning line. Read from the tables.
const _asidePriority = 99;

List<RogueEnding> _endings(RawRogueDetail raw, _Operations operations) {
  final books = [...raw.endbook]..sort((a, b) => a.sortId.compareTo(b.sortId));
  return [
    for (final ending in raw.endings)
      if (ending.name.isNotEmpty)
        RogueEnding(
          id: ending.id,
          name: ending.name,
          text: ending.description,
          change: ending.priority == _asidePriority ? '' : ending.change,
          operations: operations.endingOperations(ending),
          stories: [
            for (final book in books)
              if (book.endingId == ending.id)
                for (final entry in _sortedStories(book))
                  RogueEndingStory(name: entry.name, unlock: entry.unlock),
          ],
        ),
  ];
}

List<RawRogueEndbookEntry> _sortedStories(RawRogueEndbook book) =>
    [...book.entries]..sort((a, b) => a.sortId.compareTo(b.sortId));
