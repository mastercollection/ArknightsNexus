import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/preview.dart';
import '../../domain/recruit_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../services/recruit_engine.dart';
import '../shared/app_prefs.dart';
import '../shared/preview_content.dart';
import '../shared/region_snapshot_providers.dart';

/// The lowest rarity the "hide lower results" switch keeps, and the lower
/// of the two the guarantee list is made for.
const recruitHighRarity = 4;

/// What the calculator pages read: the region's recruitment rules and the
/// operators' names by id.
class RecruitView {
  const RecruitView({
    required this.engine,
    required this.operators,
    this.before,
    this.coming = const {},
  });

  /// The region's recruitment, with the [coming] operators in the pool while
  /// their switch is on.
  final RecruitEngine engine;
  final Map<String, OperatorSummary> operators;

  /// The region's recruitment as it is, to compare with; null while the
  /// switch is off.
  final RecruitEngine? before;

  /// The operators only the recruitment of a region ahead returns, by id,
  /// whether they are counted or not.
  final Map<String, RecruitComing> coming;

  /// The operators the region's recruitment returns now.
  int get poolSize => (before ?? engine).data.pool.length;

  /// How the coming operators change [result]; null when they do not or are
  /// not counted. See [RecruitEngine.changeSince].
  RecruitChange? changeOf(
    RecruitCombination result, {
    String? including,
    RecruitBand? atMost,
  }) {
    final before = this.before;
    return before == null
        ? null
        : engine.changeSince(
            before,
            result,
            including: including,
            atMost: atMost,
          );
  }

  /// This view, without a switch before, with [coming]; they are in the pool
  /// when [counted].
  RecruitView withComing(
    Map<String, RecruitComing> coming, {
    required bool counted,
  }) =>
      coming.isEmpty
          ? this
          : RecruitView(
              engine: counted
                  ? RecruitEngine(
                      engine.data.withAdded(
                        [for (final entry in coming.values) entry.entry],
                      ),
                    )
                  : engine,
              operators: operators,
              before: counted ? engine : null,
              coming: coming,
            );

  /// The operator's name, or its id while the list does not have it.
  String nameOf(String operatorId) => operators[operatorId]?.name ?? operatorId;
}

/// An operator the recruitment of [source] (`cn`) returns and the region's
/// does not yet.
typedef RecruitComing = ({String source, RecruitPoolEntry entry});

/// Reloads with the region and with `dataRevisionProvider`, as the
/// recruitment block it is built from does.
final recruitViewOfProvider =
    FutureProvider.family<RecruitView, RegionCode>((ref, region) async {
  final data = await ref.watch(recruitDataOfProvider(region).future);
  ref.watch(dataRevisionProvider);
  final operators = data.isUsable
      ? await ref
          .watch(operatorServiceProvider)
          .listOperators(OperatorQuery(region: region))
      : const <OperatorSummary>[];
  return RecruitView(
    engine: RecruitEngine(data),
    operators: {for (final operator in operators) operator.id: operator},
  );
});

/// The operators coming to a region's recruitment, by id. Empty where no
/// region is ahead and until (or unless) the list is loaded: the calculator
/// works without it.
final recruitComingOfProvider = Provider.autoDispose
    .family<Map<String, RecruitComing>, RegionCode>((ref, region) {
  final view = ref.watch(recruitViewOfProvider(region)).valueOrNull;
  if (view == null || !view.engine.data.isUsable) {
    return const {};
  }
  final shard = ref
      .watch(previewShardOfProvider((region, PreviewShard.recruit)))
      .valueOrNull;
  if (shard == null) {
    return const {};
  }
  final coming = <String, RecruitComing>{};
  for (final (source, entry)
      in previewEntries(shard, (content) => content.recruitAdded)) {
    if (view.engine.entry(entry.operatorId) == null) {
      coming.putIfAbsent(
        entry.operatorId,
        () => (source: source, entry: entry),
      );
    }
  }
  return coming;
});

/// [recruitViewOfProvider] of the selected region with the operators coming
/// to it, unless the "include unreleased" preference is off.
final recruitViewProvider = Provider.autoDispose<AsyncValue<RecruitView>>(
  (ref) {
    final region = ref.watch(regionProvider);
    final view = ref.watch(recruitViewOfProvider(region));
    if (!ref.watch(includeUnreleasedProvider)) {
      return view;
    }
    final coming = ref.watch(recruitComingOfProvider(region));
    final counted = ref.watch(
      recruitSelectionProvider.select((selection) => selection.withComing),
    );
    return view.whenData((view) => view.withComing(coming, counted: counted));
  },
);

/// The tags marked in the calculator, the recruitment time it judges them
/// at and its two switches.
class RecruitSelection {
  const RecruitSelection({
    this.tagIds = const [],
    this.maxMinutes,
    this.hideLow = false,
    this.withComing = false,
  });

  /// In the order they were marked; at most [recruitTagLimit].
  final List<int> tagIds;

  /// The end of the time band the results are judged in when that is not
  /// the longest recruitment; null for the longest. A row of the operator
  /// lookup that only holds at a shorter time sets it with its tags, so the
  /// calculator shows what the row said.
  final int? maxMinutes;

  /// Whether results that guarantee less than [recruitHighRarity] are
  /// hidden.
  final bool hideLow;

  /// Whether the operators coming to the region's recruitment are counted
  /// as if they were there.
  final bool withComing;

  bool get isFull => tagIds.length >= recruitTagLimit;
}

/// Kept for the session, so the selection is still there after a visit to
/// an operator's page. Tag ids are the same in every region, so it also
/// survives a region switch; ids a region does not offer are ignored there.
final recruitSelectionProvider =
    NotifierProvider<RecruitSelectionNotifier, RecruitSelection>(
  RecruitSelectionNotifier.new,
);

class RecruitSelectionNotifier extends Notifier<RecruitSelection> {
  @override
  RecruitSelection build() => const RecruitSelection();

  /// Marks [tagId]; false when it was marked already or five tags are.
  bool select(int tagId) {
    if (state.tagIds.contains(tagId) || state.isFull) {
      return false;
    }
    _set([...state.tagIds, tagId]);
    return true;
  }

  void deselect(int tagId) {
    if (state.tagIds.contains(tagId)) {
      _set([
        for (final id in state.tagIds)
          if (id != tagId) id,
      ]);
    }
  }

  /// Marks or clears [tagId]; false when a sixth tag was refused.
  bool toggle(int tagId) {
    if (state.tagIds.contains(tagId)) {
      deselect(tagId);
      return true;
    }
    return select(tagId);
  }

  /// Replaces the selection with the first [recruitTagLimit] of [tagIds],
  /// judged at [maxMinutes] (the longest recruitment when null).
  void replace(Iterable<int> tagIds, {int? maxMinutes}) {
    _set(
      tagIds.toSet().take(recruitTagLimit).toList(),
      maxMinutes: maxMinutes,
    );
  }

  /// Unmarks every tag and goes back to the longest recruitment.
  void clear() => _set(const [], maxMinutes: null);

  /// Judges the marked tags at [maxMinutes]; null is the longest
  /// recruitment.
  void setMaxMinutes(int? maxMinutes) {
    _set(state.tagIds, maxMinutes: maxMinutes);
  }

  void setHideLow(bool value) => _set(state.tagIds, hideLow: value);

  void setWithComing(bool value) => _set(state.tagIds, withComing: value);

  static const _keep = Object();

  /// Everything but the tags stays as it is unless it is given.
  void _set(
    List<int> tagIds, {
    Object? maxMinutes = _keep,
    bool? hideLow,
    bool? withComing,
  }) {
    state = RecruitSelection(
      tagIds: List.unmodifiable(tagIds),
      maxMinutes:
          identical(maxMinutes, _keep) ? state.maxMinutes : maxMinutes as int?,
      hideLow: hideLow ?? state.hideLow,
      withComing: withComing ?? state.withComing,
    );
  }
}
