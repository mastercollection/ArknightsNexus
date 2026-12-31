import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/level_ref.dart';
import '../../../domain/packs/operator_extras.dart';
import '../../../domain/packs/stories.dart';
import '../../../domain/packs/story_cast.dart';
import '../../../domain/stage.dart';
import '../../../services/operator_extras_service.dart';
import '../../shared/app_prefs.dart';
import '../../shared/operator_lookup.dart';
import '../../shared/region_async.dart';
import '../../shared/story_cast.dart';
import '../../stories/stories_providers.dart';

/// Whose records, simulation and lines the page of an operator shows.
/// [baseName] is set for another class of an operator (Amiya's), which has
/// none of its own: the page then says that they are that operator's.
typedef OperatorExtrasOwner = ({String id, String? baseName});

/// The operator a page of `(region, operatorId)` takes its records from.
///
/// An operator in the region's list needs no pack for this: only an id it
/// does not have is looked up among the forms.
final operatorExtrasOwnerOfProvider = FutureProvider.autoDispose
    .family<OperatorExtrasOwner, (RegionCode, String)>((ref, key) async {
  final (region, operatorId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(operatorServiceProvider);
  if (await service.getOperatorDetail(region, operatorId) != null) {
    return (id: operatorId, baseName: null);
  }
  final lookup = await ref.watch(operatorLookupOfProvider(key).future);
  final baseId = lookup?.baseId;
  if (baseId == null) {
    return (id: operatorId, baseName: null);
  }
  final base = await service.getOperatorDetail(region, baseId);
  return (id: baseId, baseName: base?.name ?? lookup!.detail.name);
});

/// The records and the simulation of an operator, with everything a region
/// ahead has; [extras] is null while the region's pack is not published.
typedef OperatorExtrasView = ({
  OperatorExtrasOwner owner,
  OperatorExtras? extras,
});

final _packOfProvider = FutureProvider.autoDispose
    .family<OperatorExtras?, (RegionCode, String)>((ref, key) {
  final (region, operatorId) = key;
  ref.watch(dataRevisionProvider);
  final service = ref.watch(operatorExtrasServiceProvider);
  return retriedOnReturn(
    ref,
    region,
    () => service.extras(region, operatorId),
  );
});

final _viewOfProvider = FutureProvider.autoDispose
    .family<OperatorExtrasView, (RegionCode, String)>((ref, key) async {
  final (region, _) = key;
  final owner = await ref.watch(operatorExtrasOwnerOfProvider(key).future);
  final extras = await ref.watch(_packOfProvider((region, owner.id)).future);
  return (owner: owner, extras: extras);
});

final _viewProvider = ofSelectedRegionFamilyAutoDispose(_viewOfProvider);

/// The records and the simulation the page of an operator shows in the
/// selected region: without those of a region ahead while the user does not
/// want to see unreleased content.
final operatorExtrasProvider = Provider.autoDispose
    .family<AsyncValue<OperatorExtrasView>, String>((ref, operatorId) {
  final view = ref.watch(_viewProvider(operatorId)).orLoading;
  return ref.watch(includeUnreleasedProvider)
      ? view
      : view.whenData(
          (view) => (owner: view.owner, extras: view.extras?.released),
        );
});

/// Asks again for whatever [operatorExtrasProvider] could not load.
void retryOperatorExtras(WidgetRef ref) {
  _retryOwner(ref);
  ref.invalidate(_packOfProvider);
}

void _retryOwner(WidgetRef ref) {
  // The lookup keeps the failure of the pack it asks for a form.
  ref
    ..invalidate(operatorFormsOfProvider)
    ..invalidate(operatorExtrasOwnerOfProvider);
}

/// The level file of [paradox], from the region that has it.
LevelRef paradoxLevelRef(OperatorParadox paradox) => LevelRef(
      levelId: paradox.levelId,
      title: paradox.name,
      source: switch (paradox.unreleasedSource) {
        final source? => RegionCode.parse(source),
        null => null,
      },
    );

/// The operators the simulation of `(region, operatorId)` is played with:
/// the level gives them all. Empty without a simulation. The operator is the
/// one the simulation belongs to ([OperatorExtrasOwner.id]).
///
/// The same detail the page's map shows, so nothing is downloaded twice.
final paradoxSquadOfProvider = FutureProvider.autoDispose
    .family<List<StageSquadMember>, (RegionCode, String)>((ref, key) async {
  final (region, _) = key;
  final service = ref.watch(stageServiceProvider);
  final extras = await ref.watch(_packOfProvider(key).future);
  final paradox = extras?.paradox;
  if (paradox == null) {
    return const [];
  }
  return (await service.levelDetail(region, paradoxLevelRef(paradox))).squad;
});

/// [paradoxSquadOfProvider] of the selected region, by operator id.
final paradoxSquadProvider =
    ofSelectedRegionFamilyAutoDispose(paradoxSquadOfProvider);

/// The stories an operator speaks in, most lines first; [sets] is null while
/// the region's cast is not published. A set the story archive does not have
/// (an older pack) is left out: there is no name to show and no page to open.
typedef OperatorAppearances = ({
  OperatorExtrasOwner owner,
  List<(StorySet, StoryAppearance)>? sets,
});

final operatorAppearancesOfProvider = FutureProvider.autoDispose
    .family<OperatorAppearances, (RegionCode, String)>((ref, key) async {
  final (region, _) = key;
  final owner = await ref.watch(operatorExtrasOwnerOfProvider(key).future);
  final cast = await ref.watch(storyCastOfProvider(region).future);
  if (cast == null) {
    return (owner: owner, sets: null);
  }
  final spoken = cast.ofOperator(owner.id);
  if (spoken.isEmpty) {
    return (owner: owner, sets: const <(StorySet, StoryAppearance)>[]);
  }
  final stories = await ref.watch(storiesDataOfProvider(region).future);
  return (
    owner: owner,
    sets: [
      for (final appearance in spoken)
        if (stories.set(appearance.setId) case final set?) (set, appearance),
    ],
  );
});

/// [operatorAppearancesOfProvider] of the selected region, by operator id.
final operatorAppearancesProvider =
    ofSelectedRegionFamilyAutoDispose(operatorAppearancesOfProvider);

/// Asks again for whatever [operatorAppearancesProvider] could not load.
void retryOperatorAppearances(WidgetRef ref) {
  _retryOwner(ref);
  ref
    ..invalidate(storyCastOfProvider)
    ..invalidate(storiesDataOfProvider);
}
