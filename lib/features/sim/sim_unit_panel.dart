import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/rich_description.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_loadout.dart';
import '../../services/sim/sim_range.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operator_detail_view_model.dart' show buildRangeMatrix;
import '../operators/operator_detail_widgets.dart' show RangeGrid;
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'sim_controller.dart';

/// Name of what a range shows: the normal attack, a skill, a talent.
String simViewLabel(NexusI18n i18n, SimRangeView view) =>
    i18n.t('sim.view.${view.name}');

String simFacingLabel(NexusI18n i18n, SimFacing facing) =>
    i18n.t('sim.facing.${facing.name}');

/// The four directions as buttons; the current one is lit.
class SimFacingButtons extends StatelessWidget {
  const SimFacingButtons({
    required this.i18n,
    required this.facing,
    required this.onChanged,
    this.size = 40,
    super.key,
  });

  final NexusI18n i18n;
  final SimFacing facing;
  final ValueChanged<SimFacing> onChanged;
  final double size;

  static const _icons = {
    SimFacing.left: Icons.arrow_back,
    SimFacing.up: Icons.arrow_upward,
    SimFacing.down: Icons.arrow_downward,
    SimFacing.right: Icons.arrow_forward,
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: i18n.t('sim.facing'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          for (final MapEntry(key: option, value: icon) in _icons.entries)
            RdIconButton(
              key: ValueKey('sim-face-${option.name}'),
              icon: icon,
              tooltip: simFacingLabel(i18n, option),
              size: size,
              iconSize: 18,
              active: option == facing,
              toggled: option == facing,
              onPressed: () => onChanged(option),
            ),
        ],
      ),
    );
  }
}

/// Which of its ranges a unit shows; nothing for a unit with one.
class SimViewSwitch extends StatelessWidget {
  const SimViewSwitch({
    required this.i18n,
    required this.unit,
    required this.view,
    required this.onChanged,
    super.key,
  });

  final NexusI18n i18n;
  final SimUnit unit;
  final SimRangeView view;
  final ValueChanged<SimRangeView> onChanged;

  @override
  Widget build(BuildContext context) {
    final views = unit.ranges.views;
    if (views.length < 2) {
      return const SizedBox.shrink();
    }
    return RdSegmented<SimRangeView>(
      semanticLabel: i18n.t('sim.view'),
      height: 34,
      segments: [
        for (final option in views)
          RdSegment(
            option,
            simViewLabel(i18n, option),
            key: ValueKey('sim-view-${option.name}'),
          ),
      ],
      selected: views.contains(view) ? view : SimRangeView.attack,
      onChanged: onChanged,
    );
  }
}

/// A squad member's name, training, range and summons. Elite phase, skill and
/// module can be changed here; the change belongs to the squad and is saved
/// with it. A summon shows what it is and its range.
class SimUnitDetails extends ConsumerWidget {
  const SimUnitDetails({
    required this.operatorId,
    required this.view,
    required this.onView,
    required this.onLoadout,
    this.notice,
    this.placed = const {},
    this.onSummon,
    super.key,
  });

  /// The [SimUnit.id] of a member or of a summon.
  final String operatorId;
  final SimRangeView view;
  final ValueChanged<SimRangeView> onView;

  /// Called with the changed training, or null to go back to the account's
  /// training or the maximum.
  final ValueChanged<SimLoadout?> onLoadout;

  /// What the last change did besides, such as taking the unit off the map.
  final String? notice;

  /// The [SimUnit.id] of everything on the map.
  final Set<String> placed;

  /// Takes the summon of that [SimUnit.id] in hand; without it the summons
  /// are listed only.
  final ValueChanged<String>? onSummon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final units = ref.watch(simUnitsProvider);
    final unit = units[operatorId];
    if (unit == null) {
      return RdNotice(text: i18n.t('sim.member.unknown'));
    }
    if (unit.summon != null) {
      return _summon(i18n, unit);
    }
    final operator = unit.operator;
    final summons = [
      for (final other in units.values)
        if (other.summon != null && other.operator.id == operatorId) other,
    ];
    final loadout = unit.loadout;
    final training = ref.watch(simTrainingProvider(operatorId));
    void change(SimLoadout next) => onLoadout(next.fitted(operator));

    final skills = simSkillIndexes(operator, loadout.elite);
    final skill = loadout.skill;
    final modules = simModules(operator, loadout.elite);
    final module = modules
        .where((module) => module.uniEquipId == loadout.moduleId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            RdPill(label: i18n.t(_standsOnKey(unit))),
            if (!unit.counts) RdPill(label: i18n.t('sim.uncounted')),
            if (operator.unreleasedSource case final source?)
              UnreleasedBadge(label: unreleasedLabel(i18n, source)),
          ],
        ),
        const SizedBox(height: 14),
        if (summons.isNotEmpty) ...[
          _Summons(
            i18n: i18n,
            summons: summons,
            placed: placed,
            onSummon: onSummon,
          ),
          const SizedBox(height: 16),
        ],
        Text(i18n.t('sim.range'), style: RdText.sectionTitle),
        const SizedBox(height: 10),
        if (unit.ranges.views.length > 1) ...[
          SimViewSwitch(
            i18n: i18n,
            unit: unit,
            view: view,
            onChanged: onView,
          ),
          const SizedBox(height: 10),
        ],
        _range(i18n, unit.ranges.of(view)),
        if (unit.ranges.of(view).groundSteps > 0) ...[
          const SizedBox(height: 4),
          Text(i18n.t('sim.range.ground.note'), style: RdText.small),
        ],
        if (view == SimRangeView.talent && unit.ranges.talent != null) ...[
          const SizedBox(height: 8),
          Text(i18n.t('sim.view.talent.note'), style: RdText.small),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(i18n.t('sim.training'), style: RdText.sectionTitle),
                  const SizedBox(height: 2),
                  Text(
                    i18n.t('sim.training.${training.name}'),
                    style: RdText.small,
                  ),
                ],
              ),
            ),
            if (training == SimTraining.own)
              RdButton(
                key: const Key('sim-training-reset'),
                label: i18n.t('sim.training.reset'),
                height: 36,
                variant: RdButtonVariant.ghost,
                onPressed: () => onLoadout(null),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (notice case final notice?) ...[
          Semantics(
            liveRegion: true,
            child: RdNotice(
              key: const Key('sim-training-notice'),
              text: notice,
              tone: RdNoticeTone.warn,
            ),
          ),
          const SizedBox(height: 10),
        ],
        _Field(
          label: i18n.t('sim.elite'),
          child: RdSegmented<int>(
            semanticLabel: i18n.t('sim.elite'),
            height: 36,
            segments: [
              for (var elite = 0; elite <= simMaxElite(operator); elite++)
                RdSegment(elite, '$elite', key: ValueKey('sim-elite-$elite')),
            ],
            selected: loadout.elite,
            onChanged: (elite) => change(loadout.copyWith(elite: elite)),
          ),
        ),
        if (skill != null) ...[
          _Field(
            label: i18n.t('sim.skill'),
            child: RdSelect<int>(
              key: const Key('sim-skill'),
              label: i18n.t('sim.skill'),
              value: skill,
              height: 42,
              options: [
                for (final index in skills)
                  RdSelectOption(
                    index,
                    '${index + 1}. ${operator.skills[index].name}',
                  ),
              ],
              onChanged: (index) {
                final next = loadout.copyWith(skill: index).fitted(operator);
                change(next);
                // Who picks a skill wants to see what it reaches.
                if (simRanges(operator, next).skill != null) {
                  onView(SimRangeView.skill);
                }
              },
            ),
          ),
          _Field(
            label: i18n.t('sim.skillLevel'),
            child: RdSelect<int>(
              key: const Key('sim-skill-level'),
              label: i18n.t('sim.skillLevel'),
              value: loadout.skillLevel,
              height: 42,
              options: [
                for (var level = 1;
                    level <= simMaxSkillLevel(operator, loadout.elite, skill);
                    level++)
                  RdSelectOption(level, _skillLevel(i18n, level)),
              ],
              onChanged: (level) => change(loadout.copyWith(skillLevel: level)),
            ),
          ),
        ],
        if (modules.isNotEmpty)
          _Field(
            label: i18n.t('sim.module'),
            child: RdSelect<String>(
              key: const Key('sim-module'),
              label: i18n.t('sim.module'),
              value: loadout.moduleId ?? '',
              height: 42,
              options: [
                RdSelectOption('', i18n.t('sim.module.none')),
                for (final module in modules)
                  RdSelectOption(module.uniEquipId, _moduleName(module)),
              ],
              onChanged: (id) => change(
                loadout.withModule(
                  id.isEmpty ? null : id,
                  loadout.moduleStage == 0 ? 3 : loadout.moduleStage,
                ),
              ),
            ),
          ),
        if (module != null)
          _Field(
            label: i18n.t('sim.module.stage'),
            child: RdSegmented<int>(
              semanticLabel: i18n.t('sim.module.stage'),
              height: 36,
              segments: [
                for (var stage = 1; stage <= module.maxStage; stage++)
                  RdSegment(
                    stage,
                    '$stage',
                    key: ValueKey('sim-module-stage-$stage'),
                  ),
              ],
              selected: loadout.moduleStage,
              onChanged: (stage) =>
                  change(loadout.withModule(loadout.moduleId, stage)),
            ),
          ),
      ],
    );
  }

  Widget _range(NexusI18n i18n, SimReach reach) {
    final matrix = !reach.isGrid
        ? null
        : buildRangeMatrix(
            OperatorRange(
              id: operatorId,
              grids: [
                for (final cell in reach.cells)
                  OperatorRangeGrid(row: cell.row, col: cell.col),
              ],
            ),
          );
    return matrix != null
        ? RangeGrid(matrix, cell: 20)
        : Text(
            reach.wholeMap
                ? i18n.t('sim.range.wholeMap')
                : reach.toEdge
                    ? i18n.t('sim.range.toEdge')
                    : reach.groundSteps > 0
                        ? i18n.t(
                            'sim.range.ground',
                            {'count': reach.groundSteps},
                          )
                        : i18n.t('sim.range.none'),
            style: RdText.secondary,
          );
  }

  Widget _summon(NexusI18n i18n, SimUnit unit) {
    final summon = unit.summon!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            RdPill(
              label: i18n.t('sim.summon.of', {'name': unit.operator.name}),
            ),
            RdPill(label: i18n.t(_standsOnKey(unit))),
          ],
        ),
        if (summon.archetypeDescription.trim() case final trait
            when trait.isNotEmpty) ...[
          const SizedBox(height: 12),
          RichTextContent(
            segments: parseRichDescription(trait),
            style: RdText.secondary.copyWith(height: 1.5),
          ),
        ],
        const SizedBox(height: 14),
        Text(i18n.t('sim.range'), style: RdText.sectionTitle),
        const SizedBox(height: 10),
        _range(i18n, unit.ranges.attack),
        const SizedBox(height: 12),
        Text(i18n.t('sim.summon.note'), style: RdText.small),
      ],
    );
  }

  /// 8 to 10 are the masteries.
  String _skillLevel(NexusI18n i18n, int level) =>
      level <= 7 ? '$level' : i18n.t('sim.mastery', {'level': level - 7});

  String _moduleName(OperatorModule module) {
    final type = module.typeName2;
    return type.isEmpty
        ? module.uniEquipName
        : '$type · ${module.uniEquipName}';
  }
}

String _standsOnKey(SimUnit unit) => switch (unit.standsOn) {
      (melee: true, ranged: true) => 'sim.position.both',
      (melee: _, ranged: true) => 'sim.position.ranged',
      _ => 'sim.position.melee',
    };

/// The summons a member brings with its skill, each with a button that takes
/// it in hand once the member is on the map.
class _Summons extends StatelessWidget {
  const _Summons({
    required this.i18n,
    required this.summons,
    required this.placed,
    required this.onSummon,
  });

  final NexusI18n i18n;
  final List<SimUnit> summons;
  final Set<String> placed;
  final ValueChanged<String>? onSummon;

  @override
  Widget build(BuildContext context) {
    final ready = placed.contains(summons.first.operator.id);
    return Column(
      key: const Key('sim-summons'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(i18n.t('sim.summon'), style: RdText.sectionTitle),
        if (!ready) ...[
          const SizedBox(height: 2),
          Text(i18n.t('sim.summon.wait'), style: RdText.small),
        ],
        for (final summon in summons) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              RdPortrait(
                charId: summon.portraitId,
                name: summon.name,
                size: 40,
                radius: RdRadii.chip,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summon.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      [
                        i18n.t(_standsOnKey(summon)),
                        if (placed.contains(summon.id)) i18n.t('sim.onMap'),
                      ].join(' · '),
                      style: RdText.small,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RdButton(
                key: ValueKey('sim-summon-${summon.portraitId}'),
                label: i18n.t(
                  placed.contains(summon.id) ? 'sim.move' : 'sim.summon.place',
                ),
                height: 36,
                variant: RdButtonVariant.tonal,
                onPressed: ready && onSummon != null
                    ? () => onSummon!(summon.id)
                    : null,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(width: 96, child: Text(label, style: RdText.muted)),
          const SizedBox(width: 8),
          Expanded(child: child),
        ],
      ),
    );
  }
}
