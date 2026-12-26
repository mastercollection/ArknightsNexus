import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../services/recruit_engine.dart';
import '../shared/region_snapshot_providers.dart';

/// The lowest rarity the "hide lower results" switch keeps, and the lower
/// of the two the guarantee list is made for.
const recruitHighRarity = 4;

/// What the calculator pages read: the region's recruitment rules and the
/// operators' names by id.
class RecruitView {
  const RecruitView({required this.engine, required this.operators});

  final RecruitEngine engine;
  final Map<String, OperatorSummary> operators;

  /// The operator's name, or its id while the list does not have it.
  String nameOf(String operatorId) => operators[operatorId]?.name ?? operatorId;
}

/// Reloads with the region and with `dataRevisionProvider`, as the
/// recruitment block it is built from does.
final recruitViewProvider = FutureProvider<RecruitView>((ref) async {
  final data = await ref.watch(recruitDataProvider.future);
  final region = ref.watch(regionProvider);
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

/// The tags marked in the calculator and its one switch.
class RecruitSelection {
  const RecruitSelection({this.tagIds = const [], this.hideLow = false});

  /// In the order they were marked; at most [recruitTagLimit].
  final List<int> tagIds;

  /// Whether results that guarantee less than [recruitHighRarity] are
  /// hidden.
  final bool hideLow;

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

  /// Replaces the selection with the first [recruitTagLimit] of [tagIds].
  void replace(Iterable<int> tagIds) {
    _set(tagIds.toSet().take(recruitTagLimit).toList());
  }

  void clear() => _set(const []);

  void setHideLow(bool value) {
    state = RecruitSelection(tagIds: state.tagIds, hideLow: value);
  }

  void _set(List<int> tagIds) {
    state = RecruitSelection(
      tagIds: List.unmodifiable(tagIds),
      hideLow: state.hideLow,
    );
  }
}
