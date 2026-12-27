import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/workspace_navigation.dart';
import 'ra_tool.dart';

/// Switches between the seasons that can be shown; empty with one. Every
/// season's first page has it in its header, through [maybeOf].
class RaSeasonSwitch extends ConsumerWidget {
  const RaSeasonSwitch({required this.current, super.key});

  /// The id of the season on screen.
  final String current;

  /// The switch for `RdToolPage.headerBottom`; null when it would be empty,
  /// so that the header leaves no room for it.
  static Widget? maybeOf(WidgetRef ref, {required String current}) =>
      ref.watch(raAvailableSeasonsProvider).length < 2
          ? null
          : RaSeasonSwitch(current: current);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seasons = ref.watch(raAvailableSeasonsProvider);
    if (seasons.length < 2) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    final segments = RdSegmented<String>(
      selected: current,
      semanticLabel: i18n.t('ra.season.choose'),
      // The seasons take each other's place: back leads out of both.
      onChanged: (id) =>
          openInWorkspace(context, raSeasonPath(id), paneOpen: true),
      segments: [
        for (final season in seasons)
          RdSegment(
            season.id,
            i18n.t(season.titleKey),
            key: ValueKey('ra-switch-${season.id}'),
          ),
      ],
    );
    return context.rdLayout == RdLayout.compact
        ? segments
        : Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: segments,
            ),
          );
  }
}
