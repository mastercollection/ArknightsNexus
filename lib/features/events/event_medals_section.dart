import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../medals/medal_set_screen.dart' show MedalsGrid;
import '../medals/medal_sheet.dart';
import '../medals/medals_format.dart';
import '../medals/medals_providers.dart';
import '../medals/medals_tool.dart';
import '../medals/medals_widgets.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'events_widgets.dart';

/// The medals of an event's set, the advanced ones with them: one row of
/// pictures that opens to the conditions. An event without a set has no such
/// section.
class EventMedalsSection extends ConsumerStatefulWidget {
  const EventMedalsSection({required this.eventId, super.key});

  final String eventId;

  /// The section for the page of [eventId]; null while it has nothing to
  /// show, so that the page leaves no gap for it and lays itself out without
  /// it. The page watches with [ref] what this reads.
  static Widget? maybeOf(WidgetRef ref, String eventId) {
    final async = ref.watch(medalsCatalogProvider);
    final shows = async.hasValue
        ? async.requireValue.setOfEvent(eventId) != null
        // Nobody can do anything about a pack the region does not have.
        : async.hasError &&
            switch (async.error) {
              PackUnavailableFailure(:final reason) =>
                reason != PackUnavailableReason.notPublished,
              _ => true,
            };
    return shows
        ? EventMedalsSection(key: ValueKey('medals-$eventId'), eventId: eventId)
        : null;
  }

  @override
  ConsumerState<EventMedalsSection> createState() => _EventMedalsSectionState();
}

class _EventMedalsSectionState extends ConsumerState<EventMedalsSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(medalsCatalogProvider);
    final catalog = async.valueOrNull;
    final set = catalog?.setOfEvent(widget.eventId);
    if (catalog == null || set == null) {
      return EventSection(
        title: i18n.t('medals.tool.title'),
        child: async.hasError && catalog == null
            ? ToolFailureView(
                i18n: i18n,
                error: async.error!,
                layout: RdStateLayout.left,
                onRetry: () => ref.invalidate(medalsDataOfProvider),
              )
            : RdToolLoading(i18n: i18n, layout: RdStateLayout.left),
      );
    }
    final medals = catalog.medalsOf(set);
    final toolOffered = ref.watch(nexusToolsProvider).offers(medalsTool);
    return EventSection(
      title: i18n.t('medals.tool.title'),
      note: set.name,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            medalCountText(
              i18n,
              medals,
              isAhead: set.unreleasedSource != null,
            ),
            style: RdText.muted,
          ),
          const SizedBox(width: 6),
          RdIconButton(
            key: const Key('event-medals-toggle'),
            icon: _open ? Icons.expand_less : Icons.expand_more,
            tooltip: i18n.t(
              _open ? 'medals.event.collapse' : 'medals.event.expand',
            ),
            size: 36,
            onPressed: () => setState(() => _open = !_open),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_open)
            MedalsGrid(
              catalog: catalog,
              medals: medals,
              linksSet: toolOffered,
              color: RdColors.surface3,
            )
          else
            _MedalRow(
              i18n: i18n,
              medals: medals,
              onMedal: (medal) => showMedalSheet(
                context,
                catalog: catalog,
                medal: medal,
                linksSet: toolOffered,
              ),
              onMore: () => setState(() => _open = true),
            ),
          if (_open && toolOffered) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdButton(
                key: const Key('event-medals-set'),
                label: i18n.t('medals.set.open'),
                icon: medalsTool.icon,
                onPressed: () => context.push(medalGroupPath(set.id)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// As many medals as fit on one line, then how many there are besides.
class _MedalRow extends StatelessWidget {
  const _MedalRow({
    required this.i18n,
    required this.medals,
    required this.onMedal,
    required this.onMore,
  });

  final NexusI18n i18n;
  final List<Medal> medals;
  final ValueChanged<Medal> onMedal;
  final VoidCallback onMore;

  static const _size = 52.0;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final places = ((constraints.maxWidth + _gap) / (_size + _gap))
              .floor()
              .clamp(1, 99);
          final shown = medals.length <= places ? medals.length : places - 1;
          final more = medals.length - shown;
          return Row(
            children: [
              for (final (index, medal) in medals.take(shown).indexed) ...[
                if (index > 0) const SizedBox(width: _gap),
                _place(
                  key: ValueKey('event-medal-${medal.id}'),
                  label: medal.name,
                  onTap: () => onMedal(medal),
                  child: MedalIcon(medal: medal, size: _size - 8),
                ),
              ],
              if (more > 0) ...[
                if (shown > 0) const SizedBox(width: _gap),
                _place(
                  key: const Key('event-medals-more'),
                  label: i18n.t('medals.event.expand'),
                  onTap: onMore,
                  child: ExcludeSemantics(
                    child: Text(
                      '+$more',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: RdColors.accentText,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      );

  Widget _place({
    required Key key,
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) =>
      Semantics(
        key: key,
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Material(
            color: RdColors.surface3,
            borderRadius: BorderRadius.circular(RdRadii.control),
            child: InkWell(
              borderRadius: BorderRadius.circular(RdRadii.control),
              onTap: onTap,
              child: SizedBox.square(
                dimension: _size,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      );
}
