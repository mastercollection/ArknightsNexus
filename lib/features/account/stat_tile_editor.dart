import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../operators/operators_list_controller.dart';
import 'stat_tile.dart';
import 'stat_tile_labels.dart';

/// What the editor was closed with.
sealed class StatTileEdit {
  const StatTileEdit();
}

final class StatTileSaved extends StatTileEdit {
  const StatTileSaved(this.tile);

  final StatTile tile;
}

final class StatTileDeleted extends StatTileEdit {
  const StatTileDeleted();
}

/// Picks the conditions of a stat tile; null when closed without a decision.
/// [tile] is the one to change, null for a new one; [others] are the tiles
/// that exist already.
Future<StatTileEdit?> showStatTileEditor(
  BuildContext context, {
  required NexusI18n i18n,
  required StatTileMatcher matcher,
  required List<StatTile> others,
  StatTile? tile,
}) {
  return showRdSheet<StatTileEdit>(
    context: context,
    maxWidth: 640,
    builder: (context) => _StatTileEditor(
      i18n: i18n,
      matcher: matcher,
      others: others,
      tile: tile,
    ),
  );
}

class _StatTileEditor extends StatefulWidget {
  const _StatTileEditor({
    required this.i18n,
    required this.matcher,
    required this.others,
    required this.tile,
  });

  final NexusI18n i18n;
  final StatTileMatcher matcher;
  final List<StatTile> others;
  final StatTile? tile;

  @override
  State<_StatTileEditor> createState() => _StatTileEditorState();
}

class _StatTileEditorState extends State<_StatTileEditor> {
  late StatTile _tile = widget.tile ?? const StatTile();

  NexusI18n get _i18n => widget.i18n;

  OperatorFilterOptions get _options => widget.matcher.options;

  /// Knows the values of a stored tile that [_options] may leave out.
  OperatorFilterOptions get _all => widget.matcher.all;

  void _setFilter(OperatorFilterDimension dimension, Set<String> values) {
    var filters = _tile.filters.withSelection(dimension, values);
    if (dimension == OperatorFilterDimension.profession) {
      // As in the operator list: a class takes its branches with it.
      filters = filters.withSelection(OperatorFilterDimension.subProfession, {
        for (final branch in filters.of(OperatorFilterDimension.subProfession))
          if (values.contains(_all.professionOf(branch))) branch,
      });
    }
    setState(() => _tile = _tile.copyWith(filters: filters));
  }

  /// 0 all, 1 owned, 2 not owned. Who is not owned has no training.
  void _setOwned(int value) {
    final filters = _tile.filters.copyWith(
      owned: () => switch (value) { 1 => true, 2 => false, _ => null },
    );
    setState(
      () => _tile = (value == 2 ? _tile.withoutTraining : _tile)
          .copyWith(filters: filters),
    );
  }

  /// A value only unreleased operators have is not offered: a tile of list
  /// conditions never counts them. One the tile has already is shown last,
  /// with the badge, because its name is the source region's text.
  Widget _list(
    OperatorFilterDimension dimension,
    StatTileLabels labels, {
    bool Function(String value)? where,
  }) {
    final picked = _tile.filters.of(dimension);
    final offered = _options.values[dimension] ?? const <String>[];
    bool isAhead(String value) =>
        _all.unreleasedSourceOf(dimension, value) != null;
    final values = [
      for (final value in offered)
        if (!isAhead(value) &&
            (where == null || where(value) || picked.contains(value)))
          value,
      // Saved in a region that has values this one does not.
      for (final value in picked)
        if (!isAhead(value) && !offered.contains(value)) value,
    ];
    final ahead = [
      for (final value in picked)
        if (isAhead(value)) value,
    ];
    if (values.isEmpty && ahead.isEmpty) {
      return const SizedBox.shrink();
    }
    Map<String, String> named(List<String> values) =>
        {for (final value in values) value: labels.value(dimension, value)};
    void onChanged(Set<String> values) => _setFilter(dimension, values);
    final own =
        _facet(dimension.title(_i18n), named(values), picked, onChanged);
    if (ahead.isEmpty) {
      return own;
    }
    final sources = {
      for (final value in ahead)
        ..._all.unreleasedSourceOf(dimension, value)!.split(' · '),
    }.join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        own,
        UnreleasedBadge(label: unreleasedLabel(_i18n, sources)),
        const SizedBox(height: 8),
        _facet('', named(ahead), picked, onChanged),
      ],
    );
  }

  Widget _facet<T>(
    String label,
    Map<T, String> options,
    Set<T> selected,
    ValueChanged<Set<T>> onChanged, {
    bool single = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: RdFacetChips<T>(
        compact: !RdSheetFrame.isSheet(context),
        facet: RdFacet<T>(
          label: label,
          single: single,
          options: [
            for (final MapEntry(:key, :value) in options.entries)
              RdFacetOption(value: key, label: value),
          ],
          selected: selected,
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = _i18n;
    final sheet = RdSheetFrame.isSheet(context);
    final labels = StatTileLabels(i18n, _all.branchNames);
    final owned = _tile.filters.owned;
    final professions = _tile.filters.of(OperatorFilterDimension.profession);
    Map<int, String> range(int from, int to, String Function(int) label) => {
          for (var value = from; value <= to; value++) value: label(value),
        };

    final conditions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(i18n.t('account.tiles.hint'), style: RdText.caption),
        const SizedBox(height: 14),
        Text(
          i18n.t('account.ownedFilter'),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: RdColors.text3,
          ),
        ),
        const SizedBox(height: 6),
        RdSegmented<int>(
          semanticLabel: i18n.t('account.ownedFilter'),
          height: sheet ? 44 : 36,
          selected: switch (owned) { null => 0, true => 1, false => 2 },
          segments: [
            RdSegment(0, i18n.t('account.ownedFilter.all')),
            RdSegment(
              1,
              i18n.t('account.owned'),
              key: const Key('stat-tile-owned'),
            ),
            RdSegment(
              2,
              i18n.t('account.notOwned'),
              key: const Key('stat-tile-not-owned'),
            ),
          ],
          onChanged: _setOwned,
        ),
        const SizedBox(height: 16),
        _list(OperatorFilterDimension.rarity, labels),
        _list(OperatorFilterDimension.profession, labels),
        if (professions.isNotEmpty ||
            _tile.filters.of(OperatorFilterDimension.subProfession).isNotEmpty)
          _list(
            OperatorFilterDimension.subProfession,
            labels,
            where: (branch) =>
                professions.contains(_options.professionOf(branch)),
          ),
        _list(OperatorFilterDimension.obtain, labels),
        _list(OperatorFilterDimension.module, labels),
        if (owned == false)
          Text(i18n.t('account.tiles.noTraining'), style: RdText.small)
        else ...[
          RdHeading(
            i18n.t('account.tiles.training'),
            description: i18n.t('account.tiles.trainingHint'),
            descriptionStyle: RdText.small,
          ),
          const SizedBox(height: 12),
          _facet<int>(
            i18n.t('account.tiles.elite'),
            range(0, 2, labels.elite),
            _tile.elites,
            (values) => setState(() => _tile = _tile.copyWith(elites: values)),
          ),
          _facet<int>(
            i18n.t('account.tiles.minLevel'),
            {for (final level in statTileLevels) level: labels.level(level)},
            {if (_tile.minLevel case final level?) level},
            (values) => setState(
              () => _tile = _tile.copyWith(minLevel: () => values.firstOrNull),
            ),
            single: true,
          ),
          _facet<int>(
            i18n.t('account.tiles.potential'),
            range(0, 5, labels.potential),
            _tile.potentials,
            (values) =>
                setState(() => _tile = _tile.copyWith(potentials: values)),
          ),
          _facet<int>(
            i18n.t('account.tiles.mastery'),
            range(0, 3, labels.mastery),
            _tile.masteries,
            (values) =>
                setState(() => _tile = _tile.copyWith(masteries: values)),
          ),
          _facet<int>(
            i18n.t('account.tiles.moduleStage'),
            range(0, 3, labels.moduleStage),
            _tile.moduleStages,
            (values) =>
                setState(() => _tile = _tile.copyWith(moduleStages: values)),
          ),
        ],
      ],
    );

    final exists = widget.others.contains(_tile);
    final footer = Row(
      children: [
        Expanded(
          child: Text(
            _tile.isEmpty
                ? i18n.t('account.tiles.pickOne')
                : exists
                    ? i18n.t('account.tiles.exists')
                    : i18n.t('account.tiles.count', {
                        'count': widget.matcher.matches(_tile).length,
                      }),
            key: const Key('stat-tile-count'),
            style: RdText.secondary,
          ),
        ),
        const SizedBox(width: 8),
        if (widget.tile != null) ...[
          RdButton(
            key: const Key('stat-tile-delete'),
            label: i18n.t('account.tiles.delete'),
            variant: RdButtonVariant.danger,
            onPressed: () => Navigator.of(context).pop(const StatTileDeleted()),
          ),
          const SizedBox(width: 8),
        ],
        RdButton(
          key: const Key('stat-tile-save'),
          label: i18n.t('account.tiles.save'),
          variant: RdButtonVariant.primary,
          onPressed: _tile.isEmpty || exists
              ? null
              : () => Navigator.of(context).pop(StatTileSaved(_tile)),
        ),
      ],
    );

    return RdSheetFrame(
      title: i18n.t(
        widget.tile == null ? 'account.tiles.add' : 'account.tiles.edit',
      ),
      closeLabel: i18n.t('common.close'),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(child: SingleChildScrollView(child: conditions)),
          const SizedBox(height: 12),
          footer,
        ],
      ),
    );
  }
}
