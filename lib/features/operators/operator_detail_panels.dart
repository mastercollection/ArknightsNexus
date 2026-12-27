import 'package:flutter/material.dart';

import '../../domain/operator.dart';
import '../../domain/rich_text_segment.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_stats.dart';
import '../../services/rich_description.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'operator_detail_view_model.dart';
import 'operator_detail_widgets.dart';
import 'operator_module_section.dart';
import 'operator_skill_table.dart';
import 'operators_common.dart';

/// Section panels of the operator detail (one per tab).

String _eliteLabel(NexusI18n i18n, int elite) =>
    '${i18n.t('operatorDetail.labels.elite')} $elite';

/// Elite segment: the elite image alone (it already names the phase), read
/// out as `정예화 N`; `E{n}` text when there is no image.
RdSegment<int> _eliteSegment(NexusI18n i18n, int elite) {
  if (rdEliteAsset(elite) == null) return RdSegment(elite, 'E$elite');
  return RdSegment(
    elite,
    '',
    leading: RdEliteIcon(elite, size: 20, excludeSemantics: true),
    semanticLabel: _eliteLabel(i18n, elite),
  );
}

// ---------------------------------------------------------------------------
// Stats
// ---------------------------------------------------------------------------

/// Elite segmented control, level slider with steppers and the stat cards
/// (`operatorStatsAt` interpolation between the phase's min and max). With
/// [onBonusChanged] the panel also offers the trust, potential and module
/// bonuses and adds the chosen ones to the numbers.
class OperatorStatsPanel extends StatelessWidget {
  const OperatorStatsPanel({
    required this.operator,
    required this.i18n,
    required this.elite,
    required this.level,
    required this.onEliteChanged,
    required this.onLevelChanged,
    required this.compact,
    this.bonus = const StatBonusSelection(),
    this.onBonusChanged,
    super.key,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final int elite;
  final int level;
  final ValueChanged<int> onEliteChanged;
  final ValueChanged<int> onLevelChanged;
  final bool compact;

  /// The bonuses added to the numbers.
  final StatBonusSelection bonus;

  /// Null leaves the bonus controls out (a summon has no trust, potential or
  /// module of its own).
  final ValueChanged<StatBonusSelection>? onBonusChanged;

  @override
  Widget build(BuildContext context) {
    final maxLevel =
        elite < operator.eliteCaps.length ? operator.eliteCaps[elite] : 1;
    final cards = buildStatCards(operator, elite, level, i18n, bonus: bonus);
    const fieldLabel = TextStyle(fontSize: 13, color: RdColors.secondary);

    final eliteField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(i18n.t('operatorDetail.labels.elite'), style: fieldLabel),
        RdSegmented<int>(
          key: const ValueKey('stats-elite'),
          semanticLabel: i18n.t('operatorDetail.labels.elite'),
          height: compact ? 44 : 40,
          selected: elite,
          segments: [
            for (var i = 0; i < operator.eliteCaps.length; i++)
              _eliteSegment(i18n, i),
          ],
          onChanged: onEliteChanged,
        ),
      ],
    );
    final levelField = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(i18n.t('operatorDetail.labels.level'), style: fieldLabel),
        SizedBox(
          height: 48,
          child: OpRangeControl(
            key: const ValueKey('stats-level'),
            value: level,
            min: 1,
            max: maxLevel,
            onChanged: onLevelChanged,
            buttonSize: compact ? 44 : 40,
            semanticLabel: i18n.t('operatorDetail.labels.level'),
            decreaseTooltip: i18n.t('rd.operators.detail.levelDown'),
            increaseTooltip: i18n.t('rd.operators.detail.levelUp'),
            readout: Text.rich(
              TextSpan(
                text: '$level',
                children: [
                  TextSpan(
                    text: '/$maxLevel',
                    style: const TextStyle(color: RdColors.text3),
                  ),
                ],
              ),
              style: RdText.mono(),
            ),
          ),
        ),
      ],
    );
    final onBonusChanged = this.onBonusChanged;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // `flex: 1 1 220px` wrap: side by side when both fit.
            if (constraints.maxWidth >= 220 * 2 + 14) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  Expanded(child: eliteField),
                  Expanded(child: levelField),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [eliteField, levelField],
            );
          },
        ),
        RdAutoGrid(
          minTileWidth: compact ? 120 : 140,
          gap: 10,
          children: [
            for (final card in cards)
              Container(
                key: ValueKey('stat-${card.key}'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: opPanelFill,
                  borderRadius: BorderRadius.circular(RdRadii.card),
                  border: Border.all(
                    color: card.delta == null
                        ? RdColors.white8
                        : RdColors.accentLine,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text(
                      card.key == attackSpeedStatKey
                          ? i18n.t('rd.operators.detail2.stats.attackSpeed')
                          : i18n.statLabel(card.key),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: RdColors.secondary2,
                      ),
                    ),
                    // The delta drops under a value it does not fit next to.
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(card.value, style: RdText.mono(fontSize: 21)),
                        if (card.delta != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              card.delta!,
                              key: ValueKey('stat-${card.key}-delta'),
                              style: RdText.mono(
                                fontSize: 12,
                                color: RdColors.accentText,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        if (onBonusChanged != null)
          _StatBonusControls(
            operator: operator,
            i18n: i18n,
            elite: elite,
            level: level,
            compact: compact,
            bonus: bonus,
            onChanged: onBonusChanged,
          ),
      ],
    );
  }
}

/// The bonuses the stat cards can include: full trust, the potential ranks
/// and one module stage. Each row says what it adds; a module the chosen
/// level cannot equip yet says so and adds nothing.
class _StatBonusControls extends StatelessWidget {
  const _StatBonusControls({
    required this.operator,
    required this.i18n,
    required this.elite,
    required this.level,
    required this.compact,
    required this.bonus,
    required this.onChanged,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final int elite;
  final int level;
  final bool compact;
  final StatBonusSelection bonus;
  final ValueChanged<StatBonusSelection> onChanged;

  String _t(String key, [Map<String, Object?> params = const {}]) =>
      i18n.t('rd.operators.detail2.bonus.$key', params);

  /// What a source adds, or that it changes no stat.
  Widget _added(OperatorStatBonus added, {required Key key}) {
    final pieces = describeStatBonus(
      added,
      i18n,
      attackSpeedLabel: i18n.t('rd.operators.detail2.stats.attackSpeed'),
    );
    return Text(
      pieces.isEmpty ? _t('noStatChange') : pieces.join(' · '),
      key: key,
      style: TextStyle(
        fontSize: 13,
        height: 1.4,
        color: pieces.isEmpty ? RdColors.text3 : RdColors.accentText,
      ),
    );
  }

  Widget _row(String label, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: RdColors.secondary),
        ),
        ...children,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final trust = operatorTrustBonus(operator, operatorFullTrust);
    final modules = operatorStatModules(operator);
    OperatorModule? module;
    for (final entry in modules) {
      if (entry.uniEquipId == bonus.moduleId) {
        module = entry;
      }
    }
    final usable =
        module == null || operatorModuleUsableAt(module, elite, level);
    final stages = [
      for (final phase in module?.battlePhases ?? const [])
        if (phase.attributeBlackboard.isNotEmpty) phase.equipLevel,
    ];
    final stage = stages.contains(bonus.moduleStage)
        ? bonus.moduleStage
        : (stages.isEmpty ? 1 : stages.first);
    final height = compact ? 44.0 : 40.0;

    final rows = [
      if (!trust.isEmpty)
        _row(_t('trust'), [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RdChip(
                key: const ValueKey('stats-bonus-trust'),
                label: _t('trustFull'),
                selected: bonus.trust,
                height: height,
                onPressed: () => onChanged(bonus.withTrust(!bonus.trust)),
              ),
              _added(trust, key: const ValueKey('stats-bonus-trust-added')),
            ],
          ),
        ]),
      if (operator.potentials.isNotEmpty)
        _row(_t('potential'), [
          RdSegmented<int>(
            key: const ValueKey('stats-bonus-potential'),
            semanticLabel: _t('potential'),
            height: height,
            selected: bonus.potentialRank,
            segments: [
              for (var rank = 1; rank <= operatorMaxPotentialRank; rank++)
                RdSegment(rank, '$rank'),
            ],
            onChanged: (rank) => onChanged(bonus.withPotentialRank(rank)),
          ),
          if (bonus.potentialRank > 1)
            _added(
              operatorPotentialBonus(operator, bonus.potentialRank),
              key: const ValueKey('stats-bonus-potential-added'),
            ),
        ]),
      if (modules.isNotEmpty)
        _row(_t('module'), [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RdChip(
                key: const ValueKey('stats-bonus-module-none'),
                label: _t('moduleNone'),
                selected: module == null,
                height: height,
                onPressed: () => onChanged(bonus.withModule(null)),
              ),
              for (final entry in modules)
                RdChip(
                  key: ValueKey('stats-bonus-module-${entry.uniEquipId}'),
                  label: entry.typeIcon.toUpperCase(),
                  selected: entry.uniEquipId == module?.uniEquipId,
                  height: height,
                  trailing: switch (entry.unreleasedSource) {
                    null => null,
                    final source => UnreleasedBadge(
                        label: source.toUpperCase(),
                        small: true,
                      ),
                  },
                  onPressed: () => onChanged(
                    bonus.withModule(
                      entry.uniEquipId,
                      // A new pick starts at the last stage, the one a
                      // finished module has.
                      stage: entry.uniEquipId == module?.uniEquipId
                          ? null
                          : entry.battlePhases.last.equipLevel,
                    ),
                  ),
                ),
            ],
          ),
          if (module != null) ...[
            if (stages.length > 1) ...[
              // The stage's name once, numbers in the segments: three
              // "Module Stage n" labels do not fit a phone.
              Text(
                i18n.t('operatorDetail.labels.moduleStage'),
                style: const TextStyle(fontSize: 12, color: RdColors.text3),
              ),
              RdSegmented<int>(
                key: const ValueKey('stats-bonus-module-stage'),
                semanticLabel: i18n.t('operatorDetail.labels.moduleStage'),
                height: height,
                selected: stage,
                segments: [
                  for (final entry in stages) RdSegment(entry, '$entry'),
                ],
                onChanged: (value) => onChanged(
                  bonus.withModule(module!.uniEquipId, stage: value),
                ),
              ),
            ],
            if (usable)
              _added(
                operatorModuleBonus(operator, module.uniEquipId, stage),
                key: const ValueKey('stats-bonus-module-added'),
              )
            else
              Text(
                _t('moduleLocked', {
                  'elite': elitePhaseFromCode(module.unlockEvolvePhase) ?? 0,
                  'level': module.unlockLevel,
                }),
                key: const ValueKey('stats-bonus-module-locked'),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: RdColors.warningText,
                ),
              ),
          ],
        ]),
    ];
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return RdInset.section(
      key: const ValueKey('stats-bonus'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          RdHeading(_t('title'), color: RdColors.heading),
          ...rows,
          Text(
            _t('note'),
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: RdColors.text3,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Abilities
// ---------------------------------------------------------------------------

/// Elite tab, attack range, traits and talents of the selected phase.
///
/// A summon's panel ([OperatorToken]) follows the elite picked for its
/// stats instead of having its own tab ([showEliteTabs] false), and leaves
/// its description out of the traits ([archetypeTrait] false): its header
/// already shows it.
class OperatorAbilitiesPanel extends StatelessWidget {
  const OperatorAbilitiesPanel({
    required this.operator,
    required this.i18n,
    required this.eliteTab,
    required this.onEliteTabChanged,
    required this.onTermTap,
    required this.compact,
    this.showEliteTabs = true,
    this.archetypeTrait = true,
    super.key,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final int eliteTab;
  final ValueChanged<int> onEliteTabChanged;
  final TermTapCallback onTermTap;
  final bool compact;
  final bool showEliteTabs;
  final bool archetypeTrait;

  /// Whether the panel shows anything for [operator] at [elite] when built
  /// with [archetypeTrait] (a range, a trait or a talent).
  static bool hasContent(
    OperatorDetail operator,
    int elite,
    NexusI18n i18n, {
    bool archetypeTrait = true,
  }) {
    return (elite < operator.stats.length &&
            operator.stats[elite].range != null) ||
        operator.talents.isNotEmpty ||
        buildTraits(
          operator,
          elite,
          i18n,
          archetypeFallback: archetypeTrait,
        ).isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final range = buildRangeMatrix(
      eliteTab < operator.stats.length ? operator.stats[eliteTab].range : null,
    );
    final traits = buildTraits(
      operator,
      eliteTab,
      i18n,
      archetypeFallback: archetypeTrait,
    );
    final talents = buildTalents(operator, eliteTab, i18n);
    final cell = compact ? 26.0 : 28.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (showEliteTabs && operator.eliteCaps.isNotEmpty)
          RdSegmented<int>(
            key: const ValueKey('abilities-elite'),
            semanticLabel: i18n.t('operatorDetail.labels.elite'),
            height: compact ? 44 : 40,
            selected: eliteTab,
            segments: [
              for (var i = 0; i < operator.eliteCaps.length; i++)
                _eliteSegment(i18n, i),
            ],
            onChanged: onEliteTabChanged,
          ),
        if (range != null)
          RdInset.section(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                DetailHeaderWrap(
                  children: [
                    RdHeading(
                      i18n.t('operatorDetail.labels.attackRange'),
                      color: RdColors.heading,
                    ),
                    DetailChip(
                      children: [
                        if (rdEliteAsset(eliteTab) != null)
                          RdEliteIcon(eliteTab)
                        else
                          Text(
                            i18n.t(
                              'operatorDetail.labels.eliteShort',
                              {'elite': eliteTab},
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                RangeGrid(range, cell: cell),
              ],
            ),
          ),
        if (traits.isNotEmpty || archetypeTrait)
          RdHeading(
            i18n.t('operatorDetail.labels.trait'),
            color: RdColors.heading,
          ),
        for (final trait in traits)
          RdInset.section(
            key: ValueKey('trait-${trait.key}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                DetailHeaderWrap(
                  children: [
                    Text(
                      i18n.t('operatorDetail.labels.trait'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                    ConditionChip(
                      elite: trait.conditionElite,
                      level: trait.conditionLevel,
                      label: trait.conditionLabel,
                    ),
                    if (trait.potentialLabel != null)
                      DetailChip.text(trait.potentialLabel!),
                  ],
                ),
                RichTextContent(
                  segments: trait.descriptionSegments,
                  style: detailBodyStyle,
                  onTermTap: onTermTap,
                ),
              ],
            ),
          ),
        if (operator.talents.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: RdHeading(
              i18n.t('operatorDetail.labels.talent'),
              color: RdColors.heading,
            ),
          ),
          if (talents.isNotEmpty)
            for (final talent in talents)
              _TalentCardView(
                talent: talent,
                onTermTap: onTermTap,
                rangeCell: cell,
              )
          else
            Text(
              i18n.t('operatorDetail.states.noTalentForCurrentStage'),
              style: const TextStyle(fontSize: 14, color: RdColors.muted),
            ),
        ],
      ],
    );
  }
}

class _TalentCardView extends StatelessWidget {
  const _TalentCardView({
    required this.talent,
    required this.onTermTap,
    required this.rangeCell,
  });

  final TalentCard talent;
  final TermTapCallback onTermTap;
  final double rangeCell;

  @override
  Widget build(BuildContext context) {
    return RdInset.section(
      key: ValueKey('talent-${talent.key}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          DetailHeaderWrap(
            children: [
              Text(
                talent.name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: RdColors.text,
                ),
              ),
              ConditionChip(
                elite: talent.conditionElite,
                level: talent.conditionLevel,
                label: talent.conditionLabel,
              ),
              if (talent.basePotentialLabel != null)
                DetailChip.text(talent.basePotentialLabel!),
            ],
          ),
          RichTextContent(
            segments: talent.baseDescriptionSegments,
            style: detailBodyStyle,
            onTermTap: onTermTap,
          ),
          if (talent.potentialVariants.any((variant) => variant.hasFallback))
            PotentialVariantList(
              variants: talent.potentialVariants,
              rangeCell: rangeCell,
              onTermTap: onTermTap,
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Potentials
// ---------------------------------------------------------------------------

class OperatorPotentialsPanel extends StatelessWidget {
  const OperatorPotentialsPanel({required this.potentials, super.key});

  final List<PotentialItem> potentials;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final potential in potentials)
          Container(
            key: ValueKey('potential-${potential.key}'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: RdColors.white3,
              borderRadius: BorderRadius.circular(RdRadii.card),
            ),
            child: Row(
              spacing: 12,
              children: [
                Image.asset(
                  potential.iconAsset,
                  width: 32,
                  height: 32,
                  fit: BoxFit.contain,
                  semanticLabel: potential.rankLabel,
                ),
                Text(
                  potential.rankLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
                Expanded(
                  child: Text(
                    potential.description,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: RdColors.body,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Modules
// ---------------------------------------------------------------------------

/// Thin wrapper so the module section restarts with each operator.
class OperatorModulesPanel extends StatelessWidget {
  const OperatorModulesPanel({
    required this.operator,
    required this.i18n,
    required this.typeIcons,
    required this.equipIcons,
    required this.onTermTap,
    required this.compact,
    this.stageCodes = const {},
    this.onStageTap,
    this.onMissionsTap,
    super.key,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final Map<String, ImageProvider> typeIcons;
  final Map<String, ImageProvider> equipIcons;
  final TermTapCallback onTermTap;
  final bool compact;

  /// See [OperatorModuleSection.stageCodes].
  final Map<String, String> stageCodes;

  /// See [OperatorModuleSection.onStageTap].
  final ValueChanged<String>? onStageTap;

  /// See [OperatorModuleSection.onMissionsTap].
  final VoidCallback? onMissionsTap;

  @override
  Widget build(BuildContext context) {
    return OperatorModuleSection(
      key: ValueKey('modules-${operator.id}'),
      modules: operator.modules,
      i18n: i18n,
      typeIcons: typeIcons,
      equipIcons: equipIcons,
      onTermTap: onTermTap,
      compact: compact,
      stageCodes: stageCodes,
      onStageTap: onStageTap,
      onMissionsTap: onMissionsTap,
    );
  }
}

// ---------------------------------------------------------------------------
// Skills
// ---------------------------------------------------------------------------

/// Skill picker, the selected skill's summary at the display level, the
/// level slider and the level comparison (range + table).
class OperatorSkillsPanel extends StatelessWidget {
  const OperatorSkillsPanel({
    required this.operator,
    required this.i18n,
    required this.selectedSkill,
    required this.selectedLevel,
    required this.skillIcons,
    required this.onSkillSelected,
    required this.onLevelChanged,
    required this.onTermTap,
    required this.compact,
    this.unlockBadges = false,
    this.normalRangeElite,
    super.key,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;
  final OperatorSkill? selectedSkill;
  final int selectedLevel;
  final Map<String, ImageProvider> skillIcons;
  final ValueChanged<String> onSkillSelected;
  final ValueChanged<int> onLevelChanged;
  final TermTapCallback onTermTap;
  final bool compact;

  /// Marks each skill button with the elite that unlocks the skill, for
  /// skills told apart by that alone (a summon's skills per elite phase,
  /// often with one name and icon).
  final bool unlockBadges;

  /// The elite whose attack range a skill's range is compared with. Null
  /// takes the last elite that has a range: the one a raised operator has.
  final int? normalRangeElite;

  String _masteryLabel(int rank) =>
      i18n.t('rd.operators.detail.mastery', {'value': rank});

  @override
  Widget build(BuildContext context) {
    final skill = selectedSkill;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            spacing: 10,
            children: [
              for (final entry in operator.skills)
                _SkillButton(
                  skill: entry,
                  icon: skillIcons[entry.id],
                  unlockElite: unlockBadges ? entry.unlockElite : null,
                  selected: entry.id == skill?.id,
                  onTap: () => onSkillSelected(entry.id),
                ),
            ],
          ),
        ),
        if (skill != null) ..._skillDetail(skill),
      ],
    );
  }

  /// Mastery icon for levels 8-10, else the level text.
  Widget _levelChip(int level, {required bool selectedText}) {
    final asset = rdMasteryAsset(level);
    return DetailChip(
      children: [
        if (asset != null)
          RdMasteryIcon(level, semanticLabel: _masteryLabel(level - 7))
        else
          Text(
            selectedText
                ? i18n.t('operatorDetail.labels.selectedLevel', {
                    'level': level,
                  })
                : 'Lv.$level',
          ),
      ],
    );
  }

  List<Widget> _skillDetail(OperatorSkill skill) {
    OperatorSkillLevel? levelInfo;
    for (final entry in skill.levels) {
      if (entry.level == selectedLevel) {
        levelInfo = entry;
        break;
      }
    }
    levelInfo ??= skill.levels.isEmpty ? null : skill.levels.first;
    final description = levelInfo == null
        ? const <RichTextSegment>[]
        : parseRichDescription(
            levelInfo.description,
            skillLevelBlackboard(levelInfo),
          );
    final skillRange = levelInfo?.range;
    final normal = normalRangeFor(operator, elite: normalRangeElite);
    final range = buildRangeDiffMatrix(normal?.$2, skillRange);
    final rows = buildSkillComparisonRows(skill, i18n);
    final maxLevel = skill.levels.isEmpty ? 1 : skill.levels.length;
    final shownLevel = levelInfo?.level ?? selectedLevel;

    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          DetailHeaderWrap(
            children: [
              Text(
                skill.name,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: RdColors.text,
                ),
              ),
              DetailChip(
                caution: true,
                children: [
                  Text(i18n.t('operatorDetail.labels.unlockCondition')),
                  if (rdEliteAsset(skill.unlockElite) != null)
                    RdEliteIcon(skill.unlockElite, size: 18),
                  Text(
                    i18n.t(
                      'operatorDetail.labels.conditionLevel',
                      {'level': skill.unlockLevel},
                    ),
                  ),
                ],
              ),
              if (levelInfo != null)
                _levelChip(levelInfo.level, selectedText: true),
            ],
          ),
          RichTextContent(
            segments: description,
            style: const TextStyle(
              fontSize: 14,
              height: 1.75,
              color: RdColors.text2,
            ),
            onTermTap: onTermTap,
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              DetailChip.text(i18n.skillRecovery(skill.recoveryType)),
              DetailChip.text(i18n.skillActivation(skill.activationType)),
            ],
          ),
        ],
      ),
      // A skill with one level (summon skills often) has nothing to pick.
      if (maxLevel > 1)
        RdInset.section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              RdHeading(
                i18n.t('operatorDetail.labels.displayLevel'),
                color: RdColors.heading,
              ),
              OpRangeControl(
                key: const ValueKey('skill-level'),
                value: selectedLevel,
                min: 1,
                max: maxLevel,
                onChanged: onLevelChanged,
                buttonSize: compact ? 44 : 40,
                semanticLabel: i18n.t('rd.operators.detail.skillLevel'),
                decreaseTooltip: i18n.t('rd.operators.detail.skillLevelDown'),
                increaseTooltip: i18n.t('rd.operators.detail.skillLevelUp'),
                readout: rdMasteryAsset(shownLevel) != null
                    ? RdMasteryIcon(
                        shownLevel,
                        size: 26,
                        semanticLabel: _masteryLabel(shownLevel - 7),
                      )
                    : Text('Lv.$shownLevel', style: RdText.mono()),
              ),
            ],
          ),
        ),
      RdInset.section(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            RdHeading(
              i18n.t('operatorDetail.labels.levelComparison'),
              color: RdColors.heading,
            ),
            if (range != null)
              RdInset(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    DetailHeaderWrap(
                      children: [
                        RdHeading(
                          i18n.t('operatorDetail.labels.skillRange'),
                          fontSize: 14,
                          color: RdColors.heading,
                        ),
                        if (levelInfo != null)
                          _levelChip(levelInfo.level, selectedText: false),
                      ],
                    ),
                    if (normal == null)
                      RangeGrid(range, cell: compact ? 26 : 28)
                    else
                      _SkillRangeComparison(
                        normalElite: normal.$1,
                        normal: buildRangeMatrix(normal.$2)!,
                        skill: range,
                        same: sameRangeCells(normal.$2, skillRange!),
                        i18n: i18n,
                        cell: compact ? 22 : 26,
                      ),
                  ],
                ),
              ),
            OperatorSkillTable(
              key: ValueKey('skill-table-${skill.id}'),
              skill: skill,
              rows: rows,
              selectedLevel: selectedLevel,
              itemLabel: i18n.t('operatorDetail.labels.item'),
              internalLabel: i18n.t('rd.operators.skill.internal'),
              compact: compact,
              masteryLabel: _masteryLabel,
            ),
          ],
        ),
      ),
    ];
  }
}

/// The operator's own attack range next to a skill's range, on which the
/// cells the skill adds and the ones it leaves out are marked. Ranges with
/// the same cells are drawn once, with a line saying so.
class _SkillRangeComparison extends StatelessWidget {
  const _SkillRangeComparison({
    required this.normalElite,
    required this.normal,
    required this.skill,
    required this.same,
    required this.i18n,
    required this.cell,
  });

  final int normalElite;
  final RangeMatrix normal;
  final RangeMatrix skill;
  final bool same;
  final NexusI18n i18n;
  final double cell;

  String _t(String key, [Map<String, Object?> params = const {}]) =>
      i18n.t('rd.operators.detail2.range.$key', params);

  Widget _labelled(Widget label, Widget grid) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [label, grid],
    );
  }

  Widget _legend(RangeCellChange change, String label, {required Key key}) {
    return Row(
      key: key,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        ExcludeSemantics(
          child: RangeCellBox(
            RangeMatrixCell(
              isActive: change == RangeCellChange.added,
              isOrigin: false,
              change: change,
            ),
            size: 18,
          ),
        ),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: RdColors.text2),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const caption = TextStyle(fontSize: 12, color: RdColors.secondary2);
    final added = skill.addedCount;
    final removed = skill.removedCount;
    if (same) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          KeyedSubtree(
            key: const ValueKey('skill-range-skill'),
            child: RangeGrid(skill, cell: cell, shrinkWrap: true),
          ),
          Text(
            _t('same'),
            key: const ValueKey('skill-range-same'),
            style: const TextStyle(fontSize: 12, color: RdColors.text3),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        // Side by side while both fit, else the skill range goes under.
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _labelled(
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Text(_t('normal'), style: caption),
                  if (rdEliteAsset(normalElite) != null)
                    RdEliteIcon(normalElite, size: 16)
                  else
                    Text(
                      i18n.t(
                        'operatorDetail.labels.eliteShort',
                        {'elite': normalElite},
                      ),
                      style: caption,
                    ),
                ],
              ),
              KeyedSubtree(
                key: const ValueKey('skill-range-normal'),
                child: RangeGrid(normal, cell: cell, shrinkWrap: true),
              ),
            ),
            _labelled(
              Text(i18n.t('operatorDetail.labels.skillRange'), style: caption),
              KeyedSubtree(
                key: const ValueKey('skill-range-skill'),
                child: RangeGrid(skill, cell: cell, shrinkWrap: true),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            if (added > 0)
              _legend(
                RangeCellChange.added,
                _t('added', {'count': added}),
                key: const ValueKey('skill-range-added'),
              ),
            if (removed > 0)
              _legend(
                RangeCellChange.removed,
                _t('removed', {'count': removed}),
                key: const ValueKey('skill-range-removed'),
              ),
          ],
        ),
      ],
    );
  }
}

class _SkillButton extends StatelessWidget {
  const _SkillButton({
    required this.skill,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.unlockElite,
  });

  final OperatorSkill skill;
  final ImageProvider? icon;
  final bool selected;
  final VoidCallback onTap;

  /// Elite icon in the corner; see [OperatorSkillsPanel.unlockBadges].
  final int? unlockElite;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: skill.name,
      waitDuration: const Duration(milliseconds: 400),
      child: DetailToggle(
        key: ValueKey('skill-${skill.id}'),
        selected: selected,
        radius: RdRadii.control,
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(6),
        semanticLabel: skill.name,
        onTap: onTap,
        child: unlockElite == null
            ? _face(iconSize: 52, maxLines: 3)
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 2,
                children: [
                  Flexible(child: _face(iconSize: 40, maxLines: 2)),
                  RdEliteIcon(unlockElite!, size: 16, excludeSemantics: true),
                ],
              ),
      ),
    );
  }

  Widget _face({required double iconSize, required int maxLines}) {
    return icon != null
        ? Image(
            image: icon!,
            width: iconSize,
            height: iconSize,
            fit: BoxFit.contain,
            semanticLabel: skill.name,
          )
        : Text(
            skill.name,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: RdColors.text,
            ),
          );
  }
}
