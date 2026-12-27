import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/region_reference.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/enemy_service.dart';
import '../../enemies/enemies_tool.dart';
import '../../shared/region_snapshot_providers.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// Every enemy of the region by name, archive code, rank and race.
class EnemiesSearchSource extends SearchSource {
  const EnemiesSearchSource();

  @override
  String get id => 'enemies';

  @override
  String get titleKey => 'search.group.enemies';

  @override
  IconData get icon => enemiesTool.icon;

  /// The enemy pages belong to a tool.
  @override
  bool available(Ref ref) => ref
      .watch(nexusToolsProvider)
      .any((tool) => tool.id == enemiesTool.id && tool.available);

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    return searchHitsOf(
      await ref.watch(enemiesSearchIndexProvider.future),
      needle,
    );
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(enemiesSearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => enemyPath(hitId);
}

final enemiesSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final snapshot = await ref.watch(
    regionSnapshotOfProvider(ref.watch(regionProvider)).future,
  );
  return enemiesSearchIndex(
    snapshot?.enemies ?? const [],
    snapshot?.reference ?? const RegionReference(),
    i18n,
  );
});

/// The archive's enemies in its order, then the ones it does not list
/// (devices, summons and copies of a level), which have a page as well.
SearchIndex<SearchHit> enemiesSearchIndex(
  Iterable<EnemyEntry> enemies,
  RegionReference reference,
  NexusI18n i18n,
) {
  final archive = [
    for (final enemy in enemies)
      if (isArchiveEnemy(enemy)) enemy,
  ]..sort((a, b) => a.sortId.compareTo(b.sortId));
  final listed = [
    ...archive,
    for (final enemy in enemies)
      if (!isArchiveEnemy(enemy)) enemy,
  ];
  String rank(EnemyEntry enemy) =>
      i18n.t('stages.levelType.${enemy.levelType}');
  final hits = withTwinIds([
    for (final enemy in listed)
      SearchHit(
        sourceId: 'enemies',
        id: enemy.enemyId,
        title: enemy.name,
        subtitle: searchSubtitle([enemy.enemyIndex, rank(enemy)]),
        art: SearchArt.enemy,
        artId: enemy.enemyId,
      ),
  ]);
  return SearchIndex([
    for (final (index, enemy) in listed.indexed)
      SearchEntry(
        hits[index],
        id: enemy.enemyId,
        names: [enemy.name],
        codes: [enemy.enemyIndex ?? ''],
        details: [
          rank(enemy),
          for (final race in enemy.levels[0]?.enemyTags ?? const <String>[])
            reference.races[race] ?? race,
        ],
      ),
  ]);
}
