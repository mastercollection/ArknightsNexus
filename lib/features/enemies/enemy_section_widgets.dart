import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/enemy_service.dart';
import '../../services/rich_description.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operator_detail_screen.dart' show showOperatorTermSheet;
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'enemy_format.dart';
import 'enemy_immunity.dart';
import 'enemy_widgets.dart';

// The blocks of an enemy's page that the stage page shows too: abilities,
// statuses, linked enemies and the raw skill and talent values. Each takes
// plain data, so the codex feeds them an archive entry and the stage page
// an enemy as the stage has it.

/// The markup families an ability text highlights: battle terms and the
/// archive's own key words (`<@eb.key>`).
const _abilityFamilies = {'ba', 'eb'};

/// An enemy's abilities as the archive lists them: numbered lines under
/// their sub-headings, a mark on those Silence turns off, and battle terms
/// that open their explanation.
class EnemyAbilityList extends StatelessWidget {
  const EnemyAbilityList({
    required this.i18n,
    required this.lines,
    this.terms = const {},
    super.key,
  });

  final NexusI18n i18n;
  final List<EnemyAbilityLine> lines;

  /// Term descriptions by key; a term without one is not tappable.
  final Map<String, String> terms;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) {
      return Text(i18n.t('stages.noAbilities'), style: RdText.muted);
    }
    final rows = <Widget>[];
    // Numbers start again under every sub-heading: a boss lists the
    // abilities of each of its forms.
    var number = 0;
    for (final line in lines) {
      if (line.format == 'TITLE') {
        number = 0;
        rows.add(
          Padding(
            padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 8, bottom: 6),
            child: Semantics(
              header: true,
              child: Text(
                plainEnemyText(line.text),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: RdColors.accentText,
                ),
              ),
            ),
          ),
        );
        continue;
      }
      number++;
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: _AbilityLine(
            i18n: i18n,
            number: number,
            line: line,
            terms: terms,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _AbilityLine extends StatelessWidget {
  const _AbilityLine({
    required this.i18n,
    required this.number,
    required this.line,
    required this.terms,
  });

  final NexusI18n i18n;
  final int number;
  final EnemyAbilityLine line;
  final Map<String, String> terms;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 13, height: 1.5, color: RdColors.text);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          child: Text(
            '$number.',
            style: RdText.mono(fontSize: 12, color: RdColors.text3)
                .copyWith(height: 1.6),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichTextContent(
                segments: parseRichMarkup(
                  line.text,
                  highlightFamilies: _abilityFamilies,
                ),
                style: style,
                onTermTap: (key, label) {
                  final description = terms[key];
                  if (description == null || description.isEmpty) {
                    return;
                  }
                  showOperatorTermSheet(
                    context: context,
                    terms: terms,
                    termKey: key,
                    label: label,
                    i18n: i18n,
                  );
                },
              ),
              if (line.format == 'SILENCE')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: RdPill(
                    label: i18n.t('enemies.ability.silence'),
                    color: RdColors.warningFill,
                    textColor: RdColors.warningText,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The nine statuses, each marked immune or not by the enemy table's
/// flags; one with operators that apply it opens their list.
class EnemyStatusPanel extends StatefulWidget {
  const EnemyStatusPanel({
    required this.i18n,
    required this.immunities,
    this.info = const StageImmunityInfo(),
    super.key,
  });

  final NexusI18n i18n;

  /// The statuses this enemy is immune to.
  final List<String> immunities;
  final StageImmunityInfo info;

  @override
  State<EnemyStatusPanel> createState() => _EnemyStatusPanelState();
}

class _EnemyStatusPanelState extends State<EnemyStatusPanel> {
  /// The status whose operators show.
  String? _open;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final info = widget.info;
    final immune = widget.immunities.toSet();
    final statuses = [
      ...enemyStatuses,
      // A status the fixed nine do not know yet is still an immunity.
      for (final status in widget.immunities)
        if (!enemyStatuses.contains(status) && info.names(i18n, status)) status,
    ];
    final open = _open;
    final operators = open == null ? null : info.operators[open];
    final anyOperators = statuses.any(
      (status) => info.operators[status]?.isNotEmpty ?? false,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final status in statuses)
              _StatusChip(
                label: info.label(i18n, status),
                state: i18n.t(
                  immune.contains(status)
                      ? 'enemies.status.immune'
                      : 'enemies.status.notImmune',
                ),
                immune: immune.contains(status),
                selected: open == status,
                onPressed: (info.operators[status] ?? const []).isEmpty
                    ? null
                    : () => setState(
                          () => _open = open == status ? null : status,
                        ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        // The flags are the table's; what an ability adds in battle is only
        // in its text.
        Text(i18n.t('enemies.status.note'), style: RdText.caption),
        if (anyOperators)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(i18n.t('enemies.status.hint'), style: RdText.caption),
          ),
        if (open != null && operators != null) ...[
          const SizedBox(height: 10),
          Text(
            i18n.t('stages.immune.operators', {
              'tag': info.label(i18n, open),
              'count': operators.length,
            }),
            style: RdText.small,
          ),
          if (immune.contains(open))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                i18n.t('enemies.status.ignored'),
                style: RdText.small.copyWith(color: RdColors.warningText),
              ),
            ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final operator in operators)
                Material(
                  color: RdColors.surface3,
                  borderRadius: BorderRadius.circular(RdRadii.chip),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(RdRadii.chip),
                    onTap: () => context.push('/operators/${operator.id}'),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RdPortrait(
                            charId: operator.id,
                            name: operator.name,
                            size: 28,
                            radius: 6,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              operator.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                color: RdColors.link,
                              ),
                            ),
                          ),
                          // Not in this region yet: the name is the
                          // source region's.
                          if (operator.unreleasedSource case final source?) ...[
                            const SizedBox(width: 6),
                            UnreleasedBadge(
                              key: Key(
                                'enemy-status-unreleased-${operator.id}',
                              ),
                              label: unreleasedLabel(i18n, source),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// One status: amber with a shield when the enemy is immune, plain when it
/// is not.
class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.state,
    required this.immune,
    required this.selected,
    required this.onPressed,
  });

  final String label;

  /// "Immune" or "Not immune".
  final String state;
  final bool immune;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = immune ? RdColors.warningText : RdColors.text2;
    return Semantics(
      button: onPressed != null,
      selected: selected,
      label: '$label: $state',
      excludeSemantics: true,
      child: Material(
        color: selected
            ? RdColors.accentSoft
            : immune
                ? RdColors.warningFill
                : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          side: BorderSide(
            color: selected
                ? RdColors.accentLine
                : immune
                    ? Colors.transparent
                    : RdColors.border,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (immune) ...[
                  const Icon(
                    Icons.shield_outlined,
                    size: 14,
                    color: RdColors.warningText,
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: immune ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? RdColors.accentText : color,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  state,
                  style: TextStyle(
                    fontSize: 11,
                    color: immune ? RdColors.warningText : RdColors.text3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The enemies the archive shows together with one: its summons, its other
/// forms, the enemies it commands.
class EnemyLinkedEnemies extends StatelessWidget {
  const EnemyLinkedEnemies({
    required this.i18n,
    required this.enemies,
    this.onOpen,
    this.sourceOf,
    super.key,
  });

  final NexusI18n i18n;
  final List<EnemyEntry> enemies;

  /// Opens an enemy's page; without it the tiles only name the enemies.
  final ValueChanged<EnemyEntry>? onOpen;

  /// The region an enemy comes from that the selected one does not have yet.
  final String? Function(String enemyId)? sourceOf;

  @override
  Widget build(BuildContext context) {
    final onOpen = this.onOpen;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final enemy in enemies)
          Semantics(
            button: onOpen != null,
            label: [
              onOpen == null
                  ? enemy.name
                  : i18n.t('stages.openReward', {'name': enemy.name}),
              if (sourceOf?.call(enemy.enemyId) case final source?)
                unreleasedLabel(i18n, source),
            ].join(', '),
            excludeSemantics: true,
            child: Material(
              color: RdColors.surface3,
              borderRadius: BorderRadius.circular(RdRadii.inner),
              child: InkWell(
                key: Key('enemy-link-${enemy.enemyId}'),
                borderRadius: BorderRadius.circular(RdRadii.inner),
                onTap: onOpen == null ? null : () => onOpen(enemy),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      EnemyAheadPortrait(
                        source: sourceOf?.call(enemy.enemyId),
                        portrait: EnemyPortrait(
                          enemyId: enemy.enemyId,
                          code: enemy.enemyIndex,
                          size: 36,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              enemy.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: onOpen == null
                                    ? RdColors.text
                                    : RdColors.link,
                              ),
                            ),
                            if (enemy.enemyIndex != null)
                              Text(
                                enemy.enemyIndex!,
                                style: RdText.mono(
                                  fontSize: 11,
                                  color: RdColors.text3,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The skills and talents of an enemy as the tables have them: internal
/// names and values, grouped, and said to be raw.
///
/// With [base] (the stats of the base level, for a reinforced one) the
/// table is completed with what only the base level lists; what the level
/// changes and what is carried over are told apart and explained.
class EnemyParameterTable extends StatelessWidget {
  const EnemyParameterTable({
    required this.i18n,
    required this.stats,
    this.base,
    super.key,
  });

  final NexusI18n i18n;
  final EnemyStats stats;
  final EnemyStats? base;

  /// Whether [stats] (with [base]) has anything for the table.
  static bool hasContent(EnemyStats stats, [EnemyStats? base]) =>
      stats.skills.isNotEmpty ||
      stats.talents.isNotEmpty ||
      stats.sp != null ||
      (base != null && (base.skills.isNotEmpty || base.talents.isNotEmpty));

  @override
  Widget build(BuildContext context) {
    final sp = stats.sp;
    final parameters = EnemyLevelParameters.of(stats, base);
    final talents = groupEnemyValues(parameters.talents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sp != null) ...[
          Text(
            i18n.t('enemies.sp', {
              'type': _spType(sp.type),
              'max': sp.max,
              'initial': sp.initial,
            }),
            style: RdText.mono(fontSize: 12, color: RdColors.text2),
          ),
          const SizedBox(height: 10),
        ],
        if (parameters.skills.isNotEmpty) ...[
          Text(i18n.t('stages.skills'), style: RdText.small),
          const SizedBox(height: 6),
          RdAutoGrid(
            minTileWidth: 250,
            gap: 8,
            children: [
              for (final (index, skill) in parameters.skills.indexed)
                _ValueBlock(
                  key: Key(_skillBlockKey(parameters.skills, index)),
                  title: skill.key,
                  subtitle: _timing(skill),
                  origin: parameters.skillOrigins[index],
                  values: skill.values,
                  origins: parameters.skillValueOrigins[index],
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (talents.isNotEmpty) ...[
          Text(i18n.t('stages.talents'), style: RdText.small),
          const SizedBox(height: 6),
          RdAutoGrid(
            minTileWidth: 250,
            gap: 8,
            children: [
              for (final group in talents)
                _ValueBlock(
                  title: group.name.isEmpty
                      ? i18n.t('enemies.raw.other')
                      : group.name,
                  values: group.values,
                  origins: [
                    for (final index in group.indexes)
                      parameters.talentOrigins[index],
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text(i18n.t('stages.rawValuesNote'), style: RdText.caption),
        if (parameters.hasChanged || parameters.hasInherited)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                if (parameters.hasChanged) i18n.t('enemies.raw.changedNote'),
                if (parameters.hasInherited)
                  i18n.t('enemies.raw.inheritedNote'),
              ].join(' '),
              key: const Key('enemy-raw-level-note'),
              style: RdText.caption,
            ),
          ),
      ],
    );
  }

  String _spType(String type) => switch (type) {
        'INCREASE_WITH_TIME' => i18n.skillRecovery('auto_recovery'),
        'INCREASE_WHEN_ATTACK' => i18n.skillRecovery('attack_recovery'),
        'INCREASE_WHEN_TAKEN_DAMAGE' => i18n.skillRecovery('defense_recovery'),
        _ => type,
      };

  String _timing(EnemySkill skill) => [
        i18n.t('stages.skill.cooldown', {
          'value': formatStageWhole(skill.cooldown),
        }),
        if (skill.initCooldown != skill.cooldown)
          i18n.t('stages.skill.first', {
            'value': formatStageWhole(skill.initCooldown),
          }),
        if (skill.spCost > 0)
          i18n.t('stages.skill.sp', {'value': skill.spCost}),
      ].join(' · ');
}

/// `enemy-skill-<name>` for the block of a skill; a row may name two
/// skills alike, and the later ones add which they are (`#2`).
String _skillBlockKey(List<EnemySkill> skills, int index) {
  final key = skills[index].key;
  final earlier = skills.take(index).where((skill) => skill.key == key).length;
  return earlier == 0 ? 'enemy-skill-$key' : 'enemy-skill-$key#${earlier + 1}';
}

/// A raw value up to this many characters shares the line with its key; a
/// longer one (a list of enemy ids, a route) gets the lines under it.
const _inlineValueLength = 16;

/// One skill or one group of talent values: its internal name over
/// `key value` rows. A value a reinforced level changes is lit, one carried
/// over from the base level is dimmed.
class _ValueBlock extends StatelessWidget {
  const _ValueBlock({
    required this.title,
    required this.values,
    required this.origins,
    this.subtitle,
    this.origin = EnemyValueOrigin.same,
    super.key,
  });

  final String title;
  final String? subtitle;
  final List<EnemyValue> values;

  /// Of the block as a whole (a skill's timing).
  final EnemyValueOrigin origin;

  /// Of each of [values], in their order.
  final List<EnemyValueOrigin> origins;

  @override
  Widget build(BuildContext context) {
    final inherited = origin == EnemyValueOrigin.inherited;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: RdColors.white3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: RdText.mono(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: inherited ? RdColors.text3 : RdColors.text,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: origin == EnemyValueOrigin.changed
                  ? RdText.small.copyWith(color: RdColors.warningText)
                  : RdText.small,
            ),
          ],
          for (final (index, value) in values.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: _ValueRow(
                name: value.key,
                text: formatEnemyValue(value),
                color: switch (origins[index]) {
                  EnemyValueOrigin.same => RdColors.text,
                  EnemyValueOrigin.changed => RdColors.warningText,
                  EnemyValueOrigin.inherited => RdColors.text3,
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A key and its value: side by side, the value at the end of the line, or
/// a long value on lines of its own under the key. Either way the value
/// wraps inside the block.
class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.name,
    required this.text,
    required this.color,
  });

  final String name;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final key = Text(
      name,
      style: RdText.mono(fontSize: 12, color: RdColors.text3),
    );
    final style = RdText.mono(fontSize: 12, color: color);
    if (text.length > _inlineValueLength) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          key,
          const SizedBox(height: 2),
          // A list (`enemy_a|enemy_b`) may break after each separator.
          Text(text.replaceAll('|', '|\u200B'), style: style),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: key),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
            child: Text(text, textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}
