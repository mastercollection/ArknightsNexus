import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import 'ra_sand_routes.dart';
import 'ra_sand_widgets.dart';

/// The frame of the pages about one entry, over the part of the guide that
/// has it.
class RaSandDetailPage<T> extends StatelessWidget {
  const RaSandDetailPage({
    required this.i18n,
    required this.tab,
    required this.data,
    required this.title,
    required this.onRetry,
    required this.builder,
    super.key,
  });

  final NexusI18n i18n;

  /// Where back leads when the page was opened by its address.
  final RaSandTab tab;
  final AsyncValue<T> data;

  /// The entry's name; null when [data] lacks it.
  final String? Function(T data) title;
  final VoidCallback onRetry;
  final List<Widget> Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    final value = data.valueOrNull;
    final name = value == null ? null : title(value);
    return RdToolPage(
      title: name ?? i18n.t('ra_sand.tab.${tab.name}'),
      backTooltip: i18n.t('kit.back'),
      backFallback: raSandPath(tab),
      child: data.orLoading.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n),
        error: (error, _) =>
            ToolFailureView(i18n: i18n, error: error, onRetry: onRetry),
        data: (data) => title(data) == null
            ? ToolMissingView(
                title: i18n.t('ra_sand.missing'),
                label: i18n.t('kit.toList'),
                path: raSandPath(tab),
              )
            : _Columns(children: builder(data)),
      ),
    );
  }
}

/// The sections below each other, in two columns where there is room: the
/// first one stays on top, the rest go to the shorter side by their number.
class _Columns extends StatelessWidget {
  const _Columns({required this.children});

  final List<Widget> children;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          Widget column(List<Widget> sections) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, section) in sections.indexed) ...[
                    if (index > 0) const SizedBox(height: _gap),
                    section,
                  ],
                ],
              );
          if (constraints.maxWidth < 860 || children.length < 3) {
            return column(children);
          }
          final rest = children.skip(1).toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              children.first,
              const SizedBox(height: _gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final side in [0, 1]) ...[
                    if (side == 1) const SizedBox(width: _gap),
                    Expanded(
                      child: column([
                        for (final (index, section) in rest.indexed)
                          if (index % 2 == side) section,
                      ]),
                    ),
                  ],
                ],
              ),
            ],
          );
        },
      );
}

/// Chips of which only the first ones show until all are asked for.
class RaSandMoreChips extends StatefulWidget {
  const RaSandMoreChips({
    required this.children,
    required this.i18n,
    this.first = 12,
    super.key,
  });

  final List<Widget> children;
  final NexusI18n i18n;
  final int first;

  @override
  State<RaSandMoreChips> createState() => _RaSandMoreChipsState();
}

class _RaSandMoreChipsState extends State<RaSandMoreChips> {
  var _all = false;

  @override
  Widget build(BuildContext context) {
    // Hiding one or two would save nothing.
    final all = _all || widget.children.length <= widget.first + 2;
    return RaSandChips(
      children: [
        ...all ? widget.children : widget.children.take(widget.first),
        if (!all)
          RdChip(
            key: const ValueKey('ra-sand-more'),
            label: widget.i18n.t('ra_sand.more', {
              'count': widget.children.length - widget.first,
            }),
            onPressed: () => setState(() => _all = true),
          ),
      ],
    );
  }
}
