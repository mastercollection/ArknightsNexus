import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/operator.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/operator_service.dart';
import '../../operators/operator_list_extras.dart';
import '../../shared/app_prefs.dart';
import '../../shared/operator_lookup.dart';
import '../../shared/operator_search.dart';
import '../search_match.dart';
import 'search_source.dart';

/// Operators by name, code name, class, branch, recruitment tag, status
/// term, faction, skill and talent. The further classes of an operator
/// (Amiya's) are results of their own; the operators nobody can obtain are
/// not found at all.
class OperatorsSearchSource extends SearchSource {
  const OperatorsSearchSource();

  @override
  String get id => 'operators';

  @override
  String get titleKey => 'search.group.operators';

  @override
  IconData get icon => Icons.diamond_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    if (needle.isEmpty) {
      return const [];
    }
    final unreleased = ref.watch(includeUnreleasedProvider);
    final index = await ref.watch(operatorsSearchIndexProvider.future);
    return searchHitsOf(
      index,
      needle,
      include: (hit) => unreleased || hit.unreleasedSource == null,
    );
  }

  @override
  Iterable<FutureProvider<Object?>> loads(WidgetRef ref, RegionCode region) =>
      [...super.loads(ref, region), operatorsSearchIndexProvider];

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      (await ref.watch(operatorsSearchIndexProvider.future))[hitId]?.value;

  @override
  String locationOf(String hitId) => '/operators/${Uri.encodeComponent(hitId)}';
}

/// The operator list is there before the whole snapshot is decoded, so
/// operators are found at once; their skills and talents join when it is,
/// and the forms of an operator when their pack is there.
final operatorsSearchIndexProvider =
    FutureProvider<SearchIndex<SearchHit>>((ref) async {
  final region = ref.watch(regionProvider);
  final i18n = ref.watch(i18nProvider);
  ref.watch(dataRevisionProvider);
  final service = ref.watch(operatorServiceProvider);
  final names = ref.watch(operatorSearchNamesProvider).valueOrNull ?? const {};
  final forms = ref.watch(operatorFormsProvider).valueOrNull;
  final operators = await service.listOperators(OperatorQuery(region: region));
  if (forms == null) {
    return operatorsSearchIndex(operators, i18n, names: names);
  }
  final extras = OperatorListExtras.of(forms, operators);
  return operatorsSearchIndex(
    extras.withForms(operators),
    i18n,
    names: {...names, ...extras.names},
  );
});

/// In the list's own order, newest first.
SearchIndex<SearchHit> operatorsSearchIndex(
  Iterable<OperatorSummary> operators,
  NexusI18n i18n, {
  Map<String, OperatorSearchNames> names = const {},
}) {
  return SearchIndex([
    for (final operator in operators)
      SearchEntry(
        SearchHit(
          sourceId: 'operators',
          id: operator.id,
          title: operator.name,
          subtitle: searchSubtitle([
            '★${operator.rarity}',
            i18n.profession(operator.profession),
            operator.branch,
          ]),
          art: SearchArt.operator,
          artId: operator.id,
          unreleasedSource: operator.unreleasedSource,
        ),
        id: operator.id,
        names: [operator.name, operator.codename],
        details: [
          i18n.profession(operator.profession),
          operator.branch,
          ...operator.tags,
          ...operator.baTags,
          ...operator.nations,
          ...operator.groups,
          ...operator.teams,
          ...?names[operator.id]?.skills,
          ...?names[operator.id]?.talents,
        ],
        keywords: [operator.profession],
      ),
  ]);
}
