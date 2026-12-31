import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../domain/packs/level_index.dart';
import '../../domain/packs/preview.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/level_index_service.dart';
import '../shared/app_prefs.dart';
import '../shared/preview_content.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'modules_data.dart';

enum ModulesView { stage, operator }

/// What a planner page shows.
class ModulesFilters {
  const ModulesFilters({
    this.view = ModulesView.stage,
    this.query = '',
    this.professions = const {},
    this.types = const {},
    this.readyOnly,
  });

  final ModulesView view;

  /// Picks stages or operators; it never takes missions out of a stage, so
  /// the runs stay the same while the user types.
  final String query;

  /// As `OperatorDetail.profession`.
  final Set<String> professions;

  /// As `OperatorModule.typeName2`.
  final Set<String> types;

  /// Only modules the imported account can unlock now. Null until the user
  /// chooses: on with an account, see [showsReadyOnly].
  final bool? readyOnly;

  bool showsReadyOnly(AccountProfile? account) =>
      account != null && (readyOnly ?? true);

  /// The filters of the panel in use; search, view and the account switch
  /// are on the page itself.
  int get activeCount =>
      (professions.isEmpty ? 0 : 1) + (types.isEmpty ? 0 : 1);

  ModulesFilters copyWith({
    ModulesView? view,
    String? query,
    Set<String>? professions,
    Set<String>? types,
    bool? readyOnly,
  }) {
    return ModulesFilters(
      view: view ?? this.view,
      query: query ?? this.query,
      professions: professions ?? this.professions,
      types: types ?? this.types,
      readyOnly: readyOnly ?? this.readyOnly,
    );
  }
}

/// Whose filters they are. Planner pages can lie over each other (an operator
/// leads to the runs of a stage), and what one does must not change the other.
class ModulesPage {
  const ModulesPage._(this.initial);

  /// A page opened by a link starts with [initial], and its filters end with
  /// it. Not const: every page is one of its own.
  ModulesPage.linked(this.initial);

  /// The planner itself, whose filters last for the session.
  static const session = ModulesPage._(ModulesFilters());

  final ModulesFilters initial;
}

final modulesFiltersProvider =
    StateProvider.autoDispose.family<ModulesFilters, ModulesPage>((ref, page) {
  _keepSession(ref, page);
  return page.initial;
});

void _keepSession(Ref ref, ModulesPage page) {
  if (page == ModulesPage.session) {
    ref.keepAlive();
  }
}

/// The region's modules; null while the region has no data.
final modulesDataOfProvider =
    FutureProvider.family<ModulesData?, RegionCode>((ref, region) async {
  final snapshot = await ref.watch(regionSnapshotOfProvider(region).future);
  return snapshot == null ? null : ModulesData.of(snapshot);
});

/// The modules only a region ahead has, of the selected region; null while
/// the user does not want to see unreleased content.
final modulesAheadProvider =
    Provider.autoDispose<AsyncValue<PreviewData>?>((ref) {
  return ref.watch(includeUnreleasedProvider)
      ? ref.watch(previewShardProvider(PreviewShard.modules))
      : null;
});

/// [modulesDataOfProvider] of the selected region, with the modules of
/// [modulesAheadProvider] once those are loaded.
final modulesDataProvider =
    Provider.autoDispose<AsyncValue<ModulesData?>>((ref) {
  final data = ref.watch(modulesDataOfProvider(ref.watch(regionProvider)));
  final ahead = ref.watch(modulesAheadProvider)?.valueOrNull;
  return ahead == null || ahead.bySource.isEmpty
      ? data
      : data.whenData((data) => data?.withAhead(ahead));
});

/// The spawn counts of the stages with missions, by `levelIndexKey`. Fails
/// where the level index pack cannot be had; the runs do not need it.
final moduleLevelsOfProvider =
    FutureProvider.family<Map<String, LevelIndexEntry>, RegionCode>(
        (ref, region) {
  final service = ref.watch(levelIndexServiceProvider);
  final modules = ref.watch(modulesDataOfProvider(region).future);
  return retriedOnReturn(ref, region, () async {
    final stages = (await modules)?.stages;
    return service.levels(region, [
      for (final group in stages ?? const <ModuleStageGroup>[])
        if (group.stage?.levelId case final levelId?) levelId,
    ]);
  });
});

/// [moduleLevelsOfProvider] of the selected region.
final moduleLevelsProvider = ofSelectedRegion(moduleLevelsOfProvider);

/// Whether a module passes the filters (the search aside).
final moduleFilterProvider = Provider.autoDispose
    .family<bool Function(ModuleEntry), ModulesPage>((ref, page) {
  _keepSession(ref, page);
  final (professions, types) = ref.watch(
    modulesFiltersProvider(page).select((f) => (f.professions, f.types)),
  );
  final account = ref.watch(accountProfileProvider).valueOrNull;
  final readyOnly = ref.watch(
    modulesFiltersProvider(page).select((f) => f.showsReadyOnly(account)),
  );
  final includeUnreleased = ref.watch(includeUnreleasedProvider);
  return (entry) =>
      (includeUnreleased || entry.unreleasedSource == null) &&
      // Amiya's modules belong to the class of their form.
      (professions.isEmpty ||
          professions.contains(entry.missions.first.profession)) &&
      (types.isEmpty || types.contains(entry.module.typeName2)) &&
      (!readyOnly || entry.accessIn(account) == ModuleAccess.ready);
});

/// The stages with a mission the filters let through, the most missions
/// first, with the runs of exactly those missions. The search is applied by
/// the page, so typing does not pack the runs again.
final moduleStagePlansProvider = Provider.autoDispose
    .family<List<ModuleStagePlan>, ModulesPage>((ref, page) {
  _keepSession(ref, page);
  final data = ref.watch(modulesDataProvider).valueOrNull;
  final keep = ref.watch(moduleFilterProvider(page));
  final plans = [
    for (final group in data?.stages ?? const <ModuleStageGroup>[])
      group.plan(keep),
  ].where((plan) => !plan.isEmpty).toList();
  // List.sort is not stable: the stage table's order breaks ties.
  final order = {for (final (index, plan) in plans.indexed) plan: index};
  return plans
    ..sort((a, b) {
      final byCount = b.missionCount.compareTo(a.missionCount);
      return byCount != 0 ? byCount : order[a]!.compareTo(order[b]!);
    });
});

/// The operators with a module the filters let through, with only those.
final moduleOperatorsProvider = Provider.autoDispose
    .family<List<ModuleOperatorGroup>, ModulesPage>((ref, page) {
  _keepSession(ref, page);
  final data = ref.watch(modulesDataProvider).valueOrNull;
  final keep = ref.watch(moduleFilterProvider(page));
  return [
    for (final group in data?.operators ?? const <ModuleOperatorGroup>[])
      if (group.modules.where(keep).toList() case final modules
          when modules.isNotEmpty)
        ModuleOperatorGroup(group.operator, modules),
  ];
});
