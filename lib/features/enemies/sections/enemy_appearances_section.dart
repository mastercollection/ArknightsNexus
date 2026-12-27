import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../events/events_providers.dart';
import '../../shared/region_async.dart';
import '../../stages/stages_screen.dart';
import '../enemy_appearances.dart';
import '../enemy_mode_links.dart';
import 'enemy_section.dart';

/// The stages an enemy appears in, from the level index joined with the
/// stage list.
const enemyAppearancesSection = EnemySection(
  id: 'appearances',
  titleKey: 'enemies.section.appearances',
  build: _build,
);

/// The level index has the region's own levels: for an enemy of a region
/// ahead a line says why there are none. No level file names some of these
/// enemies, so it does not say that they are in one.
Widget? _build(BuildContext context, EnemySectionData data) =>
    data.ahead != null
        ? Text(
            data.i18n.t('enemies.ahead.stages'),
            key: const Key('enemy-stages-ahead'),
            style: RdText.secondary.copyWith(fontSize: 13),
          )
        : EnemyAppearancesPanel(
            // Another enemy starts with its groups folded again.
            key: ValueKey('enemy-appearances-${data.enemy.enemyId}'),
            i18n: data.i18n,
            enemyId: data.enemy.enemyId,
          );

/// A group with more rows than [_foldedRows] and a few shows only that many
/// until it is opened: common enemies are in over fifty stages.
const _foldedRows = 12;
const _foldSlack = 4;

bool _foldable(int count) => count > _foldedRows + _foldSlack;

/// The stages of one enemy by group (main story, events, ...), with how many
/// of it the fixed waves of each spawn; loads the level index itself.
class EnemyAppearancesPanel extends ConsumerStatefulWidget {
  const EnemyAppearancesPanel({
    required this.i18n,
    required this.enemyId,
    super.key,
  });

  final NexusI18n i18n;
  final String enemyId;

  @override
  ConsumerState<EnemyAppearancesPanel> createState() =>
      _EnemyAppearancesPanelState();
}

class _EnemyAppearancesPanelState extends ConsumerState<EnemyAppearancesPanel> {
  /// The groups shown whole.
  final _open = <AppearanceGroupKind>{};

  /// The modes whose links are all shown.
  final _openModes = <AppearanceMode>{};

  void _retry() {
    // A failed events pack only costs headings, so nothing else asks for it
    // again; it failed for the same reason more often than not.
    if (ref.read(eventsDataProvider).hasError) {
      ref.invalidate(eventsDataOfProvider);
    }
    ref.invalidate(enemyAppearanceIndexOfProvider);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    return ref.watch(enemyAppearanceIndexProvider).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => Text(i18n.t('kit.loading'), style: RdText.muted),
          error: (error, _) => ToolFailureView(
            i18n: i18n,
            error: error,
            layout: RdStateLayout.left,
            onRetry: _retry,
          ),
          data: (index) => _content(index, index.of(widget.enemyId)),
        );
  }

  Widget _content(EnemyAppearanceIndex index, EnemyAppearances appearances) {
    final i18n = widget.i18n;
    final links = ref.watch(enemyModeLinksProvider(widget.enemyId));
    final modes = appearances.modes;
    String modeLabel(AppearanceMode mode) {
      final name = i18n.t('enemies.stages.mode.${mode.name}');
      final count = modes[mode];
      // Some only come where no level names them.
      return count == null
          ? name
          : i18n.t('enemies.stages.modeCount', {'mode': name, 'count': count});
    }

    final unlinked = [
      for (final mode in modes.keys)
        if (!links.containsKey(mode)) mode,
    ];
    final summary = appearances.count > 0
        ? i18n.t('enemies.stages.summary', {'count': appearances.count})
        : modes.isNotEmpty || links.isNotEmpty
            ? i18n.t('enemies.stages.none')
            : i18n.t('enemies.stages.nowhere');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(summary, style: RdText.secondary.copyWith(fontSize: 13)),
        for (final group in appearances.groups)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: _Group(
              key: Key('enemy-stages-${group.kind.name}'),
              i18n: i18n,
              group: group,
              open: _open.contains(group.kind),
              onToggle: () => setState(() {
                if (!_open.remove(group.kind)) {
                  _open.add(group.kind);
                }
              }),
            ),
          ),
        if (modes.isNotEmpty || links.isNotEmpty) ...[
          const SizedBox(height: 18),
          RdHeading(i18n.t('enemies.stages.modes'), fontSize: 14),
          for (final MapEntry(key: mode, value: found) in links.entries) ...[
            const SizedBox(height: 10),
            Text(modeLabel(mode), style: RdText.small),
            const SizedBox(height: 6),
            Wrap(
              key: Key('enemy-stages-links-${mode.name}'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final link in _shownLinks(mode, found))
                  RdChip(
                    label: link.label,
                    height: 40,
                    onPressed: () => context.push(link.path),
                  ),
                if (_foldable(found.length))
                  RdButton(
                    key: Key('enemy-stages-toggle-${mode.name}'),
                    label: _openModes.contains(mode)
                        ? i18n.t('enemies.stages.showLess')
                        : i18n.t(
                            'enemies.stages.showAll',
                            {'count': found.length},
                          ),
                    variant: RdButtonVariant.ghost,
                    height: 40,
                    onPressed: () => setState(() {
                      if (!_openModes.remove(mode)) {
                        _openModes.add(mode);
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (unlinked.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mode in unlinked)
                  RdPill(
                    key: Key('enemy-stages-mode-${mode.name}'),
                    label: modeLabel(mode),
                  ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 14),
        for (final (i, note) in _notes(index, appearances).indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: Text(note, style: RdText.caption),
          ),
      ],
    );
  }

  /// A common enemy is in over twenty Paradox Simulations.
  Iterable<EnemyModeLink> _shownLinks(
    AppearanceMode mode,
    List<EnemyModeLink> links,
  ) =>
      _foldable(links.length) && !_openModes.contains(mode)
          ? links.take(_foldedRows)
          : links;

  /// What the numbers and marks of the list mean, only the ones it has, and
  /// what the list cannot know.
  List<String> _notes(EnemyAppearanceIndex index, EnemyAppearances all) {
    final i18n = widget.i18n;
    final variants = all.variants;
    bool has(AppearanceSpawn spawn) =>
        variants.any((variant) => variant.spawn == spawn);
    bool counts(AppearanceCounting counting) =>
        variants.any((variant) => variant.counting == counting);
    final fixed = [
      if (has(AppearanceSpawn.fixed)) i18n.t('enemies.stages.note.fixed'),
      if (variants.any((variant) => variant.more))
        i18n.t('enemies.stages.note.more'),
    ];
    return [
      if (fixed.isNotEmpty) fixed.join(' '),
      if (has(AppearanceSpawn.possible)) i18n.t('enemies.stages.note.possible'),
      if (has(AppearanceSpawn.listed)) i18n.t('enemies.stages.note.listed'),
      if (variants.any((variant) => variant.maySwap))
        i18n.t('enemies.stages.note.swap'),
      if (counts(AppearanceCounting.notHere))
        i18n.t('enemies.stages.note.notHere'),
      if (counts(AppearanceCounting.onlyHere))
        i18n.t('enemies.stages.note.onlyHere'),
      if (index.missingLevels > 0)
        i18n.t('enemies.stages.note.missing', {'count': index.missingLevels}),
    ];
  }
}

/// One group: its name and count over the rows of its episodes, events or
/// towers.
class _Group extends StatelessWidget {
  const _Group({
    required this.i18n,
    required this.group,
    required this.open,
    required this.onToggle,
    super.key,
  });

  final NexusI18n i18n;
  final AppearanceGroup group;
  final bool open;
  final VoidCallback onToggle;

  String? _zoneTitle(AppearanceZone zone) => switch (zone.closedTower) {
        final number? =>
          i18n.t('enemies.stages.closedTower', {'number': number}),
        null => zone.title,
      };

  @override
  Widget build(BuildContext context) {
    final count = group.count;
    final foldable = _foldable(count);
    final zones =
        foldable && !open ? group.firstRows(_foldedRows) : group.zones;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Flexible(
              child: RdHeading(
                i18n.t('enemies.stages.group.${group.kind.name}'),
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 8),
            RdPill(
              label: i18n.t('enemies.stages.groupCount', {'count': count}),
              fontSize: 11,
            ),
          ],
        ),
        for (final zone in zones) ...[
          if (_zoneTitle(zone) case final title?)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(title, style: RdText.small),
            ),
          const SizedBox(height: 6),
          RdAutoGrid(
            minTileWidth: 250,
            gap: 6,
            children: [
              for (final row in zone.rows) _StageRow(i18n: i18n, row: row),
            ],
          ),
        ],
        if (foldable) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: RdButton(
              key: Key('enemy-stages-toggle-${group.kind.name}'),
              label: open
                  ? i18n.t('enemies.stages.showLess')
                  : i18n.t('enemies.stages.showAll', {'count': count}),
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: onToggle,
            ),
          ),
        ],
      ],
    );
  }
}

/// One operation: code, name and how the enemy comes. It opens the stage;
/// with several variants each has a chip that opens its own.
class _StageRow extends StatelessWidget {
  const _StageRow({required this.i18n, required this.row});

  final NexusI18n i18n;
  final AppearanceRow row;

  void _open(BuildContext context, StageSummary stage) =>
      context.push(StagesScreen.detailPath(stage.stageId));

  @override
  Widget build(BuildContext context) {
    final stage = row.stage;
    final single = row.variants.length == 1 ? row.variants.first : null;
    final label = single == null ? null : _variantLabel(i18n, single);
    // Mostly every variant uses the same level: then it is said once.
    final first = row.variants.first;
    final sameLevel =
        row.variants.every((variant) => variant.level == first.level);
    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stage.code,
          style: RdText.mono(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            stage.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, color: RdColors.text2),
          ),
        ),
        if (sameLevel && first.level > 0) ...[
          const SizedBox(width: 8),
          _LevelPill(_levelLabel(i18n, first)),
        ],
      ],
    );
    return Material(
      color: RdColors.surface3,
      borderRadius: BorderRadius.circular(RdRadii.inner),
      child: InkWell(
        key: Key('enemy-stage-${stage.stageId}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => _open(context, stage),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.centerLeft,
          padding: EdgeInsets.fromLTRB(12, 4, single == null ? 4 : 12, 4),
          // How the enemy comes stands at the end of the line, or under the
          // name where the line is too short for both.
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 4,
              children: [
                Semantics(
                  button: true,
                  label: [
                    i18n.t('stages.openStage', {
                      'code': stage.code,
                      'name': stage.name,
                    }),
                    if (sameLevel && first.level > 0) _levelLabel(i18n, first),
                    if (label != null) label,
                    if (single != null) ...[
                      _spawnLabel(i18n, single),
                      if (_countingLabel(i18n, single) case final counting?)
                        counting,
                    ],
                  ].join(', '),
                  excludeSemantics: true,
                  child: title,
                ),
                if (single != null)
                  ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (label != null) ...[
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RdText.small,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        _SpawnText(i18n: i18n, variant: single),
                        if (_countingLabel(i18n, single) case final counting?)
                          _CountingPill(counting),
                      ],
                    ),
                  )
                else
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final variant in row.variants)
                        _VariantChip(
                          i18n: i18n,
                          variant: variant,
                          showLevel: !sameLevel,
                          onTap: () => _open(context, variant.stage),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VariantChip extends StatelessWidget {
  const _VariantChip({
    required this.i18n,
    required this.variant,
    required this.showLevel,
    required this.onTap,
  });

  final NexusI18n i18n;
  final AppearanceVariant variant;

  /// Whether the variants of the row use different levels of the enemy.
  final bool showLevel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = _variantLabel(i18n, variant) ?? variant.stage.code;
    final level =
        showLevel && variant.level > 0 ? _levelLabel(i18n, variant) : null;
    final compact = context.rdLayout == RdLayout.compact;
    return Semantics(
      button: true,
      label: [
        label,
        if (level != null) level,
        _spawnLabel(i18n, variant),
        if (_countingLabel(i18n, variant) case final counting?) counting,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: RdColors.white5,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        child: InkWell(
          key: Key('enemy-stage-variant-${variant.stage.stageId}'),
          borderRadius: BorderRadius.circular(RdRadii.chip),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 36 : 28),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 12, color: RdColors.text2),
                    ),
                  ),
                  if (level != null) ...[
                    const SizedBox(width: 6),
                    _LevelPill(level),
                  ],
                  const SizedBox(width: 6),
                  _SpawnText(i18n: i18n, variant: variant),
                  if (_countingLabel(i18n, variant) case final counting?)
                    _CountingPill(counting),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "×12", "×12+", "May appear" or "Not in waves", with a "*" where a rule may
/// change it.
class _SpawnText extends StatelessWidget {
  const _SpawnText({required this.i18n, required this.variant});

  final NexusI18n i18n;
  final AppearanceVariant variant;

  @override
  Widget build(BuildContext context) {
    return Text(
      _spawnLabel(i18n, variant),
      style: variant.spawn == AppearanceSpawn.fixed
          ? RdText.mono(fontSize: 13, fontWeight: FontWeight.w700)
          : RdText.small,
    );
  }
}

/// Marks a stage that uses a reinforced level of the enemy.
class _LevelPill extends StatelessWidget {
  const _LevelPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => RdPill(
        label: label,
        color: RdColors.warningFill,
        textColor: RdColors.warningText,
        fontSize: 11,
      );
}

String? _variantLabel(NexusI18n i18n, AppearanceVariant variant) =>
    switch (variant) {
      AppearanceVariant(:final difficulty?) => i18n.t(difficulty.labelKey),
      AppearanceVariant(:final trial?) =>
        i18n.t('enemies.stages.trial.${trial.name}'),
      AppearanceVariant(:final map?) =>
        i18n.t('enemies.stages.map', {'number': map}),
      _ => variant.label,
    };

String _levelLabel(NexusI18n i18n, AppearanceVariant variant) =>
    i18n.t('enemies.level.reinforced', {'level': variant.level});

/// [_countingLabel] after the number it is about, darker than the row.
class _CountingPill extends StatelessWidget {
  const _CountingPill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: RdPill(label: label, color: RdColors.bg, fontSize: 11),
      );
}

/// "Not counted" or "Counted", where the level says otherwise than the enemy's
/// own page.
String? _countingLabel(NexusI18n i18n, AppearanceVariant variant) =>
    switch (variant.counting) {
      final counting? => i18n.t('enemies.stages.counting.${counting.name}'),
      null => null,
    };

String _spawnLabel(NexusI18n i18n, AppearanceVariant variant) =>
    switch (variant.spawn) {
      AppearanceSpawn.fixed => '×${variant.count}${variant.more ? '+' : ''}',
      AppearanceSpawn.possible => i18n.t('enemies.stages.possible'),
      AppearanceSpawn.listed => i18n.t('enemies.stages.listed'),
    } +
    (variant.maySwap ? '*' : '');
