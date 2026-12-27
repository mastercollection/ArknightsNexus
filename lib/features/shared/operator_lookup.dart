import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../domain/packs/operator_forms.dart';
import '../../domain/packs/preview.dart';
import '../../services/normalizers/packs/operator_forms_pack.dart';
import 'preview_content.dart';
import 'region_async.dart';

/// Where an [OperatorLookup] was found: in the region's list of operators
/// ([released], those copied from a region ahead included), or in the
/// `operator_forms` pack as another class of an operator ([form]) or as one
/// nobody can obtain ([reserve]).
enum OperatorOrigin { released, form, reserve }

/// An operator by id, whichever of the region's data has it.
final class OperatorLookup {
  const OperatorLookup({
    required this.detail,
    this.origin = OperatorOrigin.released,
    this.baseId,
    this.unlockStageIds = const [],
    this.versions = const [],
    this.formModules = const [],
    this.extrasFailed = false,
  });

  /// With the operator's own modules only, then those of a region ahead
  /// ([OperatorModule.unreleasedSource]). The latter are there whether or
  /// not the user wants to see unreleased content: that is the screen's to
  /// ask.
  final OperatorDetail detail;
  final OperatorOrigin origin;

  /// Of a [OperatorOrigin.form]: the operator it belongs to.
  final String? baseId;

  /// Of a [OperatorOrigin.form]: the stages to clear before it can be used.
  final List<String> unlockStageIds;

  /// The other operators that are versions of this one, by id. The region
  /// may lack one of them.
  final List<String> versions;

  /// The modules the region's data lists under this operator although they
  /// belong to its forms ([OperatorModule.tmplId]): not in [detail]. An old
  /// plan of the operator can have them.
  final List<OperatorModule> formModules;

  /// Whether a pack could not be loaded, so that [versions] or the modules
  /// of a region ahead may be missing. Say so; the operator itself is right.
  final bool extrasFailed;
}

/// The region's `operator_forms` pack. Fails with a
/// `PackUnavailableFailure`.
final operatorFormsOfProvider =
    FutureProvider.family<OperatorFormsData, RegionCode>((ref, region) {
  ref.watch(dataRevisionProvider);
  final service = ref.watch(packServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => service.load(region, operatorFormsPack),
  );
});

/// [operatorFormsOfProvider] of the selected region.
final operatorFormsProvider = ofSelectedRegion(operatorFormsOfProvider);

/// The operator of an id: one of the region, a form or a reserve operator.
/// Null when no data of the region has the id.
///
/// The region's own data comes first, and an operator it has never fails
/// because of a pack ([OperatorLookup.extrasFailed]). An id it does not have
/// fails when the pack that may know it cannot be loaded, except where none
/// is published.
final operatorLookupOfProvider = FutureProvider.autoDispose
    .family<OperatorLookup?, (RegionCode, String)>((ref, key) async {
  final (region, operatorId) = key;
  ref.watch(dataRevisionProvider);
  // Watched before anything is awaited, so that both load at once and a
  // later retry of either is followed.
  final own =
      ref.watch(operatorServiceProvider).getOperatorDetail(region, operatorId);
  final formsLoad = _settled(ref.watch(operatorFormsOfProvider(region).future));
  final aheadLoad = _settled(
    ref.watch(previewShardOfProvider((region, PreviewShard.modules)).future),
  );

  final released = await own;
  final forms = await formsLoad;
  final ahead = await aheadLoad;
  final extrasFailed = forms.error != null || ahead.error != null;
  OperatorDetail withModules(OperatorDetail detail) => withAheadModules(
        detail.copyWith(modules: ownModulesOf(detail)),
        ahead.value ?? const PreviewData(),
      );

  if (released != null) {
    return OperatorLookup(
      detail: withModules(released),
      formModules: [
        for (final module in released.modules)
          if (!_isOwnModule(released, module)) module,
      ],
      versions: forms.value?.otherVersionsOf(operatorId) ?? const [],
      extrasFailed: extrasFailed,
    );
  }
  final data = forms.value;
  if (data == null) {
    final error = forms.error!;
    if (error is PackUnavailableFailure &&
        error.reason == PackUnavailableReason.notPublished) {
      return null;
    }
    Error.throwWithStackTrace(error, forms.stackTrace!);
  }
  for (final form in data.forms) {
    if (form.operator.id == operatorId) {
      return OperatorLookup(
        detail: withModules(form.operator),
        origin: OperatorOrigin.form,
        baseId: form.baseId,
        unlockStageIds: form.unlockStageIds,
        versions: data.otherVersionsOf(operatorId),
        extrasFailed: extrasFailed,
      );
    }
  }
  for (final operator in data.reserve) {
    if (operator.id == operatorId) {
      return OperatorLookup(
        detail: withModules(operator),
        origin: OperatorOrigin.reserve,
        versions: data.otherVersionsOf(operatorId),
        extrasFailed: extrasFailed,
      );
    }
  }
  return null;
});

/// [operatorLookupOfProvider] of the selected region, by operator id.
final operatorLookupProvider =
    ofSelectedRegionFamilyAutoDispose(operatorLookupOfProvider);

/// What [load] gave, or how it failed. An error of a future that nobody
/// awaits yet would otherwise be an unhandled one.
Future<({T? value, Object? error, StackTrace? stackTrace})> _settled<T>(
  Future<T> load,
) async {
  try {
    return (value: await load, error: null, stackTrace: null);
  } catch (error, stackTrace) {
    return (value: null, error: error, stackTrace: stackTrace);
  }
}

/// The modules of [detail] that are its own. The game lists the modules of
/// an operator's other forms under the operator (Amiya: six, four of them
/// her forms').
List<OperatorModule> ownModulesOf(OperatorDetail detail) => [
      for (final module in detail.modules)
        if (_isOwnModule(detail, module)) module,
    ];

bool _isOwnModule(OperatorDetail detail, OperatorModule module) =>
    module.tmplId.isEmpty || module.tmplId == detail.id;

/// [detail] with the modules only a region ahead has after its own, each
/// marked with where it comes from. [modules] is the shard
/// [PreviewShard.modules].
OperatorDetail withAheadModules(OperatorDetail detail, PreviewData modules) {
  final known = {for (final module in detail.modules) module.uniEquipId};
  final ahead = [
    for (final (source, module) in previewEntries(
      modules,
      (content) => [for (final entries in content.modules.values) ...entries],
    ))
      if ((module.tmplId.isEmpty ? module.charId : module.tmplId) ==
              detail.id &&
          known.add(module.uniEquipId))
        module.asUnreleased(source),
  ];
  return ahead.isEmpty
      ? detail
      : detail.copyWith(modules: [...detail.modules, ...ahead]);
}
