import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';

/// One group of choices in a filter panel.
class RdFacet<T> {
  const RdFacet({
    required this.label,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.single = false,
  });

  final String label;
  final List<RdFacetOption<T>> options;
  final Set<T> selected;
  final ValueChanged<Set<T>> onChanged;
  final bool single;
}

class RdFacetOption<T> {
  const RdFacetOption({required this.value, required this.label, this.count});

  final T value;
  final String label;
  final int? count;
}

/// Wrapping chips of one facet.
class RdFacetChips<T> extends StatelessWidget {
  const RdFacetChips({required this.facet, this.compact = false, super.key});

  final RdFacet<T> facet;
  final bool compact;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}

/// A column of facet groups with a reset row: a fixed side column on
/// expanded layouts, the content of [showRdFilterSheet] elsewhere.
class RdFilterPanel extends StatelessWidget {
  const RdFilterPanel({
    required this.children,
    required this.resetLabel,
    this.onReset,
    this.activeCount = 0,
    super.key,
  });

  final List<Widget> children;
  final String resetLabel;
  final VoidCallback? onReset;
  final int activeCount;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}

Future<void> showRdFilterSheet(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) {
  throw UnimplementedError();
}

/// "3d 4h" / "4h 12m" / "12m" until [until]; ticks once a minute and shows
/// [endedLabel] afterwards.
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
  final String? prefix;
  final String? endedLabel;

  /// Clock for tests.
  final DateTime Function()? now;

  @override
  State<RdCountdownChip> createState() => _RdCountdownChipState();
}

class _RdCountdownChipState extends State<RdCountdownChip> {
  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
