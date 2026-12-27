import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/autochess.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_widgets.dart';
import '../../shared/number_format.dart';
import '../../shared/region_async.dart';
import 'autochess_season_view.dart';
import 'battle_providers.dart';

enum _Section { special, rounds, bosses }

/// What stands in for whom in the level files of the rounds.
enum _SlotKind { normal, elite, special }

/// The enemies the level files put where others may come, the same six in
/// every season: `templateEnemyNormal`, `templateEnemyNormalFly` and so on in
/// `autoChessData.constData`, with how many of them are replaced beside them.
/// The pack does not carry them. That the escorts of a training enemy take
/// the normal and elite places and it takes the special ones is our reading.
const _slots = <String, ({_SlotKind kind, bool air})>{
  'enemy_1422_lrsldr': (kind: _SlotKind.normal, air: false),
  'enemy_1427_lrnazg': (kind: _SlotKind.elite, air: false),
  'enemy_1425_lrcmra': (kind: _SlotKind.special, air: false),
  'enemy_1005_yokai': (kind: _SlotKind.normal, air: true),
  'enemy_1042_frostd': (kind: _SlotKind.elite, air: true),
  'enemy_1040_bombd': (kind: _SlotKind.special, air: true),
};

/// Whether the boss HP of [mode] is our own reading of the table: act1 and
/// act2 have four numbers by difficulty, of which the one for the easiest
/// modes has no name. A season with a number for each mode tells the modes
/// of one difficulty apart.
bool _hpInferred(AutochessSeason season, AutochessMode mode) {
  if (mode.difficulty != AutochessDifficulty.funny ||
      !season.bosses.any((boss) => boss.hpByMode.containsKey(mode.id))) {
    return false;
  }
  final alike = season.modes.where((m) => m.difficulty == mode.difficulty);
  return season.bosses.every(
    (boss) => {for (final m in alike) boss.hpByMode[m.id]}.length == 1,
  );
}

/// What a season is fought against: the special enemies by type, the enemies
/// of every round and the bosses, all of one mode at a time.
class AutochessEnemiesPage extends StatelessWidget {
  const AutochessEnemiesPage({required this.seasonId, super.key});

  final String seasonId;

  @override
  Widget build(BuildContext context) => AutochessSeasonView(
        seasonId: seasonId,
        builder: (_, season) => _Enemies(season: season),
      );
}

class _Enemies extends ConsumerStatefulWidget {
  const _Enemies({required this.season});

  final AutochessSeason season;

  @override
  ConsumerState<_Enemies> createState() => _EnemiesState();
}

class _EnemiesState extends ConsumerState<_Enemies> {
  String? _modeId;
  _Section _section = _Section.special;

  /// The open rounds, each with the battle that is shown of it.
  final _open = <int, int>{};

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final season = widget.season;
    final mode = season.modes.where((mode) => mode.id == _modeId).firstOrNull ??
        // Not the tutorial, which is short of enemies and bosses.
        season.modes
            .where((mode) => mode.type != AutochessModeType.local)
            .firstOrNull ??
        season.modes.firstOrNull;
    if (mode == null) {
      return Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('autochess_deck.enemies.noMode'),
        ),
      );
    }
    final rows = switch (_section) {
      _Section.special => _special(i18n, mode),
      _Section.rounds => _rounds(i18n, mode),
      _Section.bosses => _bosses(i18n, mode),
    };
    return ListView.builder(
      key: ValueKey('autochess-enemies-${_section.name}'),
      padding: EdgeInsets.only(bottom: autochessPageEnd(context)),
      itemCount: rows.length + 1,
      itemBuilder: (context, index) => Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: index == 0 ? _controls(i18n, mode) : rows[index - 1](),
          ),
        ),
      ),
    );
  }

  Widget _controls(NexusI18n i18n, AutochessMode mode) => Wrap(
        spacing: 12,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: RdSelect<String>(
              key: const ValueKey('autochess-mode'),
              label: i18n.t('autochess_deck.mode.choose'),
              value: mode.id,
              height: 44,
              options: [
                for (final mode in widget.season.modes)
                  RdSelectOption(mode.id, autochessModeLabel(i18n, mode)),
              ],
              onChanged: (id) => setState(() {
                _modeId = id;
                _open.clear();
              }),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: RdSegmented<_Section>(
              semanticLabel: i18n.t('autochess.page.enemies'),
              height: 44,
              selected: _section,
              segments: [
                for (final section in _Section.values)
                  RdSegment(
                    section,
                    i18n.t('autochess_deck.enemies.${section.name}'),
                    key: ValueKey('autochess-enemies-tab-${section.name}'),
                  ),
              ],
              onChanged: (section) => setState(() => _section = section),
            ),
          ),
        ],
      );

  // ---- special enemies

  List<Widget Function()> _special(NexusI18n i18n, AutochessMode mode) {
    final season = widget.season;
    final known = {for (final type in season.enemyTypes) type.id};
    final types = [
      ...season.enemyTypes,
      for (final id in season.enemies.keys)
        if (!known.contains(id)) AutochessEnemyType(id: id, name: id),
    ];
    return [
      () => RdNotice(text: i18n.t('autochess_deck.enemies.special.note')),
      for (final type in types)
        () => _TypeCard(
              i18n: i18n,
              type: type,
              enemies: [
                for (final enemy
                    in season.enemies[type.id] ?? const <AutochessEnemy>[])
                  if (!mode.inactiveEnemyIds.contains(enemy.enemyId)) enemy,
              ],
            ),
    ];
  }

  // ---- rounds

  List<Widget Function()> _rounds(NexusI18n i18n, AutochessMode mode) => [
        () => RdNotice(text: i18n.t('autochess_deck.enemies.rounds.note')),
        for (final round in mode.rounds)
          () => _RoundCard(
                key: ValueKey('autochess-round-${mode.id}-${round.number}'),
                i18n: i18n,
                season: widget.season,
                mode: mode,
                round: round,
                battle: _open[round.number],
                onToggle: () => setState(() {
                  if (_open.remove(round.number) == null) {
                    _open[round.number] = 0;
                  }
                }),
                onBattle: (index) =>
                    setState(() => _open[round.number] = index),
              ),
      ];

  // ---- bosses

  List<Widget Function()> _bosses(NexusI18n i18n, AutochessMode mode) {
    final rounds = <String, List<int>>{};
    for (final round in mode.rounds) {
      for (final battle in round.battles) {
        if (battle.bossId case final bossId?) {
          final numbers = rounds[bossId] ??= [];
          if (!numbers.contains(round.number)) {
            numbers.add(round.number);
          }
        }
      }
    }
    final bosses = [
      for (final boss in widget.season.bosses)
        if (rounds.containsKey(boss.id)) boss,
    ];
    return [
      () => RdNotice(
            text: i18n.t(
              bosses.isEmpty
                  ? 'autochess_deck.enemies.bosses.none'
                  : 'autochess_deck.enemies.bosses.note',
            ),
          ),
      if (bosses.isNotEmpty && _hpInferred(widget.season, mode))
        () => _HpInferred(i18n: i18n),
      if (bosses.isNotEmpty)
        () => RdAutoGrid(
              minTileWidth: 300,
              maxColumns: 3,
              children: [
                for (final boss in bosses)
                  _BossCard(
                    key: ValueKey('autochess-boss-${boss.id}'),
                    i18n: i18n,
                    boss: boss,
                    hp: boss.hpByMode[mode.id],
                    rounds: rounds[boss.id]!,
                  ),
              ],
            ),
    ];
  }
}

/// Says that the HP of the bosses is an estimate.
class _HpInferred extends StatelessWidget {
  const _HpInferred({required this.i18n});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Text(
        i18n.t('autochess_deck.enemies.hpInferred'),
        style: RdText.small.copyWith(color: RdColors.estimate),
      );
}

/// Opens the page of [enemyId]; null while the app has none for it.
VoidCallback? _opener(BuildContext context, WidgetRef ref, String enemyId) =>
    ref.watch(autochessEnemyPagesProvider) &&
            ref.watch(autochessEnemyLookupProvider)(enemyId) != null
        ? () => unawaited(context.push(enemyPath(enemyId)))
        : null;

/// One enemy: its picture and name, with [details] below and a link to its
/// page. An enemy no archive has shows [name], else its id.
class AutochessEnemyTile extends ConsumerWidget {
  const AutochessEnemyTile({
    required this.enemyId,
    this.name,
    this.details = const [],
    this.trailing,
    this.size = 44,
    super.key,
  });

  final String enemyId;
  final String? name;
  final List<Widget> details;
  final Widget? trailing;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(autochessEnemyLookupProvider)(enemyId);
    final onTap = _opener(context, ref, enemyId);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.inner),
    );
    return Material(
      color: RdColors.surface3,
      shape: shape,
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              spacing: 10,
              children: [
                EnemyPortrait(
                  enemyId: enemyId,
                  size: size,
                  code: entry?.enemyIndex,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      Text(
                        entry?.name ?? name ?? enemyId,
                        style: RdText.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      ...details,
                    ],
                  ),
                ),
                if (trailing case final trailing?) trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    required this.i18n,
    required this.type,
    required this.enemies,
  });

  final NexusI18n i18n;
  final AutochessEnemyType type;

  /// Those the mode can have.
  final List<AutochessEnemy> enemies;

  @override
  Widget build(BuildContext context) => RdCard(
        key: ValueKey('autochess-enemy-type-${type.id}'),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(type.name, style: RdText.sectionTitle)),
                Text(
                  '${enemies.length}',
                  style: RdText.mono(fontSize: 13, color: RdColors.muted),
                ),
              ],
            ),
            if (type.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              AutochessText(type.description),
            ],
            const SizedBox(height: 12),
            if (enemies.isEmpty)
              Text(
                i18n.t('autochess_deck.enemies.special.none'),
                style: RdText.muted,
              )
            else
              RdAutoGrid(
                minTileWidth: 280,
                gap: 8,
                children: [
                  for (final enemy in enemies)
                    _SpecialEnemy(i18n: i18n, enemy: enemy),
                ],
              ),
          ],
        ),
      );
}

class _SpecialEnemy extends ConsumerWidget {
  const _SpecialEnemy({required this.i18n, required this.enemy});

  final NexusI18n i18n;
  final AutochessEnemy enemy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final find = ref.watch(autochessEnemyLookupProvider);
    final entry = find(enemy.enemyId);
    String names(List<String> ids) =>
        [for (final id in ids) find(id)?.name ?? id].join(', ');
    return AutochessEnemyTile(
      enemyId: enemy.enemyId,
      details: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            RdPill(
              label: i18n.t(
                enemy.firstHalf
                    ? 'autochess_deck.enemies.firstHalf'
                    : 'autochess_deck.enemies.secondHalf',
              ),
            ),
            if (entry != null && entry.levelType != 'NORMAL')
              EnemyRankPill(i18n: i18n, levelType: entry.levelType),
          ],
        ),
        if (enemy.escortIds.isNotEmpty)
          Text(
            i18n.t(
              'autochess_deck.enemies.escorts',
              {'names': names(enemy.escortIds)},
            ),
            style: RdText.small,
          ),
        if (enemy.eliteEscortIds.isNotEmpty)
          Text(
            i18n.t(
              'autochess_deck.enemies.eliteEscorts',
              {'names': names(enemy.eliteEscortIds)},
            ),
            style: RdText.small,
          ),
      ],
    );
  }
}

class _BossCard extends StatelessWidget {
  const _BossCard({
    required this.i18n,
    required this.boss,
    required this.hp,
    required this.rounds,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessBoss boss;
  final num? hp;
  final List<int> rounds;

  @override
  Widget build(BuildContext context) => AutochessEnemyTile(
        // The one the archive has: the mode has copies of some bosses.
        enemyId: boss.handbookId,
        size: 60,
        details: [
          if (hp case final hp?)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${i18n.t('stages.col.hp')} ',
                    style: RdText.small,
                  ),
                  TextSpan(
                    text: formatWholeNumber(hp),
                    style: RdText.mono(fontSize: 14, color: RdColors.text),
                  ),
                ],
              ),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final round in rounds)
                RdPill(
                  label: i18n.t('autochess_deck.round', {'number': round}),
                ),
              if (boss.hidden)
                RdPill(
                  label: i18n.t('autochess_deck.enemies.hidden'),
                  color: RdColors.warningFill,
                  textColor: RdColors.warningText,
                ),
            ],
          ),
        ],
      );
}

/// A round; opened, it loads the level file of one of its battles.
class _RoundCard extends ConsumerWidget {
  const _RoundCard({
    required this.i18n,
    required this.season,
    required this.mode,
    required this.round,
    required this.battle,
    required this.onToggle,
    required this.onBattle,
    super.key,
  });

  final NexusI18n i18n;
  final AutochessSeason season;
  final AutochessMode mode;
  final AutochessRound round;

  /// The index of the battle that is shown; null while the round is closed.
  final int? battle;
  final VoidCallback onToggle;
  final ValueChanged<int> onBattle;

  AutochessBoss? _boss(AutochessBattle battle) =>
      season.bosses.where((boss) => boss.id == battle.bossId).firstOrNull;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final find = ref.watch(autochessEnemyLookupProvider);
    String label(int index) {
      final boss = _boss(round.battles[index]);
      return boss == null
          ? '${index + 1}'
          : find(boss.handbookId)?.name ?? boss.handbookId;
    }

    final open = battle != null && round.battles.isNotEmpty;
    final hasBoss = round.battles.any((battle) => battle.bossId != null);
    return RdCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              key: ValueKey('autochess-round-${round.number}'),
              borderRadius: BorderRadius.circular(RdRadii.card),
              onTap: round.battles.isEmpty ? null : onToggle,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            i18n.t(
                              'autochess_deck.round',
                              {'number': round.number},
                            ),
                            style: RdText.sectionTitle,
                          ),
                          if (hasBoss)
                            RdPill(
                              label: i18n.t('stages.levelType.BOSS'),
                              color: RdColors.dangerFill,
                              textColor: RdColors.dangerText,
                            ),
                          if (round.battles.length > 1)
                            Text(
                              i18n.t(
                                'autochess_deck.enemies.oneOf',
                                {'count': round.battles.length},
                              ),
                              style: RdText.small,
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      open ? Icons.expand_less : Icons.expand_more,
                      color: RdColors.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (round.battles.length > 1)
                    RdFacetChips<int>(
                      facet: RdFacet(
                        label: '',
                        single: true,
                        selected: {battle!},
                        options: [
                          for (final index
                              in Iterable<int>.generate(round.battles.length))
                            RdFacetOption(value: index, label: label(index)),
                        ],
                        // A tap on the chosen one takes nothing away.
                        onChanged: (next) =>
                            onBattle(next.firstOrNull ?? battle!),
                      ),
                    ),
                  _BattleEnemies(
                    i18n: i18n,
                    levelKey: autochessLevelKey(
                      season,
                      round.battles[battle!].levelId,
                    ),
                    boss: _boss(round.battles[battle!]),
                    modeId: mode.id,
                    hpInferred: _hpInferred(season, mode),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BattleEnemies extends ConsumerWidget {
  const _BattleEnemies({
    required this.i18n,
    required this.levelKey,
    required this.boss,
    required this.modeId,
    required this.hpInferred,
  });

  final NexusI18n i18n;
  final AutochessLevelKey levelKey;
  final AutochessBoss? boss;
  final String modeId;
  final bool hpInferred;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(autochessLevelProvider(levelKey)).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => RdToolLoading(i18n: i18n, layout: RdStateLayout.left),
          error: (error, _) => ToolFailureView(
            i18n: i18n,
            error: error,
            layout: RdStateLayout.left,
            onRetry: () => ref.invalidate(autochessLevelOfProvider),
          ),
          data: (detail) {
            // A file lists the enemies it may bring in later too.
            final enemies = [
              for (final enemy in detail.enemies)
                if (enemy.count > 0) enemy,
            ];
            if (enemies.isEmpty) {
              return Text(
                i18n.t('autochess_deck.enemies.round.none'),
                style: RdText.muted,
              );
            }
            final fixed = [
              for (final enemy in enemies)
                if (!_slots.containsKey(enemy.enemyId)) _tile(enemy),
            ];
            final slots = [
              for (final MapEntry(key: id, value: slot) in _slots.entries)
                for (final enemy in enemies)
                  if (enemy.enemyId == id)
                    _SlotTile(i18n: i18n, enemy: enemy, slot: slot),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                if (fixed.isNotEmpty) ...[
                  _label('fixed'),
                  RdAutoGrid(minTileWidth: 240, gap: 8, children: fixed),
                  if (hpInferred && boss?.hpByMode[modeId] != null)
                    _HpInferred(i18n: i18n),
                ],
                if (slots.isNotEmpty) ...[
                  _label('slots'),
                  RdAutoGrid(minTileWidth: 240, gap: 8, children: slots),
                ],
                if (detail.hasVariableSpawns)
                  Text(
                    i18n.t('autochess_deck.enemies.round.variable'),
                    style: RdText.small,
                  ),
              ],
            );
          },
        );
  }

  Widget _label(String group) => Text(
        i18n.t('autochess_deck.enemies.round.$group'),
        style: RdText.small.copyWith(fontWeight: FontWeight.w600),
      );

  Widget _tile(StageEnemy enemy) {
    final boss = this.boss;
    final isBoss = boss != null &&
        (enemy.enemyId == boss.enemyId || enemy.enemyId == boss.handbookId);
    final hp = isBoss ? boss.hpByMode[modeId] : null;
    return AutochessEnemyTile(
      enemyId: isBoss ? boss.handbookId : enemy.enemyId,
      name: enemy.name,
      trailing: Text(
        '×${enemy.count}',
        style: RdText.mono(fontSize: 14, color: RdColors.text),
      ),
      details: [
        if (enemy.levelType != 'NORMAL')
          EnemyRankPill(i18n: i18n, levelType: enemy.levelType),
        if (hp != null)
          Text(
            '${i18n.t('stages.col.hp')} ${formatWholeNumber(hp)}',
            style: RdText.small,
          ),
      ],
    );
  }
}

/// The places of a round one of [_slots] stands for.
class _SlotTile extends ConsumerWidget {
  const _SlotTile({
    required this.i18n,
    required this.enemy,
    required this.slot,
  });

  final NexusI18n i18n;

  /// As the level file has it.
  final StageEnemy enemy;
  final ({_SlotKind kind, bool air}) slot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(autochessEnemyLookupProvider)(enemy.enemyId)?.name ??
        enemy.name;
    return RdInset(
      key: ValueKey('autochess-slot-${enemy.enemyId}'),
      padding: const EdgeInsets.all(10),
      child: Row(
        spacing: 10,
        children: [
          Icon(
            slot.air ? Icons.flight : Icons.terrain,
            size: 20,
            color: RdColors.text3,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  [
                    i18n.t('autochess_deck.enemies.slot.${slot.kind.name}'),
                    i18n.t(
                      slot.air
                          ? 'autochess_deck.enemies.slot.air'
                          : 'autochess_deck.enemies.slot.ground',
                    ),
                  ].join(' · '),
                  style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  i18n.t(
                    'autochess_deck.enemies.slot.default',
                    {'name': name},
                  ),
                  style: RdText.small,
                ),
              ],
            ),
          ),
          Text(
            '×${enemy.count}',
            style: RdText.mono(fontSize: 14, color: RdColors.text),
          ),
        ],
      ),
    );
  }
}
