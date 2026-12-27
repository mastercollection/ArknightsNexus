import '../../../../domain/packs/rogue_guide.dart';
import 'rogue_events_normalizer.dart';
import 'rogue_guide_normalizer.dart';
import 'rogue_theme.dart';

/// [guide], which is that of [theme], with what the same theme has in the
/// regions of [ahead] and the region itself has not. The additions stand
/// after the region's own entries of their kind and carry their source; the
/// region's own text never changes.
RogueGuide mergeRogueGuide(
  RogueGuide guide,
  RogueTheme theme,
  List<RogueAheadTheme> ahead,
) {
  var merged = guide;
  final known = _KnownIds()..add(theme);
  for (final (:source, theme: aheadTheme) in ahead) {
    merged = _merge(
      merged,
      normalizeRogueGuide(aheadTheme, normalizeRogueEvents(aheadTheme)),
      source,
      known,
    );
    known.add(aheadTheme);
  }
  return merged;
}

/// Everything the tables of the region and of the sources before have, listed
/// in the guide or not: a blank row of the region is known, not unreleased.
final class _KnownIds {
  final stages = <String>{};
  final items = <String>{};
  final endings = <String>{};

  void add(RogueTheme theme) {
    stages.addAll([for (final stage in theme.raw.stages) stage.id]);
    items.addAll(theme.raw.items.keys);
    endings.addAll([for (final ending in theme.raw.endings) ending.id]);
  }
}

RogueGuide _merge(
  RogueGuide own,
  RogueGuide ahead,
  String source,
  _KnownIds known,
) {
  // An operation the region has is found by any of its stages: the other
  // region may group it with stages that are new.
  final ownOperations = {
    for (final operation in ahead.operations)
      if ([
        for (final layout in operation.layouts) own.operation(layout.id),
      ].nonNulls.firstOrNull
          case final match?)
        operation.id: match.id,
  };
  final newOperations = [
    for (final operation in ahead.operations)
      if (!ownOperations.containsKey(operation.id) &&
          !operation.layouts.any((layout) => known.stages.contains(layout.id)))
        operation,
  ];
  final newOperationIds = {
    for (final operation in newOperations) operation.id,
  };
  final newRelics = [
    for (final relic in ahead.relics)
      if (!known.items.contains(relic.id) &&
          !relic.grades.any((version) => known.items.contains(version.id)))
        relic,
  ];
  final newRelicIds = {for (final relic in newRelics) relic.id};
  final newEndings = [
    for (final ending in ahead.endings)
      if (!known.endings.contains(ending.id)) ending,
  ];
  final newEndingIds = {for (final ending in newEndings) ending.id};

  /// The id of an operation of [ahead] in the merged guide; null for one it
  /// does not list.
  String? idOf(String operationId) =>
      ownOperations[operationId] ??
      (newOperationIds.contains(operationId) ? operationId : null);

  List<RogueSwap> swapsOf(RogueOperation operation) => [
        for (final swap in operation.swaps)
          if (idOf(swap.operationId) case final id?)
            RogueSwap(
              operationId: id,
              isReplacement: swap.isReplacement,
              relicId: swap.relicId,
            ),
      ];
  List<(String, String)> pairsOf(RogueRelic relic) => [
        for (final (from, to) in relic.swaps)
          if ((idOf(from), idOf(to)) case (final from?, final to?)) (from, to),
      ];

  // What the entries the region has gain.
  final layouts = <String, List<RogueLayout>>{};
  final swaps = <String, List<RogueSwap>>{};
  final endings = <String, List<String>>{};
  for (final operation in ahead.operations) {
    final id = ownOperations[operation.id];
    if (id == null) {
      continue;
    }
    (layouts[id] ??= []).addAll([
      for (final layout in operation.layouts)
        if (!known.stages.contains(layout.id)) layout.from(source),
    ]);
    (swaps[id] ??= []).addAll([
      for (final swap in swapsOf(operation))
        if (newOperationIds.contains(swap.operationId) ||
            newRelicIds.contains(swap.relicId))
          swap,
    ]);
    (endings[id] ??= []).addAll(operation.endings.where(newEndingIds.contains));
  }
  final aheadRelics = {for (final relic in ahead.relics) relic.id: relic};
  final aheadEndings = {for (final ending in ahead.endings) ending.id: ending};
  final aheadSquads = {for (final squad in ahead.squads) squad.id: squad};
  final aheadModes = {for (final mode in ahead.modes) mode.id: mode};

  final numbers = {for (final floor in own.floors) floor.number};
  final floors = [...own.floors];
  for (final floor in ahead.floors) {
    final number = floor.number;
    if (number != null && numbers.add(number)) {
      final next = floors.indexWhere(
        (other) => other.number == null || other.number! > number,
      );
      floors.insert(next < 0 ? floors.length : next, floor.from(source));
    }
  }

  return RogueGuide(
    floors: floors,
    nodeTypes: own.nodeTypes,
    operations: [
      for (final operation in own.operations)
        operation.copyWith(
          layouts: [...operation.layouts, ...?layouts[operation.id]],
          swaps: [...operation.swaps, ...?swaps[operation.id]],
          endings: [...operation.endings, ...?endings[operation.id]],
        ),
      for (final operation in newOperations)
        operation.copyWith(
          layouts: [
            for (final layout in operation.layouts) layout.from(source),
          ],
          swaps: swapsOf(operation),
          unreleasedSource: source,
        ),
    ],
    relics: [
      for (final relic in own.relics)
        if (aheadRelics[relic.id] case final other?)
          relic.copyWith(
            swaps: [
              ...relic.swaps,
              for (final (from, to) in pairsOf(other))
                if (newOperationIds.contains(from) ||
                    newOperationIds.contains(to))
                  (from, to),
            ],
          )
        else
          relic,
      for (final relic in newRelics)
        relic.copyWith(swaps: pairsOf(relic), unreleasedSource: source),
    ],
    squads: [
      for (final squad in own.squads)
        squad.withLevels([
          ...squad.levels,
          for (final level in aheadSquads[squad.id]?.levels ?? const [])
            if (!known.items.contains(level.id)) level.from(source),
        ]),
      for (final squad in ahead.squads)
        if (!known.items.contains(squad.id)) squad.from(source),
    ],
    modes: [
      for (final mode in own.modes)
        mode.withGrades([
          ...mode.grades,
          for (final grade in aheadModes[mode.id]?.grades ?? const [])
            if (!mode.grades.any((own) => own.grade == grade.grade))
              grade.from(source),
        ]),
    ],
    endings: [
      for (final ending in own.endings)
        ending.withOperations([
          ...ending.operations,
          for (final id in aheadEndings[ending.id]?.operations ?? const [])
            if (newOperationIds.contains(id)) id,
        ]),
      for (final ending in newEndings)
        ending.withOperations(
          [
            for (final id in ending.operations)
              if (idOf(id) case final id?) id,
          ],
          unreleasedSource: source,
        ),
    ],
    resources: own.resources,
  );
}
