import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/branch_rules.dart';
import '../../services/dps/dps_engine.dart';
import '../../services/dps/dps_loadout.dart';
import '../../services/dps/heal_rules.dart';
import '../../services/operator_stats.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operator_detail_view_model.dart' show buildTraits;
import '../operators/operators_common.dart'
    show OpRangeControl, UnreleasedBadge, unreleasedLabel;
import '../shared/operator_picker.dart';
import 'dps_controller.dart';
import 'dps_format.dart';

/// The operators of the comparison, each with its settings behind a tap.
class DpsLoadoutList extends ConsumerStatefulWidget {
  const DpsLoadoutList({super.key});

  @override
  ConsumerState<DpsLoadoutList> createState() => _DpsLoadoutListState();
}

class _DpsLoadoutListState extends ConsumerState<DpsLoadoutList> {
  /// The first tap on "remove all" asks, the second one does it.
  bool _confirmClear = false;

  /// An addition reads each operator's data.
  bool _adding = false;

  /// What the last addition left out.
  List<DpsRefused> _refused = const [];

  Future<void> _add() async {
    final i18n = ref.read(i18nProvider);
    final controller = ref.read(dpsControllerProvider);
    final picked = await showOperatorMultiPicker(
      context,
      title: i18n.t('dps.list.pick'),
      max: controller.freeSlots,
      where: (operator) => dpsMayHave(controller.mode, operator),
    );
    if (picked == null || picked.isEmpty || !mounted) {
      return;
    }
    setState(() {
      _adding = true;
      _refused = const [];
    });
    try {
      _refused = await controller.addOperators(picked);
    } finally {
      if (mounted) {
        setState(() => _adding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final controller = ref.watch(dpsControllerProvider);
    final entries = ref.watch(dpsEntriesProvider);
    final full = controller.freeSlots <= 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: RdHeading(i18n.t('dps.list.title'))),
            Text(
              i18n.t(
                'dps.list.count',
                {
                  'count': entries.length,
                  'max': DpsPageState.maxLoadouts,
                },
              ),
              style: RdText.mono(fontSize: 13, color: RdColors.text3),
            ),
          ],
        ),
        const SizedBox(height: 10),
        RdButton(
          key: const Key('dps-add'),
          label: i18n.t('dps.list.add'),
          icon: Icons.add,
          variant: RdButtonVariant.primary,
          expand: true,
          busy: _adding,
          onPressed: full || _adding ? null : _add,
        ),
        if (full) ...[
          const SizedBox(height: 8),
          Text(
            i18n.t('dps.list.full', {'max': DpsPageState.maxLoadouts}),
            style: RdText.muted,
          ),
        ],
        if (_refused.isNotEmpty) ...[
          const SizedBox(height: 8),
          DpsRefusedNotice(i18n: i18n, refused: _refused),
        ],
        const SizedBox(height: 12),
        if (entries.isEmpty)
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            title: i18n.t('dps.list.empty.title'),
            message: i18n.t('dps.list.empty.message'),
          )
        else ...[
          for (final entry in entries) ...[
            DpsLoadoutCard(
              key: ValueKey('dps-loadout-${entry.loadout.id}'),
              entry: entry,
              open: controller.open == entry.loadout.id,
            ),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: RdButton(
              key: const Key('dps-clear'),
              label: i18n.t(
                _confirmClear ? 'dps.list.clearConfirm' : 'dps.list.clear',
              ),
              height: 40,
              variant: _confirmClear
                  ? RdButtonVariant.danger
                  : RdButtonVariant.ghost,
              onPressed: () {
                if (_confirmClear) {
                  controller.clear();
                }
                setState(() => _confirmClear = !_confirmClear);
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Which operators were not added, a line for each reason.
class DpsRefusedNotice extends StatelessWidget {
  const DpsRefusedNotice({
    required this.i18n,
    required this.refused,
    super.key,
  });

  final NexusI18n i18n;
  final List<DpsRefused> refused;

  @override
  Widget build(BuildContext context) {
    final names = <DpsRefusal, List<String>>{};
    for (final (:name, :reason) in refused) {
      (names[reason] ??= []).add(name);
    }
    return RdNotice(
      tone: RdNoticeTone.warn,
      text: [
        for (final MapEntry(:key, :value) in names.entries)
          i18n.t(
            switch (key) {
              DpsRefusal.noDamage => 'dps.list.refused',
              DpsRefusal.missing => 'dps.list.missing',
              DpsRefusal.unread => 'dps.list.unread',
              DpsRefusal.noRoom => 'dps.list.noRoom',
            },
            {'names': value.join(', '), 'max': DpsPageState.maxLoadouts},
          ),
      ].join('\n'),
    );
  }
}

/// One operator: a line with its build, and the settings when [open].
class DpsLoadoutCard extends ConsumerWidget {
  const DpsLoadoutCard({required this.entry, required this.open, super.key});

  final DpsEntry entry;
  final bool open;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final controller = ref.read(dpsControllerProvider);
    final mode = ref.watch(dpsControllerProvider.select((c) => c.mode));
    final loadout = entry.loadout;
    final detail = entry.detail;
    final name = detail == null
        ? loadout.operatorId
        : dpsOperatorName(detail, entry.copy);
    final source = detail?.unreleasedSource;
    final header = Row(
      children: [
        RdPortrait(
          charId: loadout.operatorId,
          name: name,
          size: 44,
          radius: RdRadii.small,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                  if (source != null) ...[
                    const SizedBox(width: 6),
                    UnreleasedBadge(
                      label: unreleasedLabel(i18n, source),
                      small: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                detail == null
                    ? i18n.t(
                        switch (entry) {
                          DpsEntry(isLoading: true) => 'kit.loading',
                          DpsEntry(isUnread: true) => 'dps.loadout.unread',
                          _ => 'dps.loadout.missing',
                        },
                      )
                    : _summary(i18n, detail),
                maxLines: detail == null ? 3 : 1,
                overflow: TextOverflow.ellipsis,
                style: RdText.small,
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        if (entry.isUnread)
          RdIconButton(
            key: Key('dps-retry-${loadout.id}'),
            icon: Icons.refresh,
            tooltip: i18n.t('kit.retry'),
            filled: false,
            size: 40,
            onPressed: () => ref.invalidate(dpsOperatorOfProvider),
          ),
        if (detail == null)
          RdIconButton(
            key: Key('dps-remove-${loadout.id}'),
            icon: Icons.close,
            tooltip: i18n.t('dps.loadout.remove'),
            filled: false,
            size: 40,
            onPressed: () => controller.remove(loadout.id),
          )
        else
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            size: 20,
            color: RdColors.text2,
          ),
      ],
    );

    return Material(
      color: RdColors.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.card),
        side: BorderSide(
          color: open ? RdColors.accentLine : RdColors.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: detail != null,
            expanded: detail == null ? null : open,
            label: detail == null
                ? null
                : i18n.t('dps.loadout.settings', {'name': name}),
            child: InkWell(
              key: Key('dps-open-${loadout.id}'),
              onTap: detail == null
                  ? null
                  : () => controller.setOpen(open ? null : loadout.id),
              child: Padding(padding: const EdgeInsets.all(10), child: header),
            ),
          ),
          if (detail != null && entry.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Text(
                i18n.t(
                  mode == DpsMode.healing
                      ? 'dps.loadout.noHealing'
                      : 'dps.loadout.noDamage',
                ),
                style: RdText.muted,
              ),
            ),
          if (open && detail != null) ...[
            const Divider(height: 1, thickness: 1, color: RdColors.hairline),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _Settings(i18n: i18n, loadout: loadout, detail: detail),
            ),
          ],
        ],
      ),
    );
  }

  /// `E2 90 · X3 · Pot. 1 · S 7 · M3/M3/M0`.
  String _summary(NexusI18n i18n, OperatorDetail detail) {
    final loadout = entry.loadout;
    final skills = dpsOpenSkills(detail, loadout);
    return [
      dpsBuildText(i18n, detail, loadout),
      if (skills.isNotEmpty)
        [
          for (final skill in skills)
            dpsSkillRank(i18n, loadout.skillLevelOf(skill)),
        ].join('/'),
    ].join(' · ');
  }
}

class _Settings extends ConsumerWidget {
  const _Settings({
    required this.i18n,
    required this.loadout,
    required this.detail,
  });

  final NexusI18n i18n;
  final DpsLoadout loadout;
  final OperatorDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(dpsControllerProvider);
    final owned = dpsOwned(
      ref.watch(accountProfileProvider).valueOrNull,
      detail.id,
    );
    final plan = ref.watch(dpsPlansProvider).valueOrNull?[detail.id];
    void set(DpsLoadout next) => controller.update(next, detail);
    void preset(DpsPreset preset) => set(
          dpsPresetLoadout(
            detail,
            preset,
            id: loadout.id,
            owned: owned,
            plan: plan,
          ).copyWith(
            lines: loadout.lines,
            traitBonus: loadout.traitBonus,
            summons: loadout.summons,
          ),
        );

    final elites = detail.stats.length;
    final levelCap = loadout.elite < detail.eliteCaps.length
        ? detail.eliteCaps[loadout.elite]
        : loadout.level;
    final skillCap =
        dpsSkillLevelCap(loadout.elite).clamp(1, dpsMaxSkillLevel).toInt();
    final common = [
      for (final level in loadout.skillLevels)
        if (level < dpsMaxSkillLevel) level,
    ].fold(
      loadout.skillLevels.isEmpty ? 1 : dpsMaxSkillLevel,
      (least, level) => level < least ? level : least,
    );
    final masterable = [
      for (final skill in dpsOpenSkills(detail, loadout))
        if (detail.skills[skill].levels.length > dpsMaxSkillLevel) skill,
    ];
    final modules = operatorStatModules(detail);
    final usable = [
      for (final module in modules)
        if (operatorModuleUsableAt(module, loadout.elite, loadout.level))
          module,
    ];
    final module = loadout.moduleIn(detail);
    final heals = controller.mode == DpsMode.healing;
    final trait = (heals
            ? dpsHealBranches
            : dpsBranchRules)[detail.facets.subProfessionId]
        ?.traitScale;
    final summons =
        heals ? const <int>[] : dpsAttackingSummons(detail, loadout);
    final hasSkills = detail.skills.any((skill) => skill.levels.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Labelled(
          i18n.t('dps.loadout.preset'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (owned != null)
                RdChip(
                  key: const Key('dps-preset-account'),
                  label: i18n.t('dps.preset.account'),
                  onPressed: () => preset(DpsPreset.account),
                ),
              if (plan != null)
                RdChip(
                  key: const Key('dps-preset-plan'),
                  label: i18n.t('dps.preset.plan'),
                  onPressed: () => preset(DpsPreset.plan),
                ),
              RdChip(
                key: const Key('dps-preset-full'),
                label: i18n.t('dps.preset.full'),
                onPressed: () => preset(DpsPreset.full),
              ),
            ],
          ),
        ),
        if (elites > 1)
          _Labelled(
            i18n.t('dps.elite'),
            RdSegmented<int>(
              semanticLabel: i18n.t('dps.elite'),
              selected: loadout.elite,
              onChanged: (elite) => set(
                // A promotion starts at level 1 in the game, but a build that
                // is compared is hardly ever left there.
                loadout.copyWith(elite: elite, level: detail.eliteCaps[elite]),
              ),
              segments: [
                for (var elite = 0; elite < elites; elite++)
                  RdSegment(
                    elite,
                    '',
                    key: Key('dps-elite-$elite'),
                    semanticLabel: i18n.t('dps.elite.value', {'value': elite}),
                    leading: RdEliteIcon(
                      elite,
                      size: 24,
                      excludeSemantics: true,
                    ),
                  ),
              ],
            ),
          ),
        _Range(
          id: 'level',
          i18n: i18n,
          name: i18n.t('dps.level'),
          value: loadout.level,
          min: 1,
          max: levelCap,
          readout: '${loadout.level}/$levelCap',
          onChanged: (level) => set(loadout.copyWith(level: level)),
        ),
        _Range(
          id: 'trust',
          i18n: i18n,
          name: i18n.t('dps.trust'),
          value: loadout.trust,
          min: 0,
          max: operatorFullTrust,
          readout: '${loadout.trust}%',
          onChanged: (trust) => set(loadout.copyWith(trust: trust)),
        ),
        _Labelled(
          i18n.t('dps.potential'),
          RdSegmented<int>(
            semanticLabel: i18n.t('dps.potential'),
            selected: loadout.potential,
            onChanged: (rank) => set(loadout.copyWith(potential: rank)),
            segments: [
              for (var rank = 1; rank <= operatorMaxPotentialRank; rank++)
                RdSegment(rank, '$rank', key: Key('dps-potential-$rank')),
            ],
          ),
        ),
        if (hasSkills)
          _Range(
            id: 'skill',
            i18n: i18n,
            name: i18n.t('dps.skillLevel'),
            value: common,
            min: 1,
            max: skillCap,
            readout: '$common/$skillCap',
            onChanged: (level) => set(
              loadout.copyWith(
                skillLevels: [for (final _ in detail.skills) level],
              ),
            ),
          ),
        if (loadout.elite >= 2 && common >= dpsMaxSkillLevel)
          for (final skill in masterable)
            _Labelled(
              i18n.t(
                'dps.mastery.of',
                {'skill': dpsSkillName(i18n, detail, skill)},
              ),
              RdSegmented<int>(
                semanticLabel: i18n.t(
                  'dps.mastery.of',
                  {'skill': dpsSkillName(i18n, detail, skill)},
                ),
                selected: loadout.skillLevelOf(skill) - dpsMaxSkillLevel,
                onChanged: (rank) => set(
                  loadout.copyWith(
                    skillLevels: [
                      for (final index in detail.skills.indexed)
                        index.$1 == skill
                            ? dpsMaxSkillLevel + rank
                            : loadout.skillLevelOf(index.$1),
                    ],
                  ),
                ),
                segments: [
                  for (var rank = 0; rank <= dpsMaxMastery; rank++)
                    RdSegment(
                      rank,
                      rank == 0 ? '-' : '$rank',
                      key: Key('dps-mastery-$skill-$rank'),
                      semanticLabel: rank == 0
                          ? i18n.t('rd.plan.masteryNone')
                          : i18n.t('rd.plan.masteryRank', {'rank': rank}),
                      leading: rank == 0
                          ? null
                          : RdMasteryIcon(
                              dpsMaxSkillLevel + rank,
                              size: 20,
                              semanticLabel: '',
                            ),
                    ),
                ],
              ),
            ),
        if (modules.isNotEmpty)
          _Labelled(
            i18n.t('dps.module'),
            usable.isEmpty
                ? Text(i18n.t('dps.module.locked'), style: RdText.muted)
                : RdSelect<String>(
                    key: const Key('dps-module'),
                    label: i18n.t('dps.module'),
                    height: 44,
                    value: module?.uniEquipId ?? '',
                    options: [
                      RdSelectOption('', i18n.t('dps.module.none')),
                      for (final module in usable)
                        RdSelectOption(
                          module.uniEquipId,
                          '${module.typeIcon.toUpperCase()} · '
                          '${module.uniEquipName}',
                        ),
                    ],
                    onChanged: (id) => set(
                      id.isEmpty
                          ? loadout.copyWith(clearModule: true)
                          : loadout.copyWith(moduleId: id, moduleStage: 3),
                    ),
                  ),
          ),
        if (module != null)
          _Labelled(
            i18n.t('dps.module.stage'),
            RdSegmented<int>(
              semanticLabel: i18n.t('dps.module.stage'),
              selected: loadout.moduleStage,
              onChanged: (stage) => set(loadout.copyWith(moduleStage: stage)),
              segments: [
                for (var stage = 1; stage <= module.maxStage; stage++)
                  RdSegment(stage, '$stage', key: Key('dps-stage-$stage')),
              ],
            ),
          ),
        if (trait != null)
          _Labelled(
            i18n.t('dps.trait'),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final item in buildTraits(detail, loadout.elite, i18n))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RichTextContent(
                      segments: item.descriptionSegments,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: RdColors.text2,
                      ),
                    ),
                  ),
                RdSegmented<bool>(
                  semanticLabel: i18n.t('dps.trait'),
                  selected: loadout.traitBonus,
                  onChanged: (on) => set(loadout.copyWith(traitBonus: on)),
                  segments: [
                    RdSegment(
                      true,
                      i18n.t(
                        'dps.trait.on',
                        {'value': formatDpsShort(trait.$1)},
                      ),
                      key: const Key('dps-trait-on'),
                    ),
                    RdSegment(
                      false,
                      i18n.t(
                        'dps.trait.off',
                        {'value': formatDpsShort(trait.$2)},
                      ),
                      key: const Key('dps-trait-off'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        for (final index in summons)
          _Range(
            id: 'summon-$index',
            i18n: i18n,
            name: i18n.t(
              'dps.summon.count',
              {'name': detail.tokens[index].detail.name},
            ),
            value: loadout.summonCount(detail.tokens[index].id),
            min: 1,
            max: dpsMaxSummons,
            readout:
                '${loadout.summonCount(detail.tokens[index].id)}/$dpsMaxSummons',
            onChanged: (count) => set(
              loadout.copyWith(
                summons: {...loadout.summons, detail.tokens[index].id: count},
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: RdButton(
                key: const Key('dps-duplicate'),
                label: i18n.t('dps.loadout.duplicate'),
                icon: Icons.copy_outlined,
                height: 40,
                expand: true,
                onPressed: controller.freeSlots <= 0
                    ? null
                    : () => controller.duplicate(loadout),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: RdButton(
                key: const Key('dps-remove'),
                label: i18n.t('dps.loadout.remove'),
                icon: Icons.delete_outline,
                height: 40,
                expand: true,
                variant: RdButtonVariant.danger,
                onPressed: () => controller.remove(loadout.id),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A setting under its name.
class _Labelled extends StatelessWidget {
  const _Labelled(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: RdText.small,
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _Range extends StatelessWidget {
  const _Range({
    required this.id,
    required this.i18n,
    required this.name,
    required this.value,
    required this.min,
    required this.max,
    required this.readout,
    required this.onChanged,
  });

  final String id;
  final NexusI18n i18n;
  final String name;
  final int value;
  final int min;
  final int max;
  final String readout;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return _Labelled(
      name,
      OpRangeControl(
        key: Key('dps-$id'),
        value: value,
        min: min,
        max: max,
        semanticLabel: name,
        decreaseTooltip: i18n.t('dps.decrease', {'name': name}),
        increaseTooltip: i18n.t('dps.increase', {'name': name}),
        readout: Text(readout, style: RdText.mono(fontSize: 13)),
        onChanged: onChanged,
      ),
    );
  }
}
