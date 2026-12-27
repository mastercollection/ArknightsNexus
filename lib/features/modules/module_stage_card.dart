import 'package:flutter/material.dart';

import '../../domain/packs/level_index.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/module_mission_rules.dart';
import '../../services/normalizers/stage_rune_applier.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'module_widgets.dart';
import 'modules_data.dart';

/// The order the game lists the classes in.
const moduleProfessionOrder = [
  'Vanguard',
  'Guard',
  'Defender',
  'Sniper',
  'Caster',
  'Medic',
  'Supporter',
  'Specialist',
];

/// How many portraits a closed card shows before it only counts.
const _closedPortraits = 7;

/// From this width on, a card shows the portraits beside its title and its
/// runs in two columns.
const _wideCard = 720.0;

/// One stage of the planner: its missions put into runs.
///
/// Closed, it shows who has a mission here; a stage with a single mission
/// is always open, because its one sentence takes no more room.
class ModuleStageCard extends StatelessWidget {
  const ModuleStageCard({
    required this.i18n,
    required this.plan,
    required this.zoneTitle,
    required this.sanityCost,
    required this.level,
    required this.enemyNames,
    required this.accessOf,
    required this.expanded,
    required this.onToggle,
    required this.onOpenStage,
    required this.onOpenOperator,
    super.key,
  });

  final NexusI18n i18n;
  final ModuleStagePlan plan;

  /// The event or chapter; null when nothing names it.
  final String? zoneTitle;

  /// Null for a stage without a cost.
  final int? sanityCost;

  /// The stage's spawns; null while they load and where there are none.
  final LevelIndexEntry? level;
  final Map<String, String> enemyNames;
  final ModuleAccess Function(ModuleStageMission mission) accessOf;
  final bool expanded;

  /// Null leaves the card open without a control (the page shows only it).
  final VoidCallback? onToggle;
  final ValueChanged<String> onOpenStage;
  final ValueChanged<String> onOpenOperator;

  bool get _single => plan.missions.length + plan.unreleased.length == 1;

  bool get _open => expanded || _single || onToggle == null;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      key: ValueKey('module-stage-${plan.stageId}'),
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= _wideCard;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _header(portraits: wide && !_open),
              if (_open)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _blocks(columns: wide ? 2 : 1),
                )
              else if (!wide)
                InkWell(
                  borderRadius: BorderRadius.circular(RdRadii.chip),
                  onTap: onToggle,
                  excludeFromSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(2, 8, 2, 2),
                    child: _portraits(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The runs and the unreleased operators' missions. Each block goes to the
  /// column with the fewest missions so far.
  Widget _blocks({required int columns}) {
    final blocks = <(int, Widget)>[
      for (final (index, run) in plan.runs.indexed)
        (
          run.missions.length,
          _RunBlock(
            i18n: i18n,
            // One run needs no number.
            number: plan.runs.length > 1 ? index + 1 : null,
            run: run,
            check: _check(run),
            enemyNames: enemyNames,
            accessOf: accessOf,
            onOpenOperator: onOpenOperator,
          ),
        ),
      if (plan.unreleased.isNotEmpty)
        (
          plan.unreleased.length,
          _UnreleasedBlock(
            i18n: i18n,
            missions: plan.unreleased,
            accessOf: accessOf,
            onOpenOperator: onOpenOperator,
          ),
        ),
    ];
    final filled = [
      for (var i = 0; i < columns && i < blocks.length; i++) <Widget>[],
    ];
    final heights = List.filled(filled.length, 0);
    for (final (missions, block) in blocks) {
      var shortest = 0;
      for (var i = 1; i < heights.length; i++) {
        if (heights[i] < heights[shortest]) {
          shortest = i;
        }
      }
      filled[shortest].add(block);
      // The heading and the conditions take about the room of one mission.
      heights[shortest] += missions + 1;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final column in filled)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: column,
            ),
          ),
      ],
    );
  }

  ModuleKillCheck? _check(ModuleRun run) {
    final stage = plan.stage;
    final level = this.level;
    return stage == null || level == null
        ? null
        : run.killCheck(level, stageRuneDifficulty(stage));
  }

  Widget _header({required bool portraits}) {
    final toggles = !_single && onToggle != null;
    final stage = plan.stage;
    final code = stage?.code ?? '';
    final subtitle = stage == null
        ? i18n.t('modules.stage.unlisted')
        : [stage.name, if (zoneTitle != null) zoneTitle!].join(' · ');
    final counts = [
      if (plan.missions.isNotEmpty)
        i18n.t('modules.stage.missions', {'count': plan.missions.length}),
      if (plan.runs.length > 1)
        i18n.t('modules.stage.runs', {'count': plan.runs.length}),
      if (plan.unreleased.isNotEmpty)
        i18n.t('modules.stage.unreleased', {'count': plan.unreleased.length}),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stage != null)
            RdChip(
              key: ValueKey('module-stage-open-${plan.stageId}'),
              label: code,
              trailing: const Icon(
                Icons.arrow_forward,
                size: 14,
                color: RdColors.text2,
              ),
              onPressed: () => onOpenStage(plan.stageId),
            ),
          SizedBox(width: stage == null ? 4 : 10),
          Expanded(
            child: Semantics(
              button: toggles,
              expanded: toggles ? _open : null,
              child: InkWell(
                key: toggles
                    ? ValueKey('module-stage-toggle-${plan.stageId}')
                    : null,
                borderRadius: BorderRadius.circular(RdRadii.chip),
                onTap: toggles ? onToggle : null,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: RdColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (sanityCost case final cost?)
                                i18n.t('stages.ap', {'ap': cost}),
                              counts,
                            ].join(' · '),
                            style: RdText.small,
                          ),
                        ],
                      ),
                    ),
                    if (portraits) ...[
                      const SizedBox(width: 12),
                      ExcludeSemantics(child: _portraits()),
                    ],
                    if (toggles) ...[
                      const SizedBox(width: 6),
                      Icon(
                        _open ? Icons.expand_less : Icons.expand_more,
                        size: 22,
                        color: RdColors.text3,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Who has a mission here, for a closed card.
  Widget _portraits() {
    final operators = {
      for (final mission in [...plan.missions, ...plan.unreleased])
        mission.operator.id: mission.operator,
    }.values.toList();
    final shown = operators.length > _closedPortraits + 1
        ? operators.take(_closedPortraits).toList()
        : operators;
    final rest = operators.length - shown.length;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final operator in shown)
          Tooltip(
            message: operator.name,
            child: RdPortrait(
              charId: operator.id,
              name: operator.name,
              size: 34,
              radius: RdRadii.chip,
            ),
          ),
        if (rest > 0) Text('+$rest', style: RdText.small),
      ],
    );
  }
}

class _RunBlock extends StatelessWidget {
  const _RunBlock({
    required this.i18n,
    required this.number,
    required this.run,
    required this.check,
    required this.enemyNames,
    required this.accessOf,
    required this.onOpenOperator,
  });

  final NexusI18n i18n;
  final int? number;
  final ModuleRun run;
  final ModuleKillCheck? check;
  final Map<String, String> enemyNames;
  final ModuleAccess Function(ModuleStageMission mission) accessOf;
  final ValueChanged<String> onOpenOperator;

  @override
  Widget build(BuildContext context) {
    final clears = check?.clears ?? 1;
    final facts = _facts();
    return RdInset(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (number != null || clears > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (number != null)
                    Text(
                      i18n.t('modules.run.title', {'number': number}),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                  if (clears > 1)
                    RdPill(
                      label: i18n.t('modules.run.clears', {'count': clears}),
                      color: RdColors.warningFill,
                      textColor: RdColors.warningText,
                    ),
                ],
              ),
            ),
          for (final mission in run.missions)
            ModuleMissionTile(
              i18n: i18n,
              mission: mission,
              access: accessOf(mission),
              onOpenOperator: onOpenOperator,
            ),
          if (facts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: facts,
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _facts() {
    if (run.missions.length == 1 && run.missions.first.rule.isUnknown) {
      return [
        ModuleFactRow(
          icon: Icons.help_outline,
          text: i18n.t('modules.run.unknown'),
        ),
      ];
    }
    final room = run.room;
    // Next to missions for one named enemy alone, the count of all enemies
    // says nothing.
    final total = run.missions.any(
      (mission) => switch (mission.rule.kills) {
        final target? => target.total > target.named,
        null => false,
      },
    )
        ? check?.total
        : null;
    return [
      ModuleFactRow(icon: Icons.group_outlined, text: _roomText(room)),
      if (room.deployable case final count?)
        ModuleFactRow(
          icon: Icons.group_outlined,
          text: i18n.t('modules.run.deployable', {'count': count}),
        ),
      if (room.firstDeployed case final first?)
        ModuleFactRow(
          icon: Icons.flag_outlined,
          text: i18n.t('modules.run.first', {'name': first.operator.name}),
        ),
      if (room.nobodyFalls)
        ModuleFactRow(
          icon: Icons.shield_outlined,
          text: i18n.t('modules.run.nobodyFalls'),
        ),
      if (total != null)
        ModuleFactRow(
          icon: _killIcon(total.level),
          color: _killColor(total.level),
          text: [
            i18n.t(
              'modules.run.kills',
              {'asked': total.asked, 'fixed': total.fixed},
            ),
            if (check?.uncounted case final count? when count > 0)
              i18n.t('modules.run.uncounted', {'count': count}),
          ].join(' · '),
        ),
      for (final count in check?.named ?? const <ModuleKillCount>[])
        if (count.level != ModuleKillLevel.fine)
          ModuleFactRow(
            icon: _killIcon(count.level),
            color: _killColor(count.level),
            text: i18n.t('modules.run.killsOf', {
              'enemy': _enemies(count.enemyIds),
              'asked': count.asked,
              'fixed': count.fixed,
            }),
          ),
    ];
  }

  String _enemies(Set<String> ids) =>
      {for (final id in ids) enemyNames[id] ?? id}.join(' / ');

  /// "Free slots: 6 · Sniper, Medic only".
  String _roomText(ModuleRunRoom room) {
    if (room.slots == 0) {
      return i18n.t('modules.run.full');
    }
    final separator = i18n.t('modules.run.separator');
    String only(Iterable<String> names) =>
        i18n.t('modules.run.only', {'names': names.join(separator)});
    List<String> professions(Set<String> values) => [
          for (final profession in moduleProfessionOrder)
            if (values.contains(profession)) i18n.profession(profession),
        ];
    return [
      i18n.t('modules.run.slots', {'count': room.slots}),
      if (room.professions case final values?) only(professions(values)),
      if (room.positions case final values?)
        only([for (final value in values) i18n.t('modules.position.$value')]),
      if (room.rarities case final values?)
        only([for (final value in values.toList()..sort()) '$value★']),
      if (room.bannedProfessions.isNotEmpty)
        i18n.t(
          'modules.run.banned',
          {'names': professions(room.bannedProfessions).join(separator)},
        ),
    ].join(' · ');
  }

  static IconData _killIcon(ModuleKillLevel level) => switch (level) {
        ModuleKillLevel.fine => Icons.gps_fixed,
        ModuleKillLevel.tight => Icons.warning_amber_rounded,
        ModuleKillLevel.short => Icons.error_outline,
      };

  static Color _killColor(ModuleKillLevel level) => switch (level) {
        ModuleKillLevel.fine => RdColors.text2,
        ModuleKillLevel.tight => RdColors.warningText,
        ModuleKillLevel.short => RdColors.dangerText,
      };
}

/// The missions of operators and modules the region does not have yet.
class _UnreleasedBlock extends StatelessWidget {
  const _UnreleasedBlock({
    required this.i18n,
    required this.missions,
    required this.accessOf,
    required this.onOpenOperator,
  });

  final NexusI18n i18n;
  final List<ModuleStageMission> missions;
  final ModuleAccess Function(ModuleStageMission mission) accessOf;
  final ValueChanged<String> onOpenOperator;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      padding: const EdgeInsets.all(6),
      color: RdColors.white3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
            child: Text(
              i18n.t('modules.unreleased.title'),
              style: RdText.small,
            ),
          ),
          for (final mission in missions)
            ModuleMissionTile(
              i18n: i18n,
              mission: mission,
              access: accessOf(mission),
              onOpenOperator: onOpenOperator,
            ),
        ],
      ),
    );
  }
}
