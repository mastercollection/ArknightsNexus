import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/events.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../modules/modules_tool.dart';
import '../skins/skins_providers.dart';
import '../skins/skins_tool.dart';
import '../tools/tool_registry.dart';
import 'event_releases.dart';
import 'events_format.dart';
import 'events_providers.dart';
import 'events_widgets.dart';

/// The modules and outfits that came out while an event ran, by operator.
class EventReleasesSection extends ConsumerStatefulWidget {
  const EventReleasesSection({required this.event, super.key});

  final EventEntry event;

  /// Operators shown before "show all".
  static const preview = 6;

  @override
  ConsumerState<EventReleasesSection> createState() =>
      _EventReleasesSectionState();
}

class _EventReleasesSectionState extends ConsumerState<EventReleasesSection> {
  var _all = false;

  @override
  void didUpdateWidget(EventReleasesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.id != widget.event.id) {
      _all = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final event = widget.event;
    final releases = ref.watch(eventReleasesProvider(event.id));
    final groups = releases.groups;
    const preview = EventReleasesSection.preview;
    final shown = _all ? groups : groups.take(preview).toList();
    final error = releases.outfitsError;
    return EventSection(
      title: i18n.t('events.detail.releases'),
      note: i18n.t(
        'events.detail.releases.note',
        {'range': formatEventDateRange(event.startTime, event.endTime)},
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (releases.isLoading)
            RdToolLoading(i18n: i18n, layout: RdStateLayout.left),
          for (final (index, group) in shown.indexed) ...[
            if (index > 0)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: SizedBox(
                  height: 1,
                  child: ColoredBox(color: RdColors.line),
                ),
              ),
            _group(group, i18n),
          ],
          if (groups.length > preview) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdButton(
                label: _all
                    ? i18n.t('events.detail.missions.less')
                    : i18n.t(
                        'events.detail.releases.all',
                        {'count': groups.length},
                      ),
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => setState(() => _all = !_all),
              ),
            ),
          ],
          if (error != null) ...[
            if (groups.isNotEmpty) const SizedBox(height: 12),
            ToolFailureView(
              i18n: i18n,
              error: error,
              layout: RdStateLayout.left,
              onRetry: () => retrySkinsData(ref),
            ),
          ],
        ],
      ),
    );
  }

  Widget _group(EventReleaseGroup group, NexusI18n i18n) {
    final tools = ref.watch(nexusToolsProvider);
    bool has(String toolId) =>
        tools.any((tool) => tool.id == toolId && tool.available);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    final id = group.operatorId;
    final operator = lookup.operators[id];
    final page =
        operator == null ? null : '/operators/${Uri.encodeComponent(id)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: EventOperatorChip(
            operatorId: id,
            name: operator?.name ?? id,
            linked: operator != null,
            i18n: i18n,
          ),
        ),
        const SizedBox(height: 4),
        for (final entry in group.modules)
          _ReleaseRow(
            icon: Icons.extension_outlined,
            kind: i18n.t('events.detail.releases.module'),
            code: entry.module.typeIcon.toUpperCase(),
            name: entry.module.uniEquipName,
            releasedAt: entry.releasedAt,
            target: has(modulesTool.id) ? modulesOperatorPath(id) : page,
            i18n: i18n,
          ),
        for (final outfit in group.outfits)
          _ReleaseRow(
            icon: Icons.checkroom_outlined,
            kind: i18n.t('events.reward.type.outfit'),
            name: outfit.name,
            releasedAt: outfit.releasedAt,
            target: has(skinsTool.id) ? skinsOperatorPath(id) : page,
            i18n: i18n,
          ),
      ],
    );
  }
}

/// A module or an outfit with the day it came out.
class _ReleaseRow extends StatelessWidget {
  const _ReleaseRow({
    required this.icon,
    required this.kind,
    required this.name,
    required this.releasedAt,
    required this.target,
    required this.i18n,
    this.code = '',
  });

  final IconData icon;

  /// What it is, for the icon.
  final String kind;

  /// The module's type (`CHA-X`).
  final String code;
  final String name;
  final int releasedAt;
  final String? target;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final target = this.target;
    return Semantics(
      button: target != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.chip),
        onTap: target == null ? null : () => context.push(target),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: context.rdLayout == RdLayout.compact ? 40 : 34,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                Tooltip(
                  message: kind,
                  child: Icon(icon, size: 16, color: RdColors.text3),
                ),
                const SizedBox(width: 8),
                if (code.isNotEmpty) ...[
                  Text(
                    code,
                    style: RdText.mono(fontSize: 12, color: RdColors.text2),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: target == null ? RdColors.text : RdColors.link,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(formatEventShortDate(releasedAt), style: RdText.small),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
