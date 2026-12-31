import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import '../shared/operator_search.dart';
import '../shared/region_operator_counts.dart';
import 'operators_common.dart';
import 'operators_list_controller.dart';

/// Rebuilds the caller for what the filter widgets show: the filters and
/// their counts, the option lists, the open groups and the unreleased
/// preference (the list filters again when it changes, which moves the
/// revision). Paging the list (`loadMore`) changes none of them.
///
/// The selector reads fields only: the controller's getters that look at
/// other providers cannot run inside one.
OperatorsListController _watchFilters(WidgetRef ref) {
  ref.watch(
    operatorsListControllerProvider.select(
      (list) => (
        list.revision,
        list.options,
        list.openFilterGroups.fold(0, (mask, d) => mask | (1 << d.index)),
        Object.hashAll(list.openAffiliations),
      ),
    ),
  );
  return ref.read(operatorsListControllerProvider);
}

/// Inline search box of the long option lists (38px).
class _MiniSearch extends StatelessWidget {
  const _MiniSearch({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.height = 38,
    this.background = RdColors.field,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final double height;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(RdRadii.small),
        border: Border.all(color: RdColors.line3),
      ),
      child: RdFieldSemantics(
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          style: const TextStyle(fontSize: 13, color: RdColors.text),
          cursorColor: RdColors.accent,
          textAlignVertical: TextAlignVertical.center,
          decoration: rdBoxedInput(
            height: height,
            left: 32,
            right: 10,
            icon: const Padding(
              padding: EdgeInsets.only(left: 10),
              child: Icon(Icons.search, size: 14, color: RdColors.muted),
            ),
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 13,
              color: RdColors.placeholder,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Options of one group
// ---------------------------------------------------------------------------

/// The options of one filter group: chips with the number of operators each
/// would list, the branches of the picked professions under the profession
/// chips, and the affiliations as a nation > group > team tree.
///
/// The sidebar groups, the all-filters sheet and the one-group sheets of the
/// phone chip row all show this.
class OperatorFilterOptionsView extends ConsumerStatefulWidget {
  const OperatorFilterOptionsView({
    required this.dimension,
    this.sheet = false,
    super.key,
  });

  final OperatorFilterDimension dimension;

  /// Inside a sheet: touch-sized chips and rows, taller scroll boxes.
  final bool sheet;

  @override
  ConsumerState<OperatorFilterOptionsView> createState() =>
      _OperatorFilterOptionsViewState();
}

class _OperatorFilterOptionsViewState
    extends ConsumerState<OperatorFilterOptionsView> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  String get _needle => _query.text.trim().toLowerCase();

  RdFacet<String> _facet(
    OperatorsListController list,
    OperatorFilterDimension dimension,
    Iterable<OperatorFilterOption> options, {
    String label = '',
  }) {
    return RdFacet<String>(
      label: label,
      options: [
        for (final option in options)
          RdFacetOption(
            value: option.value,
            label: option.label,
            count: option.count,
          ),
      ],
      selected: list.filters.of(dimension),
      onChanged: (values) => list.setFilterValues(dimension, values),
    );
  }

  /// The chips of [options]. Values only unreleased operators have come
  /// after the region's own, under the unreleased badge: their names are
  /// the source region's text.
  Widget _optionChips(
    OperatorsListController list,
    NexusI18n i18n,
    OperatorFilterDimension dimension,
    List<OperatorFilterOption> options, {
    String label = '',
  }) {
    final compact = !widget.sheet;
    final own = [
      for (final option in options)
        if (option.unreleasedSource == null) option,
    ];
    if (own.length == options.length) {
      return RdFacetChips(
        facet: _facet(list, dimension, own, label: label),
        compact: compact,
      );
    }
    final ahead = [
      for (final option in options)
        if (option.unreleasedSource != null) option,
    ];
    final sources = {
      for (final option in ahead) ...option.unreleasedSource!.split(' · '),
    }.join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (own.isNotEmpty || label.isNotEmpty) ...[
          RdFacetChips(
            facet: _facet(list, dimension, own, label: label),
            compact: compact,
          ),
          SizedBox(height: compact ? 8 : 10),
        ],
        UnreleasedBadge(label: unreleasedLabel(i18n, sources)),
        SizedBox(height: compact ? 6 : 8),
        RdFacetChips(
          facet: _facet(list, dimension, ahead),
          compact: compact,
        ),
      ],
    );
  }

  Widget _search(NexusI18n i18n) {
    return _MiniSearch(
      controller: _query,
      height: widget.sheet ? 44 : 36,
      background: widget.sheet ? RdColors.sheetOption : RdColors.field,
      hint: i18n.t('rd.operators.filter.search', {
        'title': widget.dimension.title(i18n),
      }),
      onChanged: (_) => setState(() {}),
    );
  }

  Widget _chips(OperatorsListController list, NexusI18n i18n) {
    final dimension = widget.dimension;
    final needle = _needle;
    final options = [
      for (final option in list.filterOptions(dimension, i18n))
        if (!dimension.searchable ||
            needle.isEmpty ||
            option.selected ||
            option.label.toLowerCase().contains(needle))
          option,
    ];
    final Widget chips = options.isEmpty
        ? Text(i18n.t('rd.operators.filter.noMatch'), style: RdText.muted)
        : _optionChips(list, i18n, dimension, options);
    if (!dimension.searchable) {
      return chips;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _search(i18n),
        const SizedBox(height: 8),
        // Dozens of terms: a box of its own instead of a long panel.
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.sheet ? 280 : 216),
          child: SingleChildScrollView(child: chips),
        ),
      ],
    );
  }

  /// Profession chips, then the branches of each picked profession.
  Widget _professions(OperatorsListController list, NexusI18n i18n) {
    final professions =
        list.filterOptions(OperatorFilterDimension.profession, i18n);
    final byProfession = <String?, List<OperatorFilterOption>>{};
    for (final branch
        in list.filterOptions(OperatorFilterDimension.subProfession, i18n)) {
      byProfession.putIfAbsent(branch.parent, () => []).add(branch);
    }
    final gap = widget.sheet ? 14.0 : 10.0;

    Widget branches(String key, String label, List<OperatorFilterOption> of) {
      return Padding(
        key: ValueKey('operators-filter-branches-$key'),
        padding: EdgeInsets.only(top: gap),
        child: _optionChips(
          list,
          i18n,
          OperatorFilterDimension.subProfession,
          of,
          label: label,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RdFacetChips(
          facet: _facet(list, OperatorFilterDimension.profession, professions),
          compact: !widget.sheet,
        ),
        if (byProfession.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: gap),
            child: Text(
              i18n.t('rd.operators.list2.branch.hint'),
              style: RdText.small,
            ),
          ),
        for (final profession in professions)
          if (byProfession[profession.value] case final of?)
            branches(
              profession.value,
              i18n.t('rd.operators.list2.branch.of', {
                'profession': profession.label,
              }),
              of,
            ),
        // A branch from a link that no profession of the list has.
        if (byProfession[null] case final of?)
          branches(
            'other',
            OperatorFilterDimension.subProfession.title(i18n),
            of,
          ),
      ],
    );
  }

  /// Nations with their groups and teams folded under them; a search lists
  /// the matches flat.
  Widget _affiliations(OperatorsListController list, NexusI18n i18n) {
    final all = list.filterOptions(OperatorFilterDimension.affiliation, i18n);
    final needle = _needle;
    final searching = needle.isNotEmpty;
    final List<OperatorFilterOption> rows;
    if (searching) {
      rows = [
        for (final option in all)
          if (option.selected || option.label.toLowerCase().contains(needle))
            option,
      ];
    } else {
      // A picked group or team keeps the nodes above it open, so a
      // selection is never out of sight.
      final parents = {for (final option in all) option.value: option.parent};
      final open = {...list.openAffiliations};
      for (final option in all) {
        if (option.selected) {
          for (var up = option.parent; up != null; up = parents[up]) {
            open.add(up);
          }
        }
      }
      final shown = <String>{};
      rows = [];
      for (final option in all) {
        final parent = option.parent;
        if (parent == null ||
            (shown.contains(parent) && open.contains(parent))) {
          shown.add(option.value);
          rows.add(option);
        }
      }
    }
    final rowHeight = widget.sheet ? 44.0 : 34.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _search(i18n),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          Text(i18n.t('rd.operators.filter.noMatch'), style: RdText.muted)
        else
          ConstrainedBox(
            constraints: BoxConstraints(
              // Half a row peeks out when the box scrolls.
              maxHeight: rowHeight * (widget.sheet ? 7.5 : 8.5),
            ),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemExtent: rowHeight,
              itemCount: rows.length,
              itemBuilder: (context, index) {
                final option = rows[index];
                final isOpen =
                    !searching && list.openAffiliations.contains(option.value);
                return _AffiliationRow(
                  key: ValueKey('operators-filter-affiliation-${option.value}'),
                  option: option,
                  depth: searching ? 0 : option.depth,
                  open: isOpen,
                  toggleLabel: option.hasChildren && !searching
                      ? i18n.t(
                          isOpen
                              ? 'rd.operators.list2.affiliation.collapse'
                              : 'rd.operators.list2.affiliation.expand',
                          {'name': option.label},
                        )
                      : null,
                  onToggleOpen: () => list.toggleAffiliationOpen(option.value),
                  onTap: () => list.toggleFilterValue(
                    OperatorFilterDimension.affiliation,
                    option.value,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final list = _watchFilters(ref);
    final dimension = widget.dimension;
    final notes = [
      if (dimension.matchAll) i18n.t('rd.operators.filter.multiNote'),
      if (dimension.derived) i18n.t('rd.operators.list2.mechanics.note'),
      // The kind is the branch's, not read from each skill.
      if (dimension == OperatorFilterDimension.damage)
        i18n.t('rd.operators.list2.damage.note'),
    ];
    return Column(
      key: ValueKey('operators-filter-options-${dimension.keyName}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final note in notes) ...[
          Text(note, style: RdText.small),
          const SizedBox(height: 8),
        ],
        switch (dimension) {
          OperatorFilterDimension.profession => _professions(list, i18n),
          OperatorFilterDimension.affiliation => _affiliations(list, i18n),
          _ => _chips(list, i18n),
        },
      ],
    );
  }
}

/// One line of the affiliation tree: an expand arrow for a node with groups
/// or teams under it, the name and the number of operators.
class _AffiliationRow extends StatelessWidget {
  const _AffiliationRow({
    required this.option,
    required this.depth,
    required this.open,
    required this.toggleLabel,
    required this.onToggleOpen,
    required this.onTap,
    super.key,
  });

  final OperatorFilterOption option;
  final int depth;
  final bool open;

  /// Label of the expand arrow; null for a node without one.
  final String? toggleLabel;
  final VoidCallback onToggleOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final selected = option.selected;
    final toggleLabel = this.toggleLabel;
    final dimmed = option.count == 0 && !selected;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? RdColors.accentSoft : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.chip),
          side: BorderSide(
            color: selected ? RdColors.accentLine : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 14.0 * depth),
            if (toggleLabel != null)
              Semantics(
                button: true,
                expanded: open,
                label: toggleLabel,
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey(
                    'operators-filter-affiliation-toggle-${option.value}',
                  ),
                  onTap: onToggleOpen,
                  child: SizedBox(
                    width: 30,
                    child: AnimatedRotation(
                      turns: open ? 0.25 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: const Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: RdColors.text3,
                      ),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(width: 30),
            Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                              color: selected
                                  ? RdColors.accentText
                                  : RdColors.text2,
                            ),
                          ),
                        ),
                        if (option.unreleasedSource case final source?) ...[
                          const SizedBox(width: 6),
                          UnreleasedBadge(label: source, small: true),
                        ],
                        const SizedBox(width: 8),
                        Text(
                          '${option.count}',
                          style: TextStyle(
                            fontSize: 12,
                            color:
                                selected ? RdColors.accentText : RdColors.text3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    // Nothing matches it with the other filters; it stays where it was.
    return dimmed ? Opacity(opacity: 0.45, child: row) : row;
  }
}

// ---------------------------------------------------------------------------
// The groups (PC sidebar and the all-filters sheet)
// ---------------------------------------------------------------------------

/// Every filter of the list: the favourites and ownership filters, one
/// collapsible group per dimension that has options, and the switch for
/// unreleased operators.
class OperatorFilterGroups extends ConsumerWidget {
  const OperatorFilterGroups({this.sheet = false, super.key});

  /// Inside a sheet: touch-sized options.
  final bool sheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final list = _watchFilters(ref);
    final hasAccount = ref.watch(accountProfileProvider).valueOrNull != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OperatorFavoritesChip(height: sheet ? 40 : 32),
          ),
        ),
        if (hasAccount)
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: OperatorOwnedFilter(),
          ),
        for (final dimension in operatorFilterGroups)
          if (list.options.allValues(dimension).isNotEmpty)
            _FilterGroup(
              key: ValueKey('operators-filter-group-${dimension.keyName}'),
              title: dimension.title(i18n),
              open: list.openFilterGroups.contains(dimension),
              // The long lists show how many options they hold, or the
              // picked value(s) while folded.
              badge: list.shownFilterValue(dimension, i18n) ??
                  (dimension.searchable
                      ? formatWholeNumber(
                          list.options.allValues(dimension).length,
                        )
                      : null),
              badgeSelected: list.shownFilterValue(dimension, i18n) != null,
              onToggle: () => list.toggleFilterGroup(dimension),
              child: OperatorFilterOptionsView(
                dimension: dimension,
                sheet: sheet,
              ),
            ),
        if (list.offersReserve)
          _FilterSwitch(
            key: const Key('operators-filter-reserve'),
            label: i18n.t('rd.operators.list2.reserve'),
            note: i18n.t('rd.operators.list2.reserve.note'),
            value: list.filters.reserve,
            onChanged: list.toggleReserve,
          ),
        // It stores the app-wide preference, which its note says.
        if (list.options.hasUnreleased)
          _FilterSwitch(
            key: const Key('operators-filter-hide-unreleased'),
            label: i18n.t('rd.operators.filter.showUnreleased'),
            note: [
              i18n.t('rd.operators.filter.unreleasedNote', {
                'source': list.options.unreleasedSources.join(' · '),
                'count': formatWholeNumber(list.options.unreleasedCount),
              }),
              i18n.t('rd.operators.list2.unreleased.global'),
            ].join('\n'),
            value: !list.hideUnreleased,
            onChanged: list.toggleHideUnreleased,
          ),
      ],
    );
  }
}

/// PC filter sidebar: the page title over the filter panel.
class OperatorsFilterSidebar extends ConsumerWidget {
  const OperatorsFilterSidebar({super.key});

  /// Wider than the 240px of the first design: the chips carry counts.
  static const width = 272.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final list = _watchFilters(ref);
    return Container(
      color: RdColors.surface1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Semantics(
              header: true,
              child: Text(
                i18n.t('operatorsList.topBar.title'),
                style: RdText.pageTitle,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: RdFilterPanel(
                resetLabel: i18n.t('operatorsList.filters.reset'),
                onReset: list.clearFilters,
                activeCount: list.filters.activeCount,
                children: const [OperatorFilterGroups()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One collapsible group: a 40px header (title, badge, chevron) over its
/// options.
class _FilterGroup extends StatelessWidget {
  const _FilterGroup({
    required this.title,
    required this.open,
    required this.onToggle,
    required this.child,
    this.badge,
    this.badgeSelected = false,
    super.key,
  });

  final String title;
  final bool open;
  final VoidCallback onToggle;
  final Widget child;

  /// Option count or the selected value, next to the title.
  final String? badge;
  final bool badgeSelected;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RdColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              borderRadius: BorderRadius.circular(RdRadii.control),
              onTap: onToggle,
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.sectionTitle,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeSelected
                                  ? RdColors.accentSoft
                                  : RdColors.surface3,
                              borderRadius: BorderRadius.circular(RdRadii.chip),
                            ),
                            child: Text(
                              badge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: badgeSelected
                                  ? const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: RdColors.accentText,
                                    )
                                  : RdText.mono(
                                      fontSize: 12,
                                      color: RdColors.text2,
                                    ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: open ? 0.5 : 0,
                        duration: const Duration(milliseconds: 150),
                        child: const Icon(
                          Icons.keyboard_arrow_down,
                          size: 18,
                          color: RdColors.text3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// A switch at the end of the filter groups that adds a strip to the list
/// (operators nobody can obtain, unreleased ones), with a note under its
/// label.
class _FilterSwitch extends StatelessWidget {
  const _FilterSwitch({
    required this.label,
    required this.note,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String note;
  final bool value;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RdColors.hairline)),
      ),
      child: Semantics(
        toggled: value,
        button: true,
        label: label,
        hint: note,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onChanged,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: RdColors.text,
                        ),
                      ),
                      Text(note, style: RdText.small),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 36,
                  height: 20,
                  padding: const EdgeInsets.all(2),
                  alignment:
                      value ? Alignment.centerRight : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: value ? RdColors.accent : RdColors.surface3,
                    borderRadius: BorderRadius.circular(RdRadii.pill),
                    border: value ? null : Border.all(color: RdColors.border),
                  ),
                  child: Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: value ? RdColors.onAccent : RdColors.text3,
                      shape: BoxShape.circle,
                    ),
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

/// "즐겨찾기만": lists only the operators marked with a star.
class OperatorFavoritesChip extends ConsumerWidget {
  const OperatorFavoritesChip({this.height = 32, super.key});

  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final on = ref.watch(
      operatorsListControllerProvider.select(
        (list) => list.filters.favoritesOnly,
      ),
    );
    return RdChip(
      key: const Key('operators-filter-favorites'),
      label: i18n.t('rd.operators.list2.favoritesOnly'),
      selected: on,
      height: height,
      leading: Icon(
        on ? Icons.star_rounded : Icons.star_border_rounded,
        size: 16,
        color: on ? RdColors.rarity : RdColors.text3,
      ),
      onPressed: ref.read(operatorsListControllerProvider).toggleFavoritesOnly,
    );
  }
}

// ---------------------------------------------------------------------------
// Phone: chip row and sheets
// ---------------------------------------------------------------------------

/// The chip row of the narrow layouts: reset, the search chip (tap clears
/// the search), favourites, one chip per group (tap opens its sheet), the
/// ownership filter and the switches for the operators nobody can obtain and
/// the unreleased ones.
class OperatorsFilterChipRow extends ConsumerWidget {
  const OperatorsFilterChipRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final list = _watchFilters(ref);
    final filters = list.filters;
    final query = filters.query.trim();
    final hasAccount = ref.watch(accountProfileProvider).valueOrNull != null;
    // Board chips are 30-32px; phones keep 40px touch targets.
    final chipHeight = context.rdLayout == RdLayout.compact ? 40.0 : 32.0;

    Widget pill({
      Key? key,
      required String label,
      required bool on,
      required VoidCallback onTap,
      String? mark,
      String? semanticLabel,
    }) {
      return Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: semanticLabel != null,
        child: RdChip(
          key: key,
          label: label,
          selected: on,
          height: chipHeight,
          onPressed: onTap,
          trailing: mark == null
              ? null
              : Text(
                  mark,
                  style: TextStyle(
                    fontSize: 11,
                    color: on ? RdColors.text : RdColors.secondary,
                  ),
                ),
        ),
      );
    }

    final chips = <Widget>[
      if (filters.hasDimension)
        pill(
          key: const Key('operators-filter-chip-reset'),
          label: i18n.t('rd.operators.filter.resetShort'),
          on: false,
          onTap: list.clearFilters,
        ),
      if (query.isNotEmpty)
        pill(
          label: i18n.t('rd.operators.chip.query', {'value': query}),
          on: true,
          mark: '✕',
          semanticLabel:
              i18n.t('rd.operators.chip.clearQuery', {'value': query}),
          onTap: () => list.setQuery(''),
        ),
      OperatorFavoritesChip(height: chipHeight),
      for (final dimension in operatorFilterGroups)
        if (list.options.allValues(dimension).isNotEmpty)
          Builder(
            builder: (context) {
              final title = dimension.title(i18n);
              final value = list.shownFilterValue(dimension, i18n);
              final label = value == null ? title : '$title: $value';
              return pill(
                key: Key('operators-filter-${dimension.keyName}'),
                label: label,
                on: value != null,
                mark: '▾',
                semanticLabel: label,
                onTap: () => showOperatorFilterSheet(context, dimension),
              );
            },
          ),
      if (hasAccount)
        pill(
          key: const Key('operators-filter-owned'),
          label: switch (filters.owned) {
            null => i18n.t('account.ownedFilter'),
            true => i18n.t('account.owned'),
            false => i18n.t('account.notOwned'),
          },
          on: filters.owned != null,
          mark: filters.owned == false ? '✕' : '▾',
          onTap: list.cycleOwned,
        ),
      if (list.offersReserve)
        pill(
          key: const Key('operators-filter-reserve'),
          label: i18n.t('rd.operators.list2.reserve'),
          on: filters.reserve,
          mark: filters.reserve ? '✕' : null,
          onTap: list.toggleReserve,
        ),
      if (list.options.hasUnreleased)
        pill(
          key: const Key('operators-filter-hide-unreleased'),
          label: i18n.t('rd.operators.filter.hideUnreleased'),
          on: list.hideUnreleased,
          mark: list.hideUnreleased ? '✕' : null,
          onTap: list.toggleHideUnreleased,
        ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(spacing: 6, children: chips),
    );
  }
}

/// The "all filters" sheet: the same groups as the PC sidebar, with the
/// reset button under them.
Future<void> showOperatorFiltersSheet(BuildContext context) {
  final i18n = ProviderScope.containerOf(context).read(i18nProvider);
  return showRdFilterSheet(
    context,
    title: i18n.t('operatorsList.filters.title'),
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final list = _watchFilters(ref);
        return RdFilterPanel(
          key: const Key('operators-filters-sheet'),
          resetLabel: i18n.t('operatorsList.filters.reset'),
          onReset: list.clearFilters,
          activeCount: list.filters.activeCount,
          children: const [OperatorFilterGroups(sheet: true)],
        );
      },
    ),
  );
}

/// Sheet of one filter group. Picks apply as they are made; the button
/// under them closes the sheet.
Future<void> showOperatorFilterSheet(
  BuildContext context,
  OperatorFilterDimension dimension,
) {
  return showRdSheet<void>(
    context: context,
    builder: (sheetContext) => _DimensionSheet(dimension: dimension),
  );
}

class _DimensionSheet extends ConsumerWidget {
  const _DimensionSheet({required this.dimension});

  final OperatorFilterDimension dimension;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final list = _watchFilters(ref);
    final selectedCount = list.filters.of(dimension).length +
        (dimension == OperatorFilterDimension.profession
            ? list.filters.of(OperatorFilterDimension.subProfession).length
            : 0);
    return RdSheetFrame(
      title: dimension.title(i18n),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: OperatorFilterOptionsView(
                dimension: dimension,
                sheet: true,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            spacing: 8,
            children: [
              RdButton(
                key: const Key('operators-filter-sheet-clear'),
                label: i18n.t('rd.operators.filter.clearSelection'),
                variant: RdButtonVariant.ghost,
                height: 48,
                onPressed: selectedCount > 0
                    ? () => list.clearFilterDimension(dimension)
                    : null,
              ),
              Expanded(
                child: RdButton(
                  key: const Key('operators-filter-sheet-apply'),
                  label: selectedCount > 0
                      ? i18n.t('rd.operators.filter.apply', {
                          'count': selectedCount,
                        })
                      : i18n.t('common.close'),
                  variant: RdButtonVariant.primary,
                  height: 48,
                  expand: true,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// All / owned / not owned of the imported account; nothing without one.
class OperatorOwnedFilter extends ConsumerWidget {
  const OperatorOwnedFilter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(accountProfileProvider).valueOrNull == null) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    final owned = ref.watch(
      operatorsListControllerProvider.select((list) => list.filters.owned),
    );
    final list = ref.read(operatorsListControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          i18n.t('account.ownedFilter'),
          style: const TextStyle(fontSize: 12, color: RdColors.text3),
        ),
        const SizedBox(height: 6),
        RdSegmented<int>(
          key: const Key('operators-filter-owned-segments'),
          semanticLabel: i18n.t('account.ownedFilter'),
          height: 36,
          selected: owned == null ? 0 : (owned ? 1 : 2),
          segments: [
            RdSegment(0, i18n.t('account.ownedFilter.all')),
            RdSegment(1, i18n.t('account.owned')),
            RdSegment(2, i18n.t('account.notOwned')),
          ],
          onChanged: (value) => list.filters = list.filters.copyWith(
            owned: () => switch (value) {
              1 => true,
              2 => false,
              _ => null,
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Sort
// ---------------------------------------------------------------------------

/// What the sort widgets show; changes with the order, its direction and
/// the account (which adds an order).
(OperatorSort, bool) _watchSort(WidgetRef ref) {
  ref.watch(accountProfileProvider.select((account) => account.valueOrNull));
  return ref.watch(
    operatorsListControllerProvider.select(
      (list) => (list.sort, list.sortAscending),
    ),
  );
}

String _directionLabel(NexusI18n i18n, bool ascending) => i18n.t(
      ascending
          ? 'rd.operators.list2.sort.ascending'
          : 'rd.operators.list2.sort.descending',
    );

/// The PC sort control: a dropdown of the orders and the direction toggle.
class OperatorsSortControl extends ConsumerWidget {
  const OperatorsSortControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final (sort, ascending) = _watchSort(ref);
    final list = ref.read(operatorsListControllerProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        RdSelect<OperatorSort>(
          key: const Key('operators-sort'),
          label: i18n.t('rd.operators.list2.sort.title'),
          value: sort,
          height: 32,
          shrinkWrap: true,
          options: [
            for (final option in list.sortOptions)
              RdSelectOption(option, option.label(i18n)),
          ],
          onChanged: list.setSort,
        ),
        RdIconButton(
          key: const Key('operators-sort-direction'),
          icon: ascending ? Icons.arrow_upward : Icons.arrow_downward,
          tooltip: i18n.t('rd.operators.list2.sort.direction', {
            'value': _directionLabel(i18n, ascending),
          }),
          size: 32,
          iconSize: 16,
          onPressed: list.toggleSortDirection,
        ),
      ],
    );
  }
}

/// The sort button of the narrow layouts; opens [showOperatorSortSheet].
class OperatorsSortButton extends ConsumerWidget {
  const OperatorsSortButton({this.size = 44, this.filled = true, super.key});

  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final (sort, ascending) = _watchSort(ref);
    return RdIconButton(
      key: const Key('operators-sort-button'),
      icon: Icons.swap_vert,
      tooltip: '${i18n.t('rd.operators.list2.sort.title')}: '
          '${sort.label(i18n)}, ${_directionLabel(i18n, ascending)}',
      size: size,
      filled: filled,
      // Lit while the list is not in its own order.
      active: sort != OperatorSort.release || ascending,
      onPressed: () => showOperatorSortSheet(context),
    );
  }
}

/// The orders and the direction as a sheet.
Future<void> showOperatorSortSheet(BuildContext context) {
  return showRdSheet<void>(
    context: context,
    builder: (sheetContext) => const _SortSheet(),
  );
}

class _SortSheet extends ConsumerWidget {
  const _SortSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final (sort, ascending) = _watchSort(ref);
    final list = ref.read(operatorsListControllerProvider);
    return RdSheetFrame(
      title: i18n.t('rd.operators.list2.sort.title'),
      child: Column(
        key: const Key('operators-sort-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          RdFacetChips<OperatorSort>(
            facet: RdFacet(
              label: '',
              single: true,
              options: [
                for (final option in list.sortOptions)
                  RdFacetOption(value: option, label: option.label(i18n)),
              ],
              selected: {sort},
              // A tap on the chosen order keeps it.
              onChanged: (values) => list.setSort(values.firstOrNull ?? sort),
            ),
          ),
          RdSegmented<bool>(
            key: const Key('operators-sort-direction'),
            semanticLabel: i18n.t('rd.operators.list2.sort.direction', {
              'value': _directionLabel(i18n, ascending),
            }),
            selected: ascending,
            segments: [
              RdSegment(false, _directionLabel(i18n, false)),
              RdSegment(true, _directionLabel(i18n, true)),
            ],
            onChanged: (value) {
              if (value != list.sortAscending) {
                list.toggleSortDirection();
              }
            },
          ),
          if (sort.isStat)
            Text(
              i18n.t('rd.operators.list2.sort.statNote'),
              style: RdText.small,
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Search with suggestions
// ---------------------------------------------------------------------------

/// The list's search box. While it has focus a dropdown suggests what the
/// text names: operators (opened by [onOpenOperator]), then classes,
/// branches, tags, status terms and factions (picked as filters), then
/// skills and talents (searched by name).
///
/// The arrow keys mark a line and Enter picks it. Until an arrow key is used
/// no line is marked, and Enter keeps the text as the search. Escape closes
/// the dropdown.
class OperatorsSearchField extends ConsumerStatefulWidget {
  const OperatorsSearchField({
    required this.onOpenOperator,
    this.height = 44,
    this.showCount = false,
    super.key,
  });

  final ValueChanged<OperatorSummary> onOpenOperator;
  final double height;

  /// Shows "415명 · 미실장 17명" at the end of the field.
  final bool showCount;

  @override
  ConsumerState<OperatorsSearchField> createState() =>
      _OperatorsSearchFieldState();
}

class _OperatorsSearchFieldState extends ConsumerState<OperatorsSearchField> {
  late final TextEditingController _search;
  late final FocusNode _focus;

  /// The lines of the dropdown, and which of them the arrow keys marked.
  List<OperatorSuggestion> _lines = const [];
  final _marked = ValueNotifier<int?>(null);

  /// The dropdown is on the screen: it closes on Escape although it has
  /// lines.
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: ref.read(operatorsListControllerProvider).filters.query,
    );
    // Asked before the shortcuts of [RawAutocomplete], which marks the first
    // line by itself and would pick it.
    _focus = FocusNode(onKeyEvent: _handleKey);
  }

  @override
  void dispose() {
    _marked.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final composing = _search.value.composing;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isShiftPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed ||
        // The keys belong to the input method while it composes a word.
        (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    final marked = _marked.value;
    final last = _lines.length - 1;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown when _lines.isNotEmpty:
        _marked.value = marked == null ? 0 : math.min(marked + 1, last);
        // Closed by Escape: [RawAutocomplete] opens it again.
        return _open ? KeyEventResult.handled : KeyEventResult.ignored;
      case LogicalKeyboardKey.arrowUp when _open:
        // Above the first line is the text itself.
        _marked.value = marked == null || marked == 0 ? null : marked - 1;
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageDown when _open:
        _marked.value = last;
        return KeyEventResult.handled;
      case LogicalKeyboardKey.pageUp when _open:
        _marked.value = 0;
        return KeyEventResult.handled;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when _open && marked != null && marked <= last:
        if (event is KeyDownEvent) {
          _pick(_lines[marked]);
        }
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        // Without this the key would go back a page (as it does app-wide): it
        // closes the lines first, then leaves the field.
        if (_open) {
          Actions.maybeInvoke(node.context!, const DismissIntent());
        } else {
          node.unfocus();
        }
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  void _pick(OperatorSuggestion suggestion) {
    // The pick answers the question; the dropdown goes away with the focus.
    _focus.unfocus();
    final operator = suggestion.operator;
    if (suggestion.kind == OperatorSuggestionKind.operator &&
        operator != null) {
      widget.onOpenOperator(operator);
      return;
    }
    ref.read(operatorsListControllerProvider).applySuggestion(suggestion);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // Follows a search set elsewhere (`?q=`, a removed chip, a suggestion).
    ref.listen(
      operatorsListControllerProvider.select((list) => list.filters.query),
      (previous, query) {
        if (_search.text != query) {
          _search.value = TextEditingValue(
            text: query,
            selection: TextSelection.collapsed(offset: query.length),
          );
        }
      },
    );
    final count = widget.showCount
        ? ref.watch(
            operatorsListControllerProvider.select(
              (list) => list.isLoading || list.errorMessage.isNotEmpty
                  ? ''
                  : formatOperatorCounts(i18n, list.counts),
            ),
          )
        : '';
    final list = ref.read(operatorsListControllerProvider);
    return RawAutocomplete<OperatorSuggestion>(
      textEditingController: _search,
      focusNode: _focus,
      optionsBuilder: (value) {
        _marked.value = null;
        return _lines = list.suggestions(value.text, i18n);
      },
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
        // Enter keeps the text as the search unless [_handleKey] takes it.
        return RdSearchField(
          controller: controller,
          focusNode: focusNode,
          height: widget.height,
          hintText: i18n.t('rd.operators.list2.search.placeholder'),
          onChanged: list.setQuery,
          trailing: count.isEmpty
              ? null
              : Text(
                  count,
                  key: const Key('operators-count'),
                  style: const TextStyle(fontSize: 12, color: RdColors.text2),
                ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) => _SuggestionList(
        suggestions: options.toList(),
        marked: _marked,
        i18n: i18n,
        sourceOf: list.suggestionUnreleasedSource,
        onPick: _pick,
        onShown: (shown) {
          _open = shown;
          if (!shown && mounted) {
            _marked.value = null;
          }
        },
      ),
    );
  }
}

class _SuggestionList extends StatefulWidget {
  const _SuggestionList({
    required this.suggestions,
    required this.marked,
    required this.i18n,
    required this.sourceOf,
    required this.onPick,
    required this.onShown,
  });

  final List<OperatorSuggestion> suggestions;

  /// The line the arrow keys marked, if any.
  final ValueListenable<int?> marked;
  final NexusI18n i18n;

  /// The source region of a line that stands for unreleased operators
  /// only, for its badge; null for the others.
  final String? Function(OperatorSuggestion suggestion) sourceOf;
  final ValueChanged<OperatorSuggestion> onPick;

  /// Told when the list comes and when it goes.
  final ValueChanged<bool> onShown;

  @override
  State<_SuggestionList> createState() => _SuggestionListState();
}

class _SuggestionListState extends State<_SuggestionList> {
  final _scroll = ScrollController();

  static const _rowHeight = 44.0;

  NexusI18n get i18n => widget.i18n;

  @override
  void initState() {
    super.initState();
    widget.marked.addListener(_reveal);
    widget.onShown(true);
  }

  @override
  void dispose() {
    widget.marked.removeListener(_reveal);
    widget.onShown(false);
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the marked line into view where the screen has no room for all
  /// of them.
  void _reveal() {
    final marked = widget.marked.value;
    if (marked == null || !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    final top = marked * _rowHeight;
    final bottom = top + _rowHeight + 8;
    if (top < position.pixels) {
      position.jumpTo(top);
    } else if (bottom > position.pixels + position.viewportDimension) {
      position.jumpTo(bottom - position.viewportDimension);
    }
  }

  String _kindLabel(OperatorSuggestionKind kind) => switch (kind) {
        OperatorSuggestionKind.operator =>
          i18n.t('rd.operators.list2.suggest.operator'),
        OperatorSuggestionKind.profession =>
          i18n.t('operatorsList.filters.profession'),
        OperatorSuggestionKind.branch =>
          OperatorFilterDimension.subProfession.title(i18n),
        OperatorSuggestionKind.tag =>
          OperatorFilterDimension.recruitTags.title(i18n),
        OperatorSuggestionKind.term =>
          OperatorFilterDimension.baTags.title(i18n),
        OperatorSuggestionKind.affiliation =>
          i18n.t('operatorsList.filters.affiliation'),
        OperatorSuggestionKind.skill =>
          i18n.t('operatorDetail.sections.skills'),
        OperatorSuggestionKind.talent => i18n.t('operatorDetail.labels.talent'),
      };

  IconData _icon(OperatorSuggestionKind kind) => switch (kind) {
        OperatorSuggestionKind.operator => Icons.person_outline,
        OperatorSuggestionKind.profession => Icons.category_outlined,
        OperatorSuggestionKind.branch => Icons.account_tree_outlined,
        OperatorSuggestionKind.tag => Icons.sell_outlined,
        OperatorSuggestionKind.term => Icons.bolt_outlined,
        OperatorSuggestionKind.affiliation => Icons.flag_outlined,
        OperatorSuggestionKind.skill => Icons.auto_awesome_outlined,
        OperatorSuggestionKind.talent => Icons.psychology_outlined,
      };

  /// What the line is, and how many operators it stands for.
  String _detail(OperatorSuggestion suggestion) {
    final kind = _kindLabel(suggestion.kind);
    final operator = suggestion.operator;
    return switch (suggestion.kind) {
      OperatorSuggestionKind.operator => [
          i18n.profession(operator?.profession ?? ''),
          '★${operator?.rarity ?? 0}',
        ].join(' · '),
      OperatorSuggestionKind.skill ||
      OperatorSuggestionKind.talent when operator != null =>
        '$kind · ${operator.name}',
      _ => '$kind · ${i18n.t('common.operatorCount', {
              'count': formatWholeNumber(suggestion.operatorCount),
            })}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.suggestions;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Material(
        key: const Key('operators-suggestions'),
        color: RdColors.surface3,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: const BorderSide(color: RdColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          container: true,
          label: i18n.t('rd.operators.list2.suggest.title'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _rowHeight * 8 + 8),
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.symmetric(vertical: 4),
              shrinkWrap: true,
              itemExtent: _rowHeight,
              itemCount: suggestions.length,
              itemBuilder: (context, index) {
                final suggestion = suggestions[index];
                final operator = suggestion.operator;
                final isOperator =
                    suggestion.kind == OperatorSuggestionKind.operator;
                final source = widget.sourceOf(suggestion);
                final line = InkWell(
                  key: ValueKey(
                    'operators-suggestion-${suggestion.kind.name}-'
                    '${suggestion.value}',
                  ),
                  onTap: () => widget.onPick(suggestion),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        SizedBox.square(
                          dimension: 28,
                          child: isOperator && operator != null
                              ? RdPortrait(
                                  charId: operator.id,
                                  name: operator.name,
                                  size: 28,
                                  radius: RdRadii.chip,
                                )
                              : Icon(
                                  _icon(suggestion.kind),
                                  size: 18,
                                  color: RdColors.text3,
                                ),
                        ),
                        const SizedBox(width: 10),
                        // The name comes first: what the line is gives way
                        // to it on a narrow field.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  suggestion.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: RdColors.text,
                                  ),
                                ),
                              ),
                              if (source != null) ...[
                                const SizedBox(width: 6),
                                UnreleasedBadge(label: source, small: true),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            _detail(suggestion),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: RdColors.text3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                return ValueListenableBuilder<int?>(
                  valueListenable: widget.marked,
                  child: line,
                  builder: (context, marked, line) => Semantics(
                    selected: marked == index,
                    child: ColoredBox(
                      key: marked == index
                          ? const Key('operators-suggestion-marked')
                          : null,
                      color: marked == index
                          ? RdColors.accentSoft
                          : Colors.transparent,
                      child: line,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
