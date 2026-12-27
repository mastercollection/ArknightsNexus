import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_run.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// Opens [relic] over the current page. Its links close it and push the page
/// they lead to, so that page's way back is the one the sheet was over.
Future<void> showRogueRelicSheet(
  BuildContext context, {
  required String topicId,
  required RogueGuide guide,
  required RogueRelic relic,
}) async {
  final target = await showRdSheet<String>(
    context: context,
    builder: (context) =>
        _RelicSheet(topicId: topicId, guide: guide, relic: relic),
  );
  if (target != null && context.mounted) {
    await context.push(target);
  }
}

class _RelicSheet extends ConsumerWidget {
  const _RelicSheet({
    required this.topicId,
    required this.guide,
    required this.relic,
  });

  final String topicId;
  final RogueGuide guide;
  final RogueRelic relic;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // Only a collectible an encounter names needs their titles.
    final events = relic.events.isEmpty
        ? null
        : ref.watch(rogueEventsProvider(topicId)).valueOrNull;
    void open(String location) => Navigator.of(context).pop(location);
    final run = ref.watch(rogueRunProvider);
    final isHeld = run.isHeld(topicId, relic.id);

    return RdSheetFrame(
      semanticLabel: relic.name,
      closeLabel: i18n.t('kit.viewer.close'),
      header: Row(
        children: [
          RogueRelicIcon(relic: relic, size: 64),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(relic.name, style: RdText.mobileTitle),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (relic.unreleasedSource case final source?)
                      RogueUnreleasedBadge(source: source, i18n: i18n),
                    if (relic.number.isNotEmpty)
                      Text(
                        'No.${relic.number}',
                        style: RdText.mono(fontSize: 12, color: RdColors.text3),
                      ),
                    RdPill(
                      label: i18n.t('rogue.rarity.${relic.rarity.name}'),
                      textColor: rogueRarityColor(relic.rarity),
                    ),
                    if (relic.isCursed)
                      RdPill(
                        label: i18n.t('rogue.trait.cursed'),
                        color: RdColors.dangerFill,
                        textColor: RdColors.dangerText,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: RdChip(
              key: const ValueKey('rogue-relic-held'),
              label: i18n.t('rogue.run.held'),
              leading: Icon(
                isHeld ? Icons.check_circle : Icons.add_circle_outline,
                size: 18,
                color: isHeld ? RdColors.accentText : RdColors.text2,
              ),
              selected: isHeld,
              height: 40,
              onPressed:
                  run.isLoaded ? () => run.toggle(topicId, relic.id) : null,
            ),
          ),
          const SizedBox(height: 14),
          if (relic.grades.isEmpty)
            RogueText(relic.effect, style: _effectStyle)
          else ...[
            Text(i18n.t('rogue.relic.grades'), style: RdText.small),
            const SizedBox(height: 6),
            for (final version in relic.grades)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: RdInset(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i18n.t(
                          'rogue.relic.fromGrade',
                          {'grade': version.grade},
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: RdColors.accentText,
                        ),
                      ),
                      const SizedBox(height: 4),
                      RogueText(version.effect, style: _effectStyle),
                    ],
                  ),
                ),
              ),
          ],
          if (relic.text.isNotEmpty) ...[
            const SizedBox(height: 12),
            RogueText(
              relic.text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.6,
                color: RdColors.text3,
              ),
            ),
          ],
          if (relic.unlock.isNotEmpty) ...[
            const SizedBox(height: 14),
            RogueNoteLine(
              icon: Icons.lock_outline,
              text: i18n.t('rogue.unlock', {'text': relic.unlock}),
              color: RdColors.text2,
            ),
          ],
          if (relic.events.isNotEmpty) ...[
            const SizedBox(height: 18),
            RdHeading(i18n.t('rogue.relic.events'), fontSize: 14),
            const SizedBox(height: 8),
            for (final id in relic.events)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: RogueLink(
                  key: ValueKey('rogue-relic-event-$id'),
                  leading: const Icon(
                    Icons.forum_outlined,
                    size: 18,
                    color: RdColors.text2,
                  ),
                  label: events?.event(id)?.title ??
                      i18n.t('rogue.relic.openEvent'),
                  badge: RogueUnreleasedBadge.inLine(
                    i18n,
                    events?.event(id)?.unreleasedSource,
                  ),
                  note: _versionOf(events, id, i18n),
                  onTap: () => open(rogueEventPath(topicId, id)),
                ),
              ),
          ],
          if (relic.swaps.isNotEmpty) ...[
            const SizedBox(height: 18),
            RdHeading(i18n.t('rogue.relic.swaps'), fontSize: 14),
            const SizedBox(height: 8),
            for (final (from, to) in relic.swaps)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: RogueLink(
                  key: ValueKey('rogue-relic-op-$to'),
                  leading: const Icon(
                    Icons.swap_horiz,
                    size: 18,
                    color: RdColors.text2,
                  ),
                  label: guide.operation(to)?.name ?? to,
                  badge: RogueUnreleasedBadge.inLine(
                    i18n,
                    guide.operation(to)?.unreleasedSource,
                  ),
                  note: i18n.t('rogue.swap.from', {
                    'name': guide.operation(from)?.name ?? from,
                  }),
                  onTap: () => open(rogueOperationPath(topicId, to)),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// Which one of several events with its title [eventId] is, as the event
  /// page numbers them; null when it is the only one.
  static String? _versionOf(
    RogueEvents? events,
    String eventId,
    NexusI18n i18n,
  ) {
    final event = events?.event(eventId);
    if (events == null || event == null) {
      return null;
    }
    final versions = rogueEventGroupOf(events, event).events;
    return versions.length < 2
        ? null
        : i18n.t(
            'rogue.event.version',
            {'number': versions.indexOf(event) + 1},
          );
  }

  static const _effectStyle = TextStyle(
    fontSize: 14,
    height: 1.6,
    color: RdColors.text,
  );
}
