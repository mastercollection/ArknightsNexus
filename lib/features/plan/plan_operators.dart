import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';
import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../domain/packs/preview.dart';
import '../../domain/user_data.dart';
import '../../services/plan_cost_service.dart';
import '../../services/plan_form_modules.dart';
import '../shared/operator_lookup.dart';
import '../shared/preview_content.dart';

/// The operator of an id as a plan needs it: of the region, or another class
/// of one ([PlanOperatorDetail.isForm]). Null for an id the region's data
/// does not have, and for the reserve operators, whom nobody can raise.
///
/// Fails like [operatorLookupOfProvider]: with a [PackUnavailableFailure]
/// when the region's own data lacks the id and the pack that may have it
/// cannot be loaded.
final planOperatorOfProvider = FutureProvider.autoDispose
    .family<PlanOperatorDetail?, (RegionCode, String)>((ref, key) async {
  final lookup = await ref.watch(operatorLookupOfProvider(key).future);
  if (lookup == null || lookup.origin == OperatorOrigin.reserve) {
    return null;
  }
  return PlanOperatorDetail.of(
    lookup.detail,
    baseId: lookup.baseId,
    extrasFailed: lookup.extrasFailed,
  );
});

/// The user's plan for the pages of [region]. A plan from before the forms of
/// an operator had their own can hold their modules: those move to the plans
/// of the forms first, once, and stay where they are for as long as the pack
/// with the forms cannot be loaded.
///
/// [read] is the `read` of a container, or the `watch` of a provider that is
/// to follow the pack.
Future<UserPlan> loadUserPlan(
  T Function<T>(ProviderListenable<T> provider) read,
  RegionCode region,
) async {
  final userData = read(userDataServiceProvider);
  final plan = await userData.getUserPlan();
  try {
    final operators = read(operatorServiceProvider);
    var old = false;
    for (final planned in plan.operators) {
      if (planned.current.modules.isEmpty && planned.target.modules.isEmpty) {
        continue;
      }
      // Asked of the region's own data, so that no page waits for the pack
      // without a reason.
      final detail =
          await operators.getOperatorDetail(region, planned.operatorId);
      if (detail == null) {
        continue;
      }
      final own = ownModulesOf(detail);
      old = detail.modules.any(
        (module) =>
            !own.contains(module) &&
            (planned.current.module(module.uniEquipId) != null ||
                planned.target.module(module.uniEquipId) != null),
      );
      if (old) {
        break;
      }
    }
    if (!old) {
      return plan;
    }
    final costService = read(planCostServiceProvider);
    final forms = await read(operatorFormsOfProvider(region).future);
    return await userData.changeUserPlan(
      (plan) => moveFormModules(costService, plan, forms.forms),
    );
  } catch (error, stackTrace) {
    // The plan itself is readable, and keeps the modules as they are.
    read(appLoggerProvider)
        .warning('form modules not moved', error, stackTrace);
    return plan;
  }
}

/// The operators of a plan the region has data of, in the order asked for.
class PlanOperators {
  const PlanOperators({this.details = const [], this.failed = const []});

  final List<PlanOperatorDetail> details;

  /// The ids nobody can say anything of, because the pack that may have them
  /// could not be loaded. The plan keeps them; its numbers lack them.
  final List<String> failed;
}

/// [ids] by [load], together. An operator that only a pack knows does not
/// fail the others ([PlanOperators.failed]); every other failure is one of
/// the region's own data, and thrown.
Future<PlanOperators> loadPlanOperators(
  Iterable<String> ids,
  Future<PlanOperatorDetail?> Function(String id) load,
) async {
  final failed = <String>[];
  final details = await Future.wait([
    for (final id in ids)
      () async {
        try {
          return await load(id);
        } on PackUnavailableFailure {
          failed.add(id);
          return null;
        }
      }(),
  ]);
  return PlanOperators(
    details: details.whereType<PlanOperatorDetail>().toList(),
    failed: failed,
  );
}

/// [loadPlanOperators] for a provider, which follows the data of each.
Future<PlanOperators> watchPlanOperators(
  Ref ref,
  RegionCode region,
  Iterable<String> ids,
) =>
    loadPlanOperators(
      ids,
      (id) => ref.watch(planOperatorOfProvider((region, id)).future),
    );

/// [planOperatorOfProvider] once, for a page that keeps what it was given.
Future<PlanOperatorDetail?> readPlanOperator(
  ProviderContainer container,
  RegionCode region,
  String operatorId,
) async {
  // Held while it loads: an auto-dispose provider nobody listens to goes
  // before its packs are there.
  final subscription = container.listen(
    planOperatorOfProvider((region, operatorId)).future,
    (_, __) {},
  );
  try {
    return await subscription.read();
  } finally {
    subscription.close();
  }
}

/// [loadPlanOperators] once; see [readPlanOperator].
Future<PlanOperators> readPlanOperators(
  ProviderContainer container,
  RegionCode region,
  Iterable<String> ids,
) =>
    loadPlanOperators(ids, (id) => readPlanOperator(container, region, id));

/// Lets the packs behind [planOperatorOfProvider] load again where they
/// failed.
void retryPlanPacks(ProviderContainer container, RegionCode region) {
  final forms = operatorFormsOfProvider(region);
  if (container.exists(forms) && container.read(forms).hasError) {
    container.invalidate(forms);
  }
  final ahead = previewShardOfProvider((region, PreviewShard.modules));
  if (container.exists(ahead) && container.read(ahead).hasError) {
    container.invalidate(ahead);
  }
}

/// What a list shows of [detail].
OperatorSummary planOperatorSummary(OperatorDetail detail) => OperatorSummary(
      id: detail.id,
      name: detail.name,
      codename: detail.codename,
      rarity: detail.rarity,
      profession: detail.profession,
      branch: detail.branch,
      teams: detail.teams,
      nations: detail.nations,
      groups: detail.groups,
      baTags: detail.baTags,
      baApplied: detail.baApplied,
      thumbnailHue: detail.thumbnailHue,
      releaseOrder: detail.releaseOrder,
      unreleasedSource: detail.unreleasedSource,
      tags: detail.tags,
      facets: detail.facets,
    );

/// [operators] with the other classes of each right after it.
List<OperatorSummary> withPlanForms(
  List<OperatorSummary> operators,
  OperatorFormsData? forms,
) {
  if (forms == null || forms.forms.isEmpty) {
    return operators;
  }
  return [
    for (final operator in operators) ...[
      operator,
      for (final form in forms.forms)
        if (form.baseId == operator.id) planOperatorSummary(form.operator),
    ],
  ];
}
