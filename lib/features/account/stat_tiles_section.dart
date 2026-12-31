import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../operators/operators_list_controller.dart';
import '../shared/tool_state_persister.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'roster_operators_sheet.dart';
import 'stat_tile.dart';
import 'stat_tile_editor.dart';
import 'stat_tile_labels.dart';

/// The counts a user put together: each tile shows how many operators meet
/// its conditions and opens them.
class StatTilesSection extends ConsumerStatefulWidget {
  const StatTilesSection({required this.compact, super.key});

  final bool compact;

  @override
  ConsumerState<StatTilesSection> createState() => _StatTilesSectionState();
}

class _StatTilesSectionState extends ConsumerState<StatTilesSection> {
  late final ToolStatePersister _persister = ToolStatePersister(
    service: ref.read(userDataServiceProvider),
    toolId: accountToolId,
    snapshot: () => statTilesToJson(_tiles ?? const []),
    onReplaced: () => unawaited(_load()),
    onError: (error, stackTrace) {
      if (mounted) {
        showNexusMessage(context, '$error', type: NexusMessageType.error);
      }
    },
  );

  /// Null until the stored tiles are read.
  List<StatTile>? _tiles;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // An import replaces the stored tiles.
    ref.listenManual(userDataRevisionProvider, (_, __) => unawaited(_load()));
  }

  @override
  void dispose() {
    _persister.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<StatTile> tiles;
    try {
      tiles = statTilesOf(await _persister.load());
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('stat tiles load failed', error, stackTrace);
      tiles = _tiles ?? const [];
    }
    if (mounted) {
      setState(() => _tiles = tiles);
    }
  }

  void _change(List<StatTile> tiles) {
    setState(() => _tiles = tiles);
    _persister.notifyChanged();
    // One tap is one change: nothing to wait for.
    unawaited(_persister.flush());
  }

  Future<void> _add(StatTileMatcher matcher) async {
    final edit = await showStatTileEditor(
      context,
      i18n: ref.read(i18nProvider),
      matcher: matcher,
      others: _tiles ?? const [],
    );
    final tiles = _tiles;
    if (mounted &&
        edit is StatTileSaved &&
        tiles != null &&
        tiles.length < maxStatTiles) {
      _change([...tiles, edit.tile]);
    }
  }

  Future<void> _edit(StatTileMatcher matcher, StatTile tile) async {
    final edit = await showStatTileEditor(
      context,
      i18n: ref.read(i18nProvider),
      matcher: matcher,
      others: [
        for (final other in _tiles ?? const <StatTile>[])
          if (other != tile) other,
      ],
      tile: tile,
    );
    if (!mounted || edit == null) {
      return;
    }
    _change([
      for (final other in _tiles ?? const <StatTile>[])
        if (other != tile)
          other
        else if (edit case StatTileSaved(:final tile))
          tile,
    ]);
  }

  /// Text of the badge of [tile]; null for conditions the region has.
  String? _unreleased(StatTileMatcher matcher, StatTile tile) {
    final source = matcher.unreleasedSourceOf(tile);
    return source == null
        ? null
        : unreleasedLabel(ref.read(i18nProvider), source);
  }

  void _open(StatTileMatcher matcher, StatTile tile, String title) {
    if (matcher.opensList(tile)) {
      context.push(OperatorsListLink.of(filters: tile.filters).location);
      return;
    }
    unawaited(
      showRosterOperatorsSheet(
        context,
        i18n: ref.read(i18nProvider),
        title: title,
        operators: matcher.matches(tile),
        unreleased: _unreleased(matcher, tile),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = widget.compact;
    final matcher = ref.watch(statTileMatcherProvider).valueOrNull;
    final tiles = _tiles;
    if (matcher == null || tiles == null) {
      return const SizedBox.shrink();
    }
    final labels = StatTileLabels(i18n, matcher.all.branchNames);
    final full = tiles.length >= maxStatTiles;
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 12 : 16),
      child: AccountCard(
        compact: compact,
        title: i18n.t('account.tiles.title'),
        description: i18n.t('account.tiles.description'),
        trailing: RdButton(
          key: const Key('stat-tile-add'),
          label: i18n.t('account.tiles.add'),
          icon: Icons.add,
          variant: RdButtonVariant.tonal,
          height: compact ? 44 : 36,
          onPressed: full ? null : () => unawaited(_add(matcher)),
        ),
        children: [
          if (tiles.isEmpty) ...[
            Text(i18n.t('account.tiles.suggestions'), style: RdText.small),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (index, tile) in _suggestions.indexed)
                  RdChip(
                    key: ValueKey('stat-tile-suggestion-$index'),
                    label: labels.of(tile),
                    leading: const Icon(
                      Icons.add,
                      size: 14,
                      color: RdColors.text3,
                    ),
                    height: compact ? 40 : 34,
                    onPressed: () => _change([...tiles, tile]),
                  ),
              ],
            ),
          ] else ...[
            RdAutoGrid(
              minTileWidth: compact ? 150 : 200,
              maxColumns: 5,
              gap: compact ? 8 : 10,
              equalHeight: true,
              children: [
                for (final (index, tile) in tiles.indexed)
                  _Tile(
                    key: ValueKey('stat-tile-$index'),
                    count: matcher.matches(tile).length,
                    label: labels.of(tile),
                    unreleased: _unreleased(matcher, tile),
                    editLabel: i18n.t('account.tiles.edit'),
                    onTap: () => _open(matcher, tile, labels.of(tile)),
                    onEdit: () => unawaited(_edit(matcher, tile)),
                  ),
              ],
            ),
            if (full) ...[
              const SizedBox(height: 8),
              Text(
                i18n.t('account.tiles.full', {'count': maxStatTiles}),
                style: RdText.small,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Offered while there are no tiles.
final _suggestions = [
  const StatTile(
    filters: OperatorFilters(
      selected: {
        OperatorFilterDimension.rarity: {'6'},
      },
    ),
    elites: {2},
  ),
  const StatTile(elites: {2}, minLevel: 90),
  const StatTile(masteries: {3}),
  const StatTile(moduleStages: {3}),
  const StatTile(
    filters: OperatorFilters(
      selected: {
        OperatorFilterDimension.rarity: {'6'},
      },
      owned: false,
    ),
  ),
];

class _Tile extends StatelessWidget {
  const _Tile({
    required this.count,
    required this.label,
    required this.unreleased,
    required this.editLabel,
    required this.onTap,
    required this.onEdit,
    super.key,
  });

  final int count;
  final String label;

  /// Text of the badge when a condition is one only unreleased operators
  /// meet.
  final String? unreleased;
  final String editLabel;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RdColors.surface3,
      borderRadius: BorderRadius.circular(RdRadii.control),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: [
                '$label: $count',
                if (unreleased case final unreleased?) unreleased,
              ].join(', '),
              child: InkWell(onTap: onTap),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The number and the edit button share the first line.
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: SizedBox(
                      height: 32,
                      child: Text(
                        '$count',
                        style: RdText.mono(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                IgnorePointer(
                  child: ExcludeSemantics(
                    child: Text(
                      label,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: RdColors.text2,
                      ),
                    ),
                  ),
                ),
                if (unreleased case final unreleased?) ...[
                  const SizedBox(height: 6),
                  IgnorePointer(
                    child: ExcludeSemantics(
                      child: UnreleasedBadge(label: unreleased, small: true),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: RdIconButton(
              icon: Icons.tune,
              iconSize: 16,
              size: 44,
              filled: false,
              tooltip: editLabel,
              onPressed: onEdit,
            ),
          ),
        ],
      ),
    );
  }
}
