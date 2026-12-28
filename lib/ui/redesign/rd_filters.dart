import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import 'rd_widgets.dart';

/// One group of choices in a filter panel.
class RdFacet<T> {
  const RdFacet({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.single = false,
  });

  /// Heading of the group; none when empty.
  final String label;
  final List<RdFacetOption<T>> options;
  final Set<T> selected;

  /// Called with the new selection (a new set; [selected] is not changed).
  final ValueChanged<Set<T>> onChanged;

  /// At most one choice: a tap replaces the selection, and a tap on the
  /// selected chip clears it.
  final bool single;
}

class RdFacetOption<T> {
  const RdFacetOption({required this.value, required this.label, this.count});

  final T value;

  /// A short name: [RdChip] draws it on one line and ends a label wider
  /// than the panel in an ellipsis. The side column leaves a label with a
  /// count about 250 px.
  final String label;

  /// Number of matches, shown after the label; an option with none is
  /// dimmed.
  final int? count;
}

/// Wrapping chips of one facet.
class RdFacetChips<T> extends StatelessWidget {
  const RdFacetChips({required this.facet, this.compact = false, super.key});

  final RdFacet<T> facet;

  /// 32px chips with tighter gaps (header rows, dense panels).
  final bool compact;

  double get _height => compact ? 32 : 36;

  void _toggle(T value) {
    final selected = facet.selected;
    final Set<T> next;
    if (selected.contains(value)) {
      next = facet.single ? <T>{} : ({...selected}..remove(value));
    } else {
      next = facet.single ? {value} : {...selected, value};
    }
    facet.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final gap = compact ? 6.0 : 8.0;
    final chips = Wrap(
      spacing: gap,
      runSpacing: math.max(
          0,
          gap -
              RdTapTarget.extra(context, RdChip.drawnHeight(context, _height))),
      children: [
        for (final option in facet.options) _chip(option),
      ],
    );
    if (facet.label.isEmpty) {
      return chips;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          facet.label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: RdColors.text3,
          ),
        ),
        SizedBox(height: gap),
        chips,
      ],
    );
  }

  Widget _chip(RdFacetOption<T> option) {
    final selected = facet.selected.contains(option.value);
    final count = option.count;
    final chip = RdChip(
      label: option.label,
      selected: selected,
      height: _height,
      trailing: count == null
          ? null
          : Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                color: selected ? RdColors.accentText : RdColors.text3,
              ),
            ),
      onPressed: () => _toggle(option.value),
    );
    // Nothing matches it now, but it stays where the user knows it. A
    // selected one keeps its full colour so it is easy to find and clear.
    return count == 0 && !selected ? Opacity(opacity: 0.45, child: chip) : chip;
  }
}

/// A column of facet groups with a reset row: a fixed side column on
/// expanded layouts, the content of [showRdFilterSheet] elsewhere.
///
/// The groups scroll when the panel has a height to fill; the reset row
/// stays below them. The reset button works when [onReset] is set and
/// [activeCount] is above zero.
class RdFilterPanel extends StatelessWidget {
  const RdFilterPanel({
    required this.children,
    required this.resetLabel,
    this.onReset,
    this.activeCount = 0,
    super.key,
  });

  /// Width of the side column on expanded layouts.
  static const sideWidth = 300.0;

  final List<Widget> children;
  final String resetLabel;
  final VoidCallback? onReset;

  /// Number of filters in effect.
  final int activeCount;

  @override
  Widget build(BuildContext context) {
    final groups = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          children[i],
        ],
      ],
    );
    final footer = Align(
      alignment: AlignmentDirectional.centerEnd,
      child: RdButton(
        label: resetLabel,
        icon: Icons.restart_alt,
        variant: RdButtonVariant.ghost,
        height: 40,
        onPressed: activeCount > 0 ? onReset : null,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Inside another scroll view there is no height to share out.
            if (constraints.hasBoundedHeight)
              Flexible(child: SingleChildScrollView(child: groups))
            else
              groups,
            const SizedBox(height: 14),
            footer,
          ],
        );
      },
    );
  }
}

/// Opens the filters of a page that has no room for a side column: a bottom
/// sheet on phones, a dialog on wider layouts.
///
/// The sheet is its own route, so [builder] has to watch the filter state
/// itself (a `Consumer` around the [RdFilterPanel]) to follow the taps.
Future<void> showRdFilterSheet(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  return showRdSheet<void>(
    context: context,
    builder: (sheetContext) => RdSheetFrame(
      title: title,
      // The panel scrolls its groups and keeps the reset row in view.
      scrollable: false,
      child: Builder(builder: builder),
    ),
  );
}

/// "3d 4h" / "4h 12m" / "12m" until [until]; ticks once a minute and shows
/// [endedLabel] afterwards.
///
/// A started minute counts as a whole one, so the last minute reads "1m"
/// and the chip turns to the ended label exactly at [until].
class RdCountdownChip extends StatefulWidget {
  const RdCountdownChip({
    required this.until,
    required this.i18n,
    this.prefix,
    this.endedLabel,
    this.now,
    super.key,
  });

  final DateTime until;
  final NexusI18n i18n;

  /// Text before the time left ("Ends in"); not shown once it ended.
  final String? prefix;

  /// Replaces `kit.countdown.ended`.
  final String? endedLabel;

  /// Clock for tests.
  final DateTime Function()? now;

  @override
  State<RdCountdownChip> createState() => _RdCountdownChipState();
}

class _RdCountdownChipState extends State<RdCountdownChip> {
  Timer? _timer;

  Duration get _remaining =>
      widget.until.difference((widget.now ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(RdCountdownChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.until != widget.until || oldWidget.now != widget.now) {
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Wakes when the shown minute changes: after the part of a minute that is
  /// left over, then every minute, and not at all once it ended.
  void _schedule() {
    _timer?.cancel();
    _timer = null;
    final remaining = _remaining;
    if (remaining <= Duration.zero) {
      return;
    }
    final partial = remaining.inMicroseconds % Duration.microsecondsPerMinute;
    _timer = Timer(
      partial == 0
          ? const Duration(minutes: 1)
          : Duration(microseconds: partial),
      () {
        setState(() {});
        _schedule();
      },
    );
  }

  String _label() {
    final i18n = widget.i18n;
    final remaining = _remaining;
    if (remaining <= Duration.zero) {
      return widget.endedLabel ?? i18n.t('kit.countdown.ended');
    }
    final total =
        (remaining.inMicroseconds / Duration.microsecondsPerMinute).ceil();
    final days = total ~/ Duration.minutesPerDay;
    final hours = total % Duration.minutesPerDay ~/ Duration.minutesPerHour;
    final minutes = total % Duration.minutesPerHour;
    final String left;
    if (days > 0) {
      left = i18n.t('kit.countdown.days', {'days': days, 'hours': hours});
    } else if (hours > 0) {
      left = i18n.t(
        'kit.countdown.hours',
        {'hours': hours, 'minutes': minutes},
      );
    } else {
      left = i18n.t('kit.countdown.minutes', {'minutes': minutes});
    }
    final prefix = widget.prefix;
    return prefix == null || prefix.isEmpty ? left : '$prefix $left';
  }

  @override
  Widget build(BuildContext context) => RdPill(label: _label());
}
