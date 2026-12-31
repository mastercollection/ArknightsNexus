import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/packs/crisis.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/hologram_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemies_tool.dart';
import '../enemies/enemy_format.dart';
import '../enemies/enemy_widgets.dart';
import '../events/events_widgets.dart';
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../tools/tool_registry.dart';
import 'crisis_providers.dart';
import 'crisis_widgets.dart';

/// The score of the active contracts against the medals and the maximum.
class CrisisScoreCard extends ConsumerWidget {
  const CrisisScoreCard({
    required this.season,
    required this.stage,
    required this.active,
    required this.onReset,
    super.key,
  });

  final HologramSeason season;
  final HologramStage stage;
  final List<HologramContract> active;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final score = hologramScore(active);
    final most = maxHologramScore(stage);
    // Another choice among the mandatory contracts gives no point.
    final isInitial = listEquals(active, activeContracts(stage, const []));
    return RdCard.tile(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(i18n.t('crisis.score'), style: RdText.muted),
                        const SizedBox(width: 8),
                        Text(
                          '$score',
                          key: const Key('crisis-score'),
                          style: RdText.mono(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          ' / $most',
                          style: RdText.mono(color: RdColors.text3),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                    for (final medal in stage.medalScores)
                      Semantics(
                        label: i18n.t(
                          score >= medal
                              ? 'crisis.medalScore.reached'
                              : 'crisis.medalScore.open',
                          {'score': medal},
                        ),
                        excludeSemantics: true,
                        child: _MedalMark(
                          key: ValueKey('crisis-medal-$medal'),
                          score: medal,
                          reached: score >= medal,
                        ),
                      ),
                  ],
                ),
              ),
              RdIconButton(
                key: const Key('crisis-reset'),
                icon: Icons.restart_alt,
                tooltip: i18n.t('crisis.reset'),
                filled: false,
                onPressed: isInitial ? null : onReset,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(RdRadii.pill),
              child: LinearProgressIndicator(
                value: most == 0 ? 0 : score / most,
                minHeight: 5,
                backgroundColor: RdColors.white8,
                color: RdColors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MedalMark extends StatelessWidget {
  const _MedalMark({required this.score, required this.reached, super.key});

  final int score;
  final bool reached;

  @override
  Widget build(BuildContext context) {
    final color = reached ? RdColors.rarity : RdColors.text3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: reached ? RdColors.goldFill : RdColors.white5,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            reached ? Icons.military_tech : Icons.military_tech_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 2),
          Text('$score', style: RdText.mono(fontSize: 13, color: color)),
        ],
      ),
    );
  }
}

/// What the active contracts do: the numbers on the player's side, the
/// enemies, and the texts nobody put into numbers.
class CrisisResults extends ConsumerWidget {
  const CrisisResults({required this.stage, required this.active, super.key});

  final HologramStage stage;
  final List<HologramContract> active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final battle = ref.watch(crisisBattleProvider(stage.id)).orLoading;
    final numbers = hologramNumbers(active);
    // Which ones they are depends on the level index.
    final texts = battle.isLoading && !battle.hasValue
        ? const <HologramContract>[]
        : textOnlyContracts(active, entry: battle.valueOrNull?.entry);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (numbers.isNotEmpty) ...[
          EventSection(
            title: i18n.t('crisis.numbers'),
            child: _Numbers(numbers: numbers),
          ),
          const SizedBox(height: 14),
        ],
        _Enemies(stage: stage, active: active, battle: battle),
        if (texts.isNotEmpty) ...[
          const SizedBox(height: 14),
          EventSection(
            title: i18n.t('crisis.texts'),
            note: i18n.t('crisis.texts.note'),
            child: Column(
              key: const Key('crisis-texts'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, contract) in texts.indexed) ...[
                  if (index > 0) const SizedBox(height: 8),
                  RdInset(
                    child: CrisisText(
                      contract.description,
                      values: contract.values,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Numbers extends ConsumerWidget {
  const _Numbers({required this.numbers});

  final List<HologramNumber> numbers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return Column(
      key: const Key('crisis-numbers'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, number) in numbers.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  i18n.t('crisis.number.${number.kind.name}'),
                  style: RdText.secondary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  crisisNumberText(i18n, number),
                  textAlign: TextAlign.end,
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// `스나이퍼, 디펜더: ×2`, `+7`, `10`.
String crisisNumberText(NexusI18n i18n, HologramNumber number) {
  final who = [
    if (number.professions.isNotEmpty)
      [for (final name in number.professions) i18n.profession(name)].join(', '),
    if (number.position case final position?)
      i18n.t('crisis.position.$position'),
  ].join(' · ');
  final value = formatPlanNumber(number.value);
  final signed = number.value > 0 ? '+$value' : value;
  final amount = switch (number.kind) {
    HologramEffectKind.costFactor ||
    HologramEffectKind.costInterval ||
    HologramEffectKind.redeployFactor =>
      '×$value',
    HologramEffectKind.costAdd || HologramEffectKind.deployLimit => signed,
    HologramEffectKind.redeployAdd =>
      i18n.t('crisis.seconds', {'value': signed}),
    HologramEffectKind.forbidTiles =>
      i18n.t('crisis.tiles', {'count': number.tiles.length}),
    HologramEffectKind.exclude => who.isEmpty ? i18n.t('crisis.everyone') : '',
    _ => value,
  };
  return [
    if (who.isNotEmpty) who,
    if (amount.isNotEmpty) amount,
  ].join(' ');
}

class _Enemies extends ConsumerWidget {
  const _Enemies({
    required this.stage,
    required this.active,
    required this.battle,
  });

  final HologramStage stage;
  final List<HologramContract> active;
  final AsyncValue<CrisisBattle> battle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final value = battle.valueOrNull;
    final Widget child;
    if (value != null) {
      final enemies = hologramEnemies(
        stage,
        active,
        value.detail,
        entry: value.entry,
      );
      child = Column(
        key: const Key('crisis-enemies'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value.entry == null) ...[
            RdNotice(text: i18n.t('crisis.enemies.noIndex')),
            const SizedBox(height: 10),
          ],
          for (final (index, enemy) in enemies.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            _EnemyTile(enemy: enemy),
          ],
        ],
      );
    } else if (battle.hasError) {
      child = battle.error is MissingLevelFailure
          ? RdNotice(text: i18n.t('stages.noLevel'))
          : ToolFailureView(
              i18n: i18n,
              error: battle.error!,
              layout: RdStateLayout.left,
              onRetry: () => ref.invalidate(
                crisisBattleOfProvider((ref.read(regionProvider), stage.id)),
              ),
            );
    } else {
      child = RdToolLoading(i18n: i18n, layout: RdStateLayout.left);
    }
    return EventSection(
      title: i18n.t('crisis.enemies'),
      trailing: RdPill(
        label: i18n.t('crisis.estimate'),
        color: RdColors.warningFill,
        textColor: RdColors.warningText,
      ),
      note: i18n.t('crisis.enemies.note'),
      child: child,
    );
  }
}

/// The stats every enemy shows; another one only when a contract changes it.
const _mainFields = ['maxHp', 'atk', 'def', 'magicResistance'];

const _fieldLabels = {
  'maxHp': 'stages.col.hp',
  'atk': 'stages.col.atk',
  'def': 'stages.col.def',
  'magicResistance': 'stages.col.res',
  'moveSpeed': 'stages.col.speed',
  'attackSpeed': 'stages.col.attackSpeed',
  'massLevel': 'stages.col.weight',
  'rangeRadius': 'stages.col.range',
};

String _format(String field, double value) => switch (field) {
      'maxHp' || 'atk' || 'def' => formatWholeNumber(value),
      'moveSpeed' || 'rangeRadius' => formatStageDecimal(value),
      _ => formatStageWhole(value),
    };

class _EnemyTile extends ConsumerWidget {
  const _EnemyTile({required this.enemy});

  final HologramEnemy enemy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final StageEnemy(:enemyId, :name, :levelType, :enemyIndex) = enemy.enemy;
    final linked = ref.watch(crisisLookupProvider).enemyIds.contains(enemyId) &&
        ref.watch(nexusToolsProvider).any(
              (tool) => tool.id == enemiesTool.id && tool.available,
            );
    final extra = [
      for (final field in hologramStatFields)
        if (!_mainFields.contains(field) && enemy.changed.containsKey(field))
          field,
    ];
    Widget stat(String field) => _Stat(
          label: i18n.t(_fieldLabels[field]!),
          value: _format(field, enemyStatOf(enemy.stats, field)),
          before: enemy.changed[field] == null
              ? null
              : _format(field, enemy.changed[field]!),
        );

    return Material(
      color: RdColors.surface3,
      borderRadius: BorderRadius.circular(RdRadii.inner),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('crisis-enemy-$enemyId'),
        onTap: linked ? () => context.push(enemyPath(enemyId)) : null,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  EnemyPortrait(enemyId: enemyId, size: 40, code: enemyIndex),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name,
                          style: RdText.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (levelType != 'NORMAL')
                              EnemyRankPill(i18n: i18n, levelType: levelType),
                            if (enemy.isConditional)
                              _mark(i18n.t('crisis.enemies.maybe')),
                            if (enemy.hasMoreEffects)
                              _mark(i18n.t('crisis.enemies.more')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (enemy.count case final count?) ...[
                    const SizedBox(width: 8),
                    Text(
                      '×$count',
                      style: RdText.mono(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) => _StatGrid(
                  columns: constraints.maxWidth >= 440 ? 6 : 4,
                  children: [
                    for (final field in [..._mainFields, ...extra]) stat(field),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A mark that stands out from the tile, unlike the default fill of a pill.
Widget _mark(String label) => RdPill(label: label, color: RdColors.white8);

/// [children] in rows of [columns], so that a stat has the same place in
/// every tile.
class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var index = start; index < start + columns; index++)
                  Expanded(
                    child: index < children.length
                        ? children[index]
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ],
        ],
      );
}

/// A stat with the contracts, over what it is without them.
class _Stat extends ConsumerWidget {
  const _Stat({required this.label, required this.value, this.before});

  final String label;
  final String value;

  /// Null when the contracts leave it as it was.
  final String? before;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final before = this.before;
    final base =
        before == null ? null : i18n.t('stages.changedFrom', {'value': before});
    return Semantics(
      label: [label, value, if (base != null) base].join(', '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: RdText.small),
            const SizedBox(height: 2),
            _fit(
              Text(
                value,
                style: RdText.mono(
                  fontSize: 14,
                  color: before == null ? RdColors.text : RdColors.warningText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (base != null)
              _fit(Text(base, style: RdText.small.copyWith(fontSize: 11))),
          ],
        ),
      ),
    );
  }

  /// Seven digits and a separator are wider than a quarter of a phone.
  static Widget _fit(Widget text) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: text,
      );
}
