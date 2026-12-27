import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../crisis/crisis_history_providers.dart';
import '../crisis/crisis_history_widgets.dart';
import '../crisis/crisis_tool.dart';
import '../events/events_providers.dart' show eventsLookupProvider;
import '../events/events_tool.dart';
import '../operators/operators_common.dart';
import '../stories/stories_tool.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'medals_catalog.dart';
import 'medals_format.dart';
import 'medals_providers.dart';
import 'medals_settings.dart';
import 'medals_tool.dart';
import 'medals_widgets.dart';

/// Opens [medal] over the current page. The medals it names open in the same
/// sheet; its other links close it and push the page they lead to, so that
/// page's way back is the one the sheet was over. [linksSet] false leaves
/// out the link to its set, for the page of that set.
Future<void> showMedalSheet(
  BuildContext context, {
  required MedalsCatalog catalog,
  required Medal medal,
  bool linksSet = true,
}) async {
  final target = await showRdSheet<String>(
    context: context,
    builder: (context) =>
        _MedalSheet(catalog: catalog, medal: medal, linksSet: linksSet),
  );
  if (target != null && context.mounted) {
    await context.push(target);
  }
}

/// The page of the book with the medals of the events.
const _activityType = 'activityMedal';

class _MedalSheet extends ConsumerStatefulWidget {
  const _MedalSheet({
    required this.catalog,
    required this.medal,
    required this.linksSet,
  });

  final MedalsCatalog catalog;
  final Medal medal;
  final bool linksSet;

  @override
  ConsumerState<_MedalSheet> createState() => _MedalSheetState();
}

class _MedalSheetState extends ConsumerState<_MedalSheet> {
  /// The medals opened one from another; the last one shows.
  late final List<Medal> _trail = [widget.medal];

  MedalsCatalog get _catalog => widget.catalog;

  void _show(Medal medal) => setState(() => _trail.add(medal));

  void _open(String location) => Navigator.of(context).pop(location);

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final settings = ref.watch(medalsSettingsProvider);
    final medal = _trail.last;
    final covered = settings.isCovered(medal);
    final name = covered ? i18n.t('medals.hidden') : medal.name;
    final before = _trail.length > 1 ? _trail[_trail.length - 2] : null;
    return RdSheetFrame(
      // Another medal starts at its own top.
      key: ValueKey(_trail.length),
      semanticLabel: name,
      closeLabel: i18n.t('kit.viewer.close'),
      header: Row(
        children: [
          MedalIcon(
            key: ValueKey('medal-picture-${medal.id}'),
            medal: medal,
            size: 96,
            covered: covered,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_catalog.typeName(medal), style: RdText.small),
                const SizedBox(height: 2),
                Semantics(
                  header: true,
                  child: Text(name, style: RdText.mobileTitle),
                ),
                if (!covered) ...[
                  const SizedBox(height: 8),
                  MedalBadges(
                    medal: medal,
                    i18n: i18n,
                    now: medalsNow(ref.watch(medalsClockProvider)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (before != null) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdButton(
                key: const Key('medal-back'),
                label: i18n.t('medals.back', {
                  'name': settings.isCovered(before)
                      ? i18n.t('medals.hidden')
                      : before.name,
                }),
                icon: Icons.arrow_back,
                variant: RdButtonVariant.tonal,
                height: 40,
                onPressed: () => setState(_trail.removeLast),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (covered) ...[
            RdNotice(text: i18n.t('medals.hidden.note')),
            const SizedBox(height: 12),
            RdButton(
              key: const Key('medal-reveal'),
              label: i18n.t('medals.hidden.reveal'),
              icon: Icons.visibility_outlined,
              onPressed: () => settings.uncover(medal),
            ),
          ] else
            ..._details(i18n, medal),
        ],
      ),
    );
  }

  List<Widget> _details(NexusI18n i18n, Medal medal) {
    final required = [
      for (final id in medal.requiredIds)
        if (_catalog.medal(id) case final part?) part,
    ];
    final advanced = _catalog.medal(medal.advancedId);
    final origin = _catalog.medal(medal.originId);
    final periods = medal.periods;
    return [
      if (medal.unreleasedSource case final source?) ...[
        RdNotice(
          text: i18n.t(
            'medals.unreleased.note',
            {'source': source.toUpperCase()},
          ),
        ),
        const SizedBox(height: 14),
      ],
      _heading(i18n.t('medals.condition'), first: true),
      SelectableText(
        medalConditionText(i18n, medal),
        style: const TextStyle(fontSize: 14, height: 1.6, color: RdColors.text),
      ),
      if (required.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final part in required) _medalLink(i18n, part),
      ],
      if (advanced != null) ...[
        _heading(i18n.t('medals.advanced')),
        _medalLink(i18n, advanced),
      ],
      if (origin != null) ...[
        _heading(i18n.t('medals.advanced.of')),
        Text(i18n.t('medals.advanced.note'), style: RdText.small),
        const SizedBox(height: 8),
        _medalLink(i18n, origin),
      ],
      if (periods != null) ...[
        _heading(i18n.t('medals.period')),
        Text(
          medalTimingText(
            i18n,
            medal,
            medalsNow(ref.watch(medalsClockProvider)),
          )!,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: RdColors.text,
          ),
        ),
        for (final period in periods)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              medalPeriodText(i18n, period),
              style: const TextStyle(fontSize: 13, color: RdColors.text2),
            ),
          ),
        const SizedBox(height: 6),
        Text(i18n.t('medals.period.note'), style: RdText.small),
      ],
      if (medal.description.isNotEmpty) ...[
        const SizedBox(height: 18),
        Text(
          medal.description,
          style: const TextStyle(
            fontSize: 13,
            height: 1.6,
            color: RdColors.text3,
          ),
        ),
      ],
      ..._links(i18n, medal),
    ];
  }

  /// The pages that say more about [medal].
  List<Widget> _links(NexusI18n i18n, Medal medal) {
    final tools = ref.watch(nexusToolsProvider);
    final set = widget.linksSet ? _catalog.set(medal.setId) : null;
    final events = tools.offers(eventsTool)
        ? _catalog.eventsOf(medal)
        : const <MedalEvent>[];
    // The pack knows no event for the medals of the Contingency Contract.
    final contract = medal.typeId == _activityType &&
            events.isEmpty &&
            !medal.isUnreleased &&
            tools.offers(crisisTool)
        ? ref.watch(contractSeasonOfMedalProvider(medal.id))
        : null;
    final operatorId = medal.operatorId;
    final operator = operatorId == null
        ? null
        : ref.watch(eventsLookupProvider).valueOrNull?.operators[operatorId];
    // The archive has no records the region lacks.
    final storySetId = medal.isUnreleased || !tools.offers(storiesTool)
        ? null
        : medal.storySetId;
    Widget icon(IconData icon) => Icon(icon, size: 18, color: RdColors.text2);
    final links = [
      if (set != null)
        MedalLink(
          key: const Key('medal-set'),
          label: set.name,
          leading: icon(Icons.collections_bookmark_outlined),
          note: i18n.t('medals.set'),
          onTap: () => _open(medalGroupPath(set.id)),
        ),
      for (final event in events) medalEventLink(i18n, event, _open),
      if (contract != null)
        MedalLink(
          key: const Key('medal-contract'),
          label: contract.name,
          leading: icon(crisisTool.icon),
          note: contractSeasonLabel(i18n, contract),
          onTap: () => _open(crisisHistorySeasonPath(contract.id)),
        ),
      if (storySetId != null)
        MedalLink(
          key: const Key('medal-story'),
          label: i18n.t('medals.records'),
          leading: icon(storiesTool.icon),
          onTap: () => _open(storySetPath(storySetId)),
        ),
      if (operator != null)
        MedalLink(
          key: const Key('medal-operator'),
          label: operator.name,
          leading: RdPortrait(
            charId: operatorId!,
            name: operator.name,
            size: 28,
            radius: 6,
          ),
          note: i18n.t('medals.operator'),
          onTap: () => _open('/operators/${Uri.encodeComponent(operatorId)}'),
        ),
    ];
    return [
      if (links.isNotEmpty) const SizedBox(height: 12),
      for (final link in links)
        Padding(padding: const EdgeInsets.only(top: 6), child: link),
    ];
  }

  Widget _heading(String text, {bool first = false}) => Padding(
        padding: EdgeInsets.only(top: first ? 0 : 18, bottom: 6),
        child: RdHeading(text, fontSize: 14),
      );

  Widget _medalLink(NexusI18n i18n, Medal medal) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: MedalLink(
          key: ValueKey('medal-part-${medal.id}'),
          label: medal.name,
          leading: MedalIcon(medal: medal, size: 36),
          badge: MedalGradePill(medal: medal, i18n: i18n),
          note: medalConditionText(i18n, medal),
          onTap: () => _show(medal),
        ),
      );
}

/// The link to an event that gives a medal or a set, handed to [open].
Widget medalEventLink(
  NexusI18n i18n,
  MedalEvent event,
  void Function(String location) open,
) =>
    MedalLink(
      key: ValueKey('medal-event-${event.id}'),
      label: event.name,
      leading: Icon(eventsTool.icon, size: 18, color: RdColors.text2),
      // The name of a rerun says that it is one.
      badge: switch (event.unreleasedSource) {
        final source? => UnreleasedBadge(
            label: unreleasedLabel(i18n, source),
            small: true,
          ),
        null => null,
      },
      note: i18n.t('medals.events'),
      onTap: () => open(eventPath(event.id)),
    );
