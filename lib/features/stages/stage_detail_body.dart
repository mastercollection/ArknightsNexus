import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../domain/item.dart';
import '../../domain/level_ref.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/item_service.dart';
import '../../services/operator_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'stage_enemy_view.dart';
import 'stage_format.dart';
import 'stage_player.dart';

sealed class StageViewSource {
  const StageViewSource();
}

/// A stage of the region's stage table.
final class StageSource extends StageViewSource {
  const StageSource(this.stageId);

  final String stageId;
}

/// Any level file (a mode's operation, a contract map, a paradox simulation).
final class LevelSource extends StageViewSource {
  const LevelSource(this.ref);

  final LevelRef ref;
}

/// Everything the stage page shows under the app shell: header, numbers,
/// rewards, map with playback, enemies. It changes no route itself.
///
/// A [StageSource] gives the stage page: briefing and rewards from the
/// stage table, the map from the stage's level file, fetched when the page
/// opens. A [LevelSource] shows the battle of a level file alone, without
/// what only the stage table knows (sanity cost, rewards, variants).
class StageDetailBody extends ConsumerStatefulWidget {
  const StageDetailBody({
    required this.source,
    required this.onBack,
    this.onVariant,
    super.key,
  });

  /// Another stage or level file reloads the page; another code or title
  /// of the same level only changes the heading.
  final StageViewSource source;

  /// The header's back button.
  final VoidCallback onBack;

  /// A variant chip was picked (the variant's stage id). Null hides the chips.
  final ValueChanged<String>? onVariant;

  @override
  ConsumerState<StageDetailBody> createState() => _StageDetailBodyState();
}

class _StageDetailBodyState extends ConsumerState<StageDetailBody> {
  List<StageSummary> _stages = const [];
  StageSummary? _stage;
  StageDetail? _detail;

  /// Whether the stage list is still being read; a level has none to wait
  /// for.
  bool _isLoading = true;
  String _errorMessage = '';
  bool _missingLevel = false;
  String _levelError = '';
  Map<String, ItemEntry> _items = const {};
  Map<String, String> _operatorNames = const {};
  StageImmunityInfo _immunity = const StageImmunityInfo();
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    ref.listenManual(regionProvider, (_, __) => unawaited(_load()));
    ref.listenManual(dataRevisionProvider, (_, __) => unawaited(_load()));
    unawaited(_load());
  }

  @override
  void didUpdateWidget(StageDetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A host builds a new source on every build, and a level's code and
    // title may arrive after the page opened: only another stage or level
    // file reloads, so the playback is not reset for a heading.
    if (!_sameBattle(oldWidget.source, widget.source)) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final token = ++_loadToken;
    final region = ref.read(regionProvider);
    final service = ref.read(stageServiceProvider);
    final source = widget.source;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _missingLevel = false;
      _levelError = '';
      _detail = null;
      if (source is LevelSource) {
        // A stage shown before must not come back with a later source.
        _stages = const [];
        _stage = null;
      }
    });
    switch (source) {
      case StageSource(:final stageId):
        try {
          final stages = await service.listStages(region);
          final stage =
              stages.where((stage) => stage.stageId == stageId).firstOrNull;
          if (!mounted || token != _loadToken) {
            return;
          }
          setState(() {
            _stages = stages;
            _stage = stage;
          });
          if (stage == null) {
            return;
          }
          unawaited(_loadLinks(token));
          await _loadDetail(
            token,
            () => service.stageDetail(region, stage.stageId),
          );
        } catch (error, stackTrace) {
          ref
              .read(appLoggerProvider)
              .warning('stage load failed', error, stackTrace);
          if (mounted && token == _loadToken) {
            setState(() => _errorMessage = '$error');
          }
        } finally {
          if (mounted && token == _loadToken) {
            setState(() => _isLoading = false);
          }
        }
      case LevelSource(ref: final level):
        // Nothing of the stage table is shown, so it is not read.
        unawaited(_loadLinks(token, withItems: false));
        await _loadDetail(token, () => service.levelDetail(region, level));
    }
  }

  /// The battle, or why there is none to show.
  Future<void> _loadDetail(
    int token,
    Future<StageDetail> Function() fetch,
  ) async {
    try {
      final detail = await fetch();
      if (mounted && token == _loadToken) {
        setState(() => _detail = detail);
      }
    } on MissingLevelFailure {
      if (mounted && token == _loadToken) {
        setState(() => _missingLevel = true);
      }
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stage level load failed', error, stackTrace);
      if (mounted && token == _loadToken) {
        setState(() => _levelError = '$error');
      }
    }
  }

  /// The items and operators the rewards link to, and the operators tagged
  /// with each battle term an enemy may be immune to. A level has no
  /// rewards, so it goes [withItems] false.
  Future<void> _loadLinks(int token, {bool withItems = true}) async {
    final region = ref.read(regionProvider);
    try {
      final items = withItems
          ? await ref
              .read(itemServiceProvider)
              .listItems(ItemQuery(region: region))
          : const <ItemEntry>[];
      final operators = await ref
          .read(operatorServiceProvider)
          .listOperators(OperatorQuery(region: region));
      final termNames = await ref.read(stageServiceProvider).termNames(region);
      if (mounted && token == _loadToken) {
        setState(() {
          _items = {for (final item in items) item.itemId: item};
          _operatorNames = {
            for (final operator in operators) operator.id: operator.name,
          };
          _immunity = StageImmunityInfo.build(termNames, operators);
        });
      }
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stage links load failed', error, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;

    final _Header header;
    final Widget content;
    switch (widget.source) {
      case LevelSource(ref: final level):
        final code = _known(level.code);
        final title = _levelTitle(i18n, level);
        header = _Header(
          i18n: i18n,
          code: code,
          // Next to a code goes the level's name, if the host has one;
          // without a code the title stands alone.
          name: code == null ? title : _known(level.title),
          stage: null,
          backTooltip: i18n.t('common.back'),
          variants: const [],
          onBack: widget.onBack,
          onVariant: null,
        );
        content = _body(i18n, code: title, stage: null);
      case StageSource():
        final stage = _stage;
        header = _Header(
          i18n: i18n,
          code: stage?.code,
          name: stage?.name ?? i18n.t('stages.title'),
          stage: stage,
          backTooltip: i18n.t('stages.backToList'),
          variants: stage == null ? const [] : stageVariants(stage, _stages),
          onBack: widget.onBack,
          onVariant: widget.onVariant,
        );
        if (_errorMessage.isNotEmpty) {
          content = RdStatePanel(
            kind: RdStateKind.error,
            layout: RdStateLayout.left,
            title: i18n.t('stages.loadFailed'),
            message: _errorMessage,
          );
        } else if (stage == null) {
          content = _isLoading
              ? const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              : RdStatePanel(
                  kind: RdStateKind.empty,
                  layout: RdStateLayout.left,
                  title: i18n.t('stages.empty'),
                  action: RdButton(
                    label: i18n.t('stages.backToList'),
                    variant: RdButtonVariant.primary,
                    onPressed: widget.onBack,
                  ),
                );
        } else {
          content = _body(i18n, code: stage.code, stage: stage);
        }
    }

    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: ListView(
              padding: compact
                  ? const EdgeInsets.fromLTRB(16, 16, 16, 24)
                  : const EdgeInsets.fromLTRB(32, 24, 32, 32),
              children: [content],
            ),
          ),
        ],
      ),
    );
  }

  /// The battle's cards. [stage] adds what the stage table knows (briefing,
  /// rewards); a level file alone has [code] and its own numbers.
  Widget _body(
    NexusI18n i18n, {
    required String code,
    required StageSummary? stage,
  }) {
    final detail = _detail;
    final storyOnly = stage != null && stage.levelId == null;
    final Widget mapCard;
    if (detail != null) {
      mapCard = _Section(
        title: i18n.t('stages.map'),
        child: StagePlayer(
          detail: detail,
          code: code,
          i18n: i18n,
          immunity: _immunity,
        ),
      );
    } else if (_missingLevel || storyOnly) {
      mapCard = RdNotice(
        text: i18n.t(storyOnly ? 'stages.storyOnly' : 'stages.noLevel'),
      );
    } else if (_levelError.isNotEmpty) {
      mapCard = RdStatePanel(
        kind: RdStateKind.error,
        layout: RdStateLayout.left,
        title: i18n.t('stages.levelFailed'),
        message: _levelError,
        action: RdButton(
          label: i18n.t('stages.retry'),
          onPressed: () => unawaited(_load()),
        ),
      );
    } else {
      mapCard = const _Section(
        title: '',
        child: SizedBox(
          height: 240,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    // Without a stage the card has only the level's numbers: nothing to
    // show until they are there.
    final info = stage == null && detail == null
        ? null
        : _InfoCard(
            i18n: i18n,
            description: stage?.description,
            detail: detail,
          );
    final rewards = stage == null || stage.rewards.isEmpty
        ? null
        : _RewardsCard(
            i18n: i18n,
            rewards: stage.rewards,
            items: _items,
            operatorNames: _operatorNames,
          );
    final enemies = detail == null || detail.enemies.isEmpty
        ? null
        : _EnemiesCard(i18n: i18n, detail: detail, immunity: _immunity);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 1100) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 680, child: mapCard),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (info != null) info,
                        if (rewards != null) ...[
                          const SizedBox(height: 16),
                          rewards,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (enemies != null) ...[const SizedBox(height: 16), enemies],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            mapCard,
            if (info != null) ...[const SizedBox(height: 14), info],
            if (enemies != null) ...[const SizedBox(height: 14), enemies],
            if (rewards != null) ...[const SizedBox(height: 14), rewards],
          ],
        );
      },
    );
  }
}

/// Whether [a] and [b] show the same stage or the same level file.
bool _sameBattle(StageViewSource a, StageViewSource b) {
  return switch ((a, b)) {
    (StageSource(stageId: final x), StageSource(stageId: final y)) => x == y,
    (LevelSource(ref: final x), LevelSource(ref: final y)) => x.key == y.key,
    _ => false,
  };
}

/// [text], or null when it says nothing: the mode tables leave the code and
/// the name of some levels empty.
String? _known(String? text) =>
    text == null || text.trim().isEmpty ? null : text;

/// What the header and the map label call a level: its code, else its
/// name, else the file name without `level_` (`main_01-07`).
String _levelTitle(NexusI18n i18n, LevelRef ref) {
  final known = _known(ref.code) ?? _known(ref.title);
  if (known != null) {
    return known;
  }
  final file = ref.levelId.split('/').last;
  final name =
      file.toLowerCase().startsWith('level_') ? file.substring(6) : file;
  return name.isEmpty ? i18n.t('levels.untitled') : name;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.i18n,
    required this.code,
    required this.name,
    required this.stage,
    required this.backTooltip,
    required this.variants,
    required this.onBack,
    required this.onVariant,
  });

  final NexusI18n i18n;

  /// The short code before the name; a level may come without one.
  final String? code;

  /// Null only next to a [code].
  final String? name;

  /// Gives the zone, the chips and the selected variant; null for a level
  /// file and while the stage is not known.
  final StageSummary? stage;
  final String backTooltip;
  final List<StageSummary> variants;
  final VoidCallback onBack;

  /// Null hides the variant switch.
  final ValueChanged<String>? onVariant;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final stage = this.stage;
    final code = this.code;
    final name = this.name;
    final onVariant = this.onVariant;
    final chips = stage == null || stage.levelId == null
        ? const <Widget>[]
        : [
            RdPill(label: i18n.t('stages.ap', {'ap': stage.apCost})),
            if (stage.dangerLevel != null && stage.dangerLevel != '-')
              RdPill(
                label: i18n.t('stages.recommended', {
                  'level': stage.dangerLevel,
                }),
              ),
          ];
    final variantSwitch =
        variants.length < 2 || stage == null || onVariant == null
            ? null
            : SizedBox(
                width: variants.length * (compact ? 84.0 : 88.0),
                child: RdSegmented<String>(
                  semanticLabel: i18n.t('stages.difficulty'),
                  height: compact ? 40 : 36,
                  segments: [
                    for (final variant in variants)
                      RdSegment(
                        variant.stageId,
                        i18n.t(StageDifficulty.of(variant)!.labelKey),
                      ),
                  ],
                  selected: stage.stageId,
                  onChanged: onVariant,
                ),
              );
    Widget? codeText;
    if (code != null) {
      codeText = Text(
        code,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: RdText.mono(
          fontSize: compact ? 20 : 24,
          fontWeight: FontWeight.w700,
        ),
      );
      if (name == null) {
        // Alone, the code is the page's heading.
        codeText = Semantics(header: true, child: codeText);
      }
    }
    final title = Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        if (codeText != null) ...[
          // Codes like `MN-EX-1` are long: they shrink with the name rather
          // than push it out.
          Flexible(child: codeText),
          if (name != null) const SizedBox(width: 10),
        ],
        if (name != null)
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: compact ? RdText.mobileTitle : RdText.pageTitle,
              ),
            ),
          ),
      ],
    );

    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(4, 6, 16, 12)
          : const EdgeInsets.fromLTRB(24, 16, 32, 16),
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: compact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      RdIconButton(
                        icon: Icons.chevron_left,
                        tooltip: backTooltip,
                        filled: false,
                        onPressed: onBack,
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: title),
                    ],
                  ),
                  if (stage?.zoneName != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, top: 2),
                      child: Text(stage!.zoneName!, style: RdText.small),
                    ),
                  if (chips.isNotEmpty || variantSwitch != null) ...[
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...chips,
                          if (variantSwitch != null) variantSwitch,
                        ],
                      ),
                    ),
                  ],
                ],
              )
            : Row(
                children: [
                  RdIconButton(
                    icon: Icons.chevron_left,
                    tooltip: backTooltip,
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 14),
                  // The chips go under the title, so a long code or name
                  // only shortens the title.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        title,
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (stage?.zoneName != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Text(
                                  stage!.zoneName!,
                                  style: RdText.muted,
                                ),
                              ),
                            ...chips,
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (variantSwitch != null) ...[
                    const SizedBox(width: 16),
                    variantSwitch,
                  ],
                ],
              ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: RdText.sectionTitle),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 14),
          ],
          child,
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.i18n,
    required this.description,
    required this.detail,
  });

  final NexusI18n i18n;

  /// The stage's briefing, with the game's markup.
  final String? description;
  final StageDetail? detail;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    final description = this.description;
    final values = detail == null
        ? const <(String, String)>[]
        : [
            ('stages.characterLimit', '${detail.options.characterLimit}'),
            ('stages.lifePoint', '${detail.options.maxLifePoint}'),
            (
              'stages.enemyTotal',
              '${detail.enemies.fold(0, (sum, enemy) => sum + enemy.count)}',
            ),
            ('stages.initialCost', '${detail.options.initialCost}'),
            ('stages.maxCost', '${detail.options.maxCost}'),
            ('stages.lastSpawn', formatStageTime(detail.lastSpawnTime)),
          ];
    return _Section(
      title: i18n.t('stages.info'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (values.isNotEmpty) ...[
            RdAutoGrid(
              columns: 3,
              gap: 8,
              children: [
                for (final (key, value) in values)
                  RdInset(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i18n.t(key), style: RdText.small),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: RdText.mono(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (description != null && description.trim().isNotEmpty)
            Text(
              plainStageText(description),
              style: RdText.body.copyWith(height: 1.55),
            ),
        ],
      ),
    );
  }
}

class _RewardsCard extends StatelessWidget {
  const _RewardsCard({
    required this.i18n,
    required this.rewards,
    required this.items,
    required this.operatorNames,
  });

  final NexusI18n i18n;
  final List<StageReward> rewards;
  final Map<String, ItemEntry> items;
  final Map<String, String> operatorNames;

  String _label(StageReward reward) {
    final drop = i18n.t('stages.drop.${reward.dropType}');
    return reward.occPercent == 'ALWAYS' || reward.dropType == 'ONCE'
        ? drop
        : '$drop · ${i18n.t('stages.occ.${reward.occPercent}')}';
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: i18n.t('stages.rewards'),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final reward in rewards) _reward(context, reward),
        ],
      ),
    );
  }

  Widget _reward(BuildContext context, StageReward reward) {
    final item = items[reward.id];
    final operatorName =
        reward.type == 'CHAR' ? operatorNames[reward.id] : null;
    final name = item?.name ?? operatorName ?? reward.id;
    final String? target = item != null
        ? '/items/${reward.id}'
        : operatorName != null
            ? '/operators/${reward.id}'
            : null;
    final icon = operatorName != null
        ? RdPortrait(charId: reward.id, name: name, size: 36, radius: 8)
        : ItemIcon(
            itemId: reward.id,
            iconId: item?.iconId,
            name: name,
            size: 36,
          );
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  color: target == null ? RdColors.text : RdColors.link,
                ),
              ),
              const SizedBox(height: 2),
              Text(_label(reward), style: RdText.small),
            ],
          ),
        ],
      ),
    );
    return Semantics(
      button: target != null,
      label:
          target == null ? null : i18n.t('stages.openReward', {'name': name}),
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: target == null ? null : () => context.push(target),
          child: content,
        ),
      ),
    );
  }
}

/// The stage's enemies: a table (PC) or cards (phones), and the details of
/// the chosen one (archive text, abilities, the stats the table leaves out).
class _EnemiesCard extends StatefulWidget {
  const _EnemiesCard({
    required this.i18n,
    required this.detail,
    required this.immunity,
  });

  final NexusI18n i18n;
  final StageDetail detail;
  final StageImmunityInfo immunity;

  @override
  State<_EnemiesCard> createState() => _EnemiesCardState();
}

class _EnemiesCardState extends State<_EnemiesCard> {
  /// The enemy whose details show; on phones an empty id folds them all.
  String? _selected;

  NexusI18n get i18n => widget.i18n;

  List<StageEnemy> get _enemies =>
      [...widget.detail.enemies]..sort((a, b) => b.count.compareTo(a.count));

  String _range(EnemyStats stats) => stats.rangeRadius <= 0
      ? i18n.t('stages.melee')
      : formatStageDecimal(stats.rangeRadius);

  @override
  Widget build(BuildContext context) {
    final enemies = _enemies;
    final total = enemies.fold(0, (sum, enemy) => sum + enemy.count);
    final compact = context.rdLayout == RdLayout.compact;
    final selectedId = _selected ?? enemies.first.enemyId;
    final selected = enemies.firstWhere(
      (enemy) => enemy.enemyId == selectedId,
      orElse: () => enemies.first,
    );
    return _Section(
      title: i18n.t('stages.enemies'),
      trailing: Text(
        i18n.t('stages.enemiesSummary', {
          'kinds': enemies.length,
          'count': total,
        }),
        style: RdText.small,
      ),
      child: compact
          ? _cards(enemies)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _table(enemies, selected),
                const SizedBox(height: 8),
                Text(i18n.t('stages.enemyHint'), style: RdText.caption),
                const SizedBox(height: 12),
                StageEnemyDetails(
                  i18n: i18n,
                  enemy: selected,
                  immunity: widget.immunity,
                ),
              ],
            ),
    );
  }

  void _select(StageEnemy enemy) => setState(() => _selected = enemy.enemyId);

  Widget _table(List<StageEnemy> enemies, StageEnemy selected) {
    const numeric = TextAlign.right;
    final mono = RdText.mono(fontSize: 13);
    Widget head(String key, {TextAlign align = TextAlign.left}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Text(i18n.t(key), textAlign: align, style: RdText.small),
        );
    Widget cell(StageEnemy enemy, Widget child) => TableRowInkWell(
          onTap: () => _select(enemy),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: child,
          ),
        );
    Widget number(StageEnemy enemy, String text) =>
        cell(enemy, Text(text, textAlign: numeric, style: mono));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 960),
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: const {1: FlexColumnWidth(2.6)},
          children: [
            TableRow(
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: RdColors.border)),
              ),
              children: [
                head('stages.col.index'),
                head('stages.col.enemy'),
                head('stages.col.level'),
                head('stages.col.count', align: numeric),
                head('stages.col.hp', align: numeric),
                head('stages.col.atk', align: numeric),
                head('stages.col.def', align: numeric),
                head('stages.col.res', align: numeric),
                head('stages.col.block', align: numeric),
                head('stages.col.speed', align: numeric),
                head('stages.col.range', align: numeric),
              ],
            ),
            for (final enemy in enemies)
              TableRow(
                decoration: BoxDecoration(
                  color: enemy.enemyId == selected.enemyId
                      ? RdColors.accentSoft
                      : null,
                  border: const Border(
                    bottom: BorderSide(color: RdColors.hairline),
                  ),
                ),
                children: [
                  cell(
                    enemy,
                    Align(
                      alignment: Alignment.centerLeft,
                      child: RdPill(label: enemy.enemyIndex ?? '-'),
                    ),
                  ),
                  cell(
                    enemy,
                    Row(
                      children: [
                        StageEnemyIcon(enemy: enemy, size: 32),
                        const SizedBox(width: 10),
                        Flexible(child: Text(enemy.name, style: RdText.body)),
                      ],
                    ),
                  ),
                  cell(
                    enemy,
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StageLevelPill(
                        i18n: i18n,
                        levelType: enemy.levelType,
                      ),
                    ),
                  ),
                  number(enemy, '${enemy.count}'),
                  number(enemy, formatWholeNumber(enemy.stats.maxHp)),
                  number(enemy, formatWholeNumber(enemy.stats.atk)),
                  number(enemy, formatWholeNumber(enemy.stats.def)),
                  number(enemy, formatStageWhole(enemy.stats.magicResistance)),
                  number(enemy, '${enemy.stats.blockCnt}'),
                  number(enemy, formatStageDecimal(enemy.stats.moveSpeed)),
                  number(enemy, _range(enemy.stats)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _cards(List<StageEnemy> enemies) {
    Widget stat(String key, String value) => Row(
          children: [
            Expanded(child: Text(i18n.t(key), style: RdText.small)),
            Text(value, style: RdText.mono(fontSize: 12)),
          ],
        );
    final open = _selected ?? '';
    return Column(
      children: [
        for (final enemy in enemies)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: RdColors.surface3,
              borderRadius: BorderRadius.circular(RdRadii.inner),
              child: InkWell(
                borderRadius: BorderRadius.circular(RdRadii.inner),
                onTap: () => setState(
                  () => _selected = open == enemy.enemyId ? '' : enemy.enemyId,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          StageEnemyIcon(enemy: enemy, size: 36),
                          const SizedBox(width: 10),
                          if (enemy.enemyIndex != null) ...[
                            RdPill(label: enemy.enemyIndex!),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              enemy.name,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: RdColors.text,
                              ),
                            ),
                          ),
                          if (enemy.levelType != 'NORMAL') ...[
                            StageLevelPill(
                              i18n: i18n,
                              levelType: enemy.levelType,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            '×${enemy.count}',
                            style: RdText.mono(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      RdAutoGrid(
                        columns: 3,
                        gap: 6,
                        children: [
                          stat(
                            'stages.col.hp',
                            formatWholeNumber(enemy.stats.maxHp),
                          ),
                          stat(
                            'stages.col.atk',
                            formatWholeNumber(enemy.stats.atk),
                          ),
                          stat(
                            'stages.col.def',
                            formatWholeNumber(enemy.stats.def),
                          ),
                          stat(
                            'stages.col.res',
                            formatStageWhole(enemy.stats.magicResistance),
                          ),
                          stat(
                            'stages.col.speed',
                            formatStageDecimal(enemy.stats.moveSpeed),
                          ),
                          stat('stages.col.range', _range(enemy.stats)),
                        ],
                      ),
                      if (open == enemy.enemyId) ...[
                        const SizedBox(height: 12),
                        StageEnemyDetails(
                          i18n: i18n,
                          enemy: enemy,
                          immunity: widget.immunity,
                          inset: false,
                        ),
                      ],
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
