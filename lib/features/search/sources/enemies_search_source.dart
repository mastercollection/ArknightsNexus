import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/region_reference.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/enemy_service.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_providers.dart';
import '../../shared/region_snapshot_providers.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// Every enemy of the region by name, archive code, rank and race, then the
/// archive enemies of the regions ahead.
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
    final own = ref.watch(enemiesSearchIndexProvider.future);
    final ahead = ref.watch(enemiesAheadSearchIndexProvider);
    final aheadLoaded = ref.watch(enemiesAheadSearchIndexProvider.future);
    return hitsWithAhead(
      searchHitsOf(await own, needle),
      ahead,
      aheadLoaded,
      needle,
    );
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async {
    // Asked again when these are there: what the region has does not wait.
    final ahead = ref.watch(enemiesAheadSearchIndexProvider).valueOrNull;
    final own = await ref.watch(enemiesSearchIndexProvider.future);
    return (own[hitId] ?? ahead?[hitId])?.value;
  }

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

/// The archive enemies of the regions ahead; empty while unreleased content
/// is off.
final enemiesAheadSearchIndexProvider =
    FutureProvider.autoDispose<SearchIndex<SearchHit>>((ref) async {
  final i18n = ref.watch(i18nProvider);
  final region = ref.watch(regionProvider);
  final snapshot = ref.watch(regionSnapshotOfProvider(region).future);
  final ahead = await ref.watch(enemyAheadOfProvider(region).future);
  return enemiesSearchIndex(
    ahead.entries,
    (await snapshot)?.reference ?? const RegionReference(),
    i18n,
    sourceOf: ahead.sourceOf,
  );
});

/// [own] and after them what [ahead] has for [needle].
///
/// The region's hits do not wait for a pack: the search runs again when it is
/// there. Only when they are none does it wait for [loaded], or it would say
/// that nothing was found. Without the pack there are the region's alone.
Future<List<SearchHit>> hitsWithAhead(
  List<SearchHit> own,
  AsyncValue<SearchIndex<SearchHit>> ahead,
  Future<SearchIndex<SearchHit>> loaded,
  String needle,
) async {
  var index = ahead.valueOrNull;
  if (index == null && own.isEmpty) {
    try {
      index = await loaded;
    } catch (_) {
      // The list of the enemies and of the items says so.
    }
  }
  return [...own, if (index != null) ...searchHitsOf(index, needle)];
}

/// The archive's enemies in its order, then the ones it does not list
/// (devices, summons and copies of a level), which have a page as well.
/// [sourceOf] names the region of an enemy the selected one does not have.
SearchIndex<SearchHit> enemiesSearchIndex(
  Iterable<EnemyEntry> enemies,
  RegionReference reference,
  NexusI18n i18n, {
  String? Function(String enemyId)? sourceOf,
}) {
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
        unreleasedSource: sourceOf?.call(enemy.enemyId),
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
