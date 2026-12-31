import '../../domain/packs/tower.dart';

/// What the pages list of [TowerData] at one moment: the seasons told apart
/// and the areas in the groups they are shown in.
class SssView {
  const SssView._({
    required this.running,
    required this.next,
    required this.current,
    required this.others,
    required this.unreleased,
    required this.training,
    required this.retired,
    required this.history,
    required this.seasonCards,
  });

  /// [zoneIds] are the zones of the region's stages: the areas the game no
  /// longer lists are only there and in the medal list.
  factory SssView.of(
    TowerData data, {
    required int now,
    required bool includeUnreleased,
    Set<String> zoneIds = const {},
  }) {
    final running = data.runningSeason(now);
    TowerSeason? next;
    for (final season in data.seasons) {
      if (season.unreleasedSource == null &&
          season.start > now &&
          (next == null || season.start < next.start)) {
        next = season;
      }
    }

    final current = <Tower>[
      for (final id in running?.towerIds ?? const <String>[])
        if (data.tower(id) case final tower?) tower,
    ];
    final others = <Tower>[];
    final unreleased = <Tower>[];
    final training = <Tower>[];
    for (final tower in data.towers) {
      if (tower.unreleasedSource != null) {
        if (includeUnreleased) {
          unreleased.add(tower);
        }
      } else if (tower.isTraining) {
        training.add(tower);
      } else if (!current.contains(tower)) {
        others.add(tower);
      }
    }

    return SssView._(
      running: running,
      next: next,
      current: current,
      others: others,
      unreleased: unreleased,
      training: training,
      retired: {
        for (final id in {...zoneIds, ...data.retiredMedals.keys})
          if (data.isRetired(id)) id,
      }.toList()
        ..sort(),
      history: [
        for (final season in data.seasons)
          if (season != running &&
              (includeUnreleased || season.unreleasedSource == null))
            season,
      ]..sort((a, b) => b.number.compareTo(a.number)),
      seasonCards: [
        for (final card in data.cards)
          if (card.isSeasonCard &&
              (includeUnreleased || card.unreleasedSource == null))
            card,
      ],
    );
  }

  final TowerSeason? running;

  /// The region's own next season, when its tables already have it.
  final TowerSeason? next;

  /// The areas of [running], in its order.
  final List<Tower> current;

  /// The region's other areas.
  final List<Tower> others;

  /// Areas only a region ahead has.
  final List<Tower> unreleased;
  final List<Tower> training;

  /// The ids of the areas the game no longer lists.
  final List<String> retired;

  /// Every season but [running], newest first.
  final List<TowerSeason> history;

  /// The leader cards of the seasons.
  final List<TowerCard> seasonCards;
}

/// What clearing every floor of [tower] once gives. A sum of the table's
/// numbers, not a number of the table.
List<TowerDrop> sumOfDrops(Tower tower, {required bool emergency}) {
  final sums = <String, TowerDrop>{};
  for (final floor in tower.floors) {
    final stage = emergency ? floor.emergency : floor.normal;
    for (final drop in stage?.drops ?? const <TowerDrop>[]) {
      final before = sums[drop.itemId];
      sums[drop.itemId] = TowerDrop(
        itemId: drop.itemId,
        min: (before?.min ?? 0) + drop.min,
        max: (before?.max ?? 0) + drop.max,
      );
    }
  }
  return sums.values.toList();
}

/// The number in the id of an area (`tower_n_03`: 3), which names a retired
/// one: the game's tables no longer have its name.
int towerNumberOf(String towerId) =>
    int.tryParse(towerId.substring(towerId.lastIndexOf('_') + 1)) ?? 0;
