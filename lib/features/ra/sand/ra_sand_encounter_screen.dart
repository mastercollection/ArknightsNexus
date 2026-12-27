import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_sand_detail_page.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// `/tools/ra/sand/encounters/:encounterId`: an encounter scene by scene,
/// with what each choice takes and, where the ids say so, leads to.
class RaSandEncounterScreen extends ConsumerStatefulWidget {
  const RaSandEncounterScreen({required this.encounterId, super.key});

  static const routeName = 'ra-sand-encounter';

  final String encounterId;

  @override
  ConsumerState<RaSandEncounterScreen> createState() =>
      _RaSandEncounterScreenState();
}

class _RaSandEncounterScreenState extends ConsumerState<RaSandEncounterScreen> {
  final _scenes = <String, GlobalKey>{};

  GlobalKey _keyOf(String sceneId) => _scenes[sceneId] ??= GlobalKey();

  void _show(String sceneId) {
    final scene = _keyOf(sceneId).currentContext;
    if (scene != null) {
      Scrollable.ensureVisible(
        scene,
        duration: const Duration(milliseconds: 250),
        alignment: 0.05,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return RaSandDetailPage<RaSandEvents>(
      i18n: i18n,
      tab: RaSandTab.encounters,
      data: ref.watch(raSandEventsProvider),
      onRetry: () => ref.invalidate(raSandEventsOfProvider),
      title: (events) => events.encounter(widget.encounterId)?.title,
      builder: (events) {
        final encounter = events.encounter(widget.encounterId)!;
        final reached = {
          encounter.scenes.first.id,
          for (final scene in encounter.scenes)
            for (final choice in scene.choices) choice.nextScene,
        };
        return [
          // One column: the scenes follow each other.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (encounter.scenes.length > 1) ...[
                Text(
                  i18n.t('ra_sand.encounter.linkNote'),
                  style: RdText.small.copyWith(height: 1.45),
                ),
                const SizedBox(height: 12),
              ],
              for (final (index, scene) in encounter.scenes.indexed) ...[
                if (index > 0) const SizedBox(height: 12),
                _SceneCard(
                  key: _keyOf(scene.id),
                  encounter: encounter,
                  scene: scene,
                  number: index + 1,
                  isLinked: reached.contains(scene.id),
                  i18n: i18n,
                  onOpen: _show,
                ),
              ],
            ],
          ),
        ];
      },
    );
  }
}

class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.encounter,
    required this.scene,
    required this.number,
    required this.isLinked,
    required this.i18n,
    required this.onOpen,
    super.key,
  });

  final RaSandEncounter encounter;
  final RaSandScene scene;
  final int number;
  final bool isLinked;
  final NexusI18n i18n;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => RdCard.tile(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (encounter.scenes.length > 1)
                  RdPill(
                    label: i18n.t('ra_sand.encounter.scene', {
                      'number': number,
                    }),
                    color: RdColors.accentSoft,
                    textColor: RdColors.accentText,
                  ),
                RdHeading(scene.title),
                if (!isLinked)
                  RdPill(label: i18n.t('ra_sand.encounter.unlinked')),
              ],
            ),
            const SizedBox(height: 8),
            RaSandText(
              scene.text,
              style: RaSandText.body.copyWith(fontSize: 13.5),
            ),
            for (final choice in scene.choices) ...[
              const SizedBox(height: 8),
              _ChoiceBox(
                choice: choice,
                next: encounter.scenes.indexWhere(
                      (scene) => scene.id == choice.nextScene,
                    ) +
                    1,
                i18n: i18n,
                onOpen: onOpen,
              ),
            ],
          ],
        ),
      );
}

class _ChoiceBox extends StatelessWidget {
  const _ChoiceBox({
    required this.choice,
    required this.next,
    required this.i18n,
    required this.onOpen,
  });

  final RaSandChoice choice;

  /// The number of the scene it leads to; 0 for none.
  final int next;
  final NexusI18n i18n;
  final ValueChanged<String> onOpen;

  /// A dispatch has its cost apart from the choice, which is free then.
  int get _cost => choice.cost + (choice.dispatch?.cost ?? 0);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.control),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: RaSandText(
                    choice.title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                ),
                if (_cost > 0) ...[
                  const SizedBox(width: 8),
                  RdPill(
                    label: i18n.t('ra_sand.encounter.cost', {
                      'count': _cost,
                    }),
                    color: RdColors.white8,
                  ),
                ],
                if (choice.leaves) ...[
                  const SizedBox(width: 8),
                  RdPill(
                    label: i18n.t('ra_sand.encounter.leave'),
                    color: RdColors.white8,
                  ),
                ],
              ],
            ),
            if (choice.text.isNotEmpty) ...[
              const SizedBox(height: 4),
              RaSandText(choice.text),
            ],
            // The dispatch repeats this text, so it is not shown there.
            if (choice.dispatch case final dispatch?) ...[
              const SizedBox(height: 8),
              _Dispatch(dispatch: dispatch, i18n: i18n),
            ],
            if (next > 0) ...[
              const SizedBox(height: 8),
              RdChip(
                key: ValueKey('ra-sand-next-${choice.nextScene}'),
                label: i18n.t('ra_sand.encounter.next', {'number': next}),
                leading: const Icon(
                  Icons.subdirectory_arrow_right,
                  size: 15,
                  color: RdColors.accentHover,
                ),
                onPressed: () => onOpen(choice.nextScene),
              ),
            ],
          ],
        ),
      );
}

const _professions = {
  'PIONEER': 'Vanguard',
  'WARRIOR': 'Guard',
  'TANK': 'Defender',
  'SNIPER': 'Sniper',
  'CASTER': 'Caster',
  'MEDIC': 'Medic',
  'SUPPORT': 'Supporter',
  'SPECIAL': 'Specialist',
};

String _profession(NexusI18n i18n, String id) =>
    i18n.profession(_professions[id] ?? id);

/// Who has to go, for how long, and what it may bring.
class _Dispatch extends StatelessWidget {
  const _Dispatch({required this.dispatch, required this.i18n});

  final RaSandDispatch dispatch;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RaSandFacts([
            (
              i18n.t('ra_sand.dispatch.operators'),
              '${dispatch.operators}',
            ),
            (
              i18n.t('ra_sand.dispatch.elite'),
              '${dispatch.elite}',
            ),
            (
              i18n.t('ra_sand.dispatch.professions'),
              dispatch.professions.isEmpty
                  ? i18n.t('ra_sand.dispatch.any')
                  : dispatch.professions
                      .map((id) => _profession(i18n, id))
                      .join(' · '),
            ),
            (
              i18n.t('ra_sand.dispatch.time'),
              i18n.t('ra_sand.days', {'count': dispatch.days}),
            ),
            if (dispatch.drinks > 0)
              (i18n.t('ra_sand.dispatch.drinks'), '${dispatch.drinks}'),
          ]),
          if (dispatch.effect.isNotEmpty) ...[
            const SizedBox(height: 6),
            RaSandText(dispatch.effect, style: RaSandText.story),
          ],
        ],
      );
}
