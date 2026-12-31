import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';

/// The top of a season's page, the same for every season: the seasons, the
/// tabs, and the one search for all of them, beside the tabs where there is
/// room.
class RaBrowseHeader extends StatelessWidget {
  const RaBrowseHeader({
    required this.seasons,
    required this.tabs,
    required this.search,
    super.key,
  });

  /// Null while only one season can be shown.
  final Widget? seasons;
  final Widget tabs;
  final Widget search;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (seasons case final seasons?) ...[
          seasons,
          const SizedBox(height: 10),
        ],
        if (context.rdLayout == RdLayout.compact) ...[
          tabs,
          const SizedBox(height: 10),
          search,
        ] else
          Row(
            children: [
              Expanded(child: tabs),
              const SizedBox(width: 16),
              SizedBox(width: 300, child: search),
            ],
          ),
      ],
    );
  }
}

/// The tabs of a season as one row of chips; it scrolls where they do not
/// all fit. While something is searched for, each says how much it has.
class RaTabBar<T extends Enum> extends StatefulWidget {
  const RaTabBar({
    required this.season,
    required this.tabs,
    required this.selected,
    required this.labelOf,
    required this.counts,
    required this.onOpen,
    super.key,
  });

  /// For the keys of the chips: `ra-<season>-tab-<name>`.
  final String season;
  final List<T> tabs;
  final T selected;
  final String Function(T tab) labelOf;

  /// What a search found on each tab; null without one. A tab whose part is
  /// not there yet has null.
  final Map<T, int?>? counts;
  final ValueChanged<T> onOpen;

  @override
  State<RaTabBar<T>> createState() => _RaTabBarState<T>();
}

class _RaTabBarState<T extends Enum> extends State<RaTabBar<T>> {
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(RaTabBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _reveal();
    }
  }

  /// A link can open a tab whose chip starts off the edge of the window.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selected.currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return RdScrollStrip(
      background: RdColors.surface1,
      child: Row(
        children: [
          for (final tab in widget.tabs) ...[
            if (tab != widget.tabs.first) const SizedBox(width: 6),
            KeyedSubtree(
              key: tab == widget.selected ? _selected : null,
              child: Opacity(
                opacity: widget.counts?[tab] == 0 ? 0.45 : 1,
                child: RdChip(
                  key: ValueKey('ra-${widget.season}-tab-${tab.name}'),
                  label: _counted(widget.labelOf(tab), widget.counts?[tab]),
                  selected: tab == widget.selected,
                  height: 40,
                  onPressed:
                      tab == widget.selected ? null : () => widget.onOpen(tab),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _counted(String label, int? count) =>
    count == null ? label : '$label $count';

/// The open tab has nothing for the search: where there is something.
class RaNoMatches<T extends Enum> extends StatelessWidget {
  const RaNoMatches({
    required this.season,
    required this.tabs,
    required this.counts,
    required this.labelOf,
    required this.onOpen,
    required this.i18n,
    super.key,
  });

  /// For the keys of the chips: `ra-<season>-elsewhere-<name>`.
  final String season;
  final List<T> tabs;
  final Map<T, int?> counts;
  final String Function(T tab) labelOf;
  final ValueChanged<T> onOpen;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final others = [
      for (final tab in tabs)
        if ((counts[tab] ?? 0) > 0) tab,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          RdStatePanel(
            kind: RdStateKind.empty,
            title: i18n.t('ra.empty'),
            message: others.isEmpty ? null : i18n.t('ra.elsewhere'),
          ),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final tab in others)
                  RdChip(
                    key: ValueKey('ra-$season-elsewhere-${tab.name}'),
                    label: _counted(labelOf(tab), counts[tab]),
                    onPressed: () => onOpen(tab),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One choice of a [RaChipBar]; without a count where nothing is counted.
typedef RaOption<T> = ({T value, String label, int? count});

/// Filter chips in one row: scrolling on a phone, on as many lines as they
/// need where there is room. None on means all.
class RaChipBar<T> extends StatelessWidget {
  const RaChipBar({
    required this.name,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.single = false,
    super.key,
  });

  /// For the keys of the chips: `ra-<name>-<value>`.
  final String name;
  final List<RaOption<T>> options;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;

  /// At most one can be on, else any number.
  final bool single;

  static String _keyOf(Object? value) => value is Enum ? value.name : '$value';

  @override
  Widget build(BuildContext context) {
    final chips = [
      for (final (:value, :label, :count) in options)
        RdChip(
          key: ValueKey('ra-$name-${_keyOf(value)}'),
          label: _counted(label, count),
          selected: selected.contains(value),
          onPressed: () => onChanged(
            selected.contains(value)
                ? ({...selected}..remove(value))
                : {if (!single) ...selected, value},
          ),
        ),
    ];
    if (context.rdLayout != RdLayout.compact) {
      return Wrap(spacing: 6, runSpacing: 6, children: chips);
    }
    return RdScrollStrip(
      background: RdColors.bg,
      child: Row(
        children: [
          for (final (index, chip) in chips.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            chip,
          ],
        ],
      ),
    );
  }
}
