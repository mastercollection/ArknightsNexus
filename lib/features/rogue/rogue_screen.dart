import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import 'rogue_providers.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// `/tools/rogue`: the region's themes, the newest first.
class RogueScreen extends ConsumerWidget {
  const RogueScreen({super.key});

  static const routeName = 'rogue';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(rogueTool.titleKey),
      subtitle: i18n.t(rogueTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      child: ref.watch(rogueIndexProvider).orLoading.when(
            skipLoadingOnReload: true,
            loading: () => RdToolLoading(i18n: i18n),
            error: (error, _) => ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(rogueIndexOfProvider),
            ),
            data: (index) => RdAutoGrid(
              minTileWidth: 440,
              gap: 14,
              equalHeight: true,
              children: [
                for (final topic in index.topics)
                  _TopicCard(
                    key: ValueKey('rogue-topic-${topic.id}'),
                    topic: topic,
                    showsAhead: ref.watch(includeUnreleasedProvider),
                    i18n: i18n,
                  ),
              ],
            ),
          ),
    );
  }
}

class _TopicCard extends StatelessWidget {
  const _TopicCard({
    required this.topic,
    required this.showsAhead,
    required this.i18n,
    super.key,
  });

  final RogueTopic topic;

  /// Whether the lists of the theme show what only a region ahead has.
  final bool showsAhead;
  final NexusI18n i18n;

  static final _counted = <(RogueTab, int Function(RogueCounts))>[
    (RogueTab.operations, (counts) => counts.operations),
    (RogueTab.relics, (counts) => counts.relics),
    (RogueTab.events, (counts) => counts.events),
    (RogueTab.squads, (counts) => counts.squads),
    (RogueTab.endings, (counts) => counts.endings),
  ];

  @override
  Widget build(BuildContext context) {
    final counts = topic.counts;
    return RogueTapCard(
      padding: const EdgeInsets.all(18),
      onTap: () => context.push(roguePath(topic.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  topic.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: RdColors.text3),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            i18n.t('rogue.topic.start', {'date': rogueDate(topic.startAt)}),
            style: RdText.small,
          ),
          const SizedBox(height: 10),
          RogueText(topic.line),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (tab, of) in _counted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RdPill(
                      label: '${i18n.t('rogue.tab.${tab.name}')} ${of(counts)}',
                    ),
                    if (showsAhead)
                      for (final MapEntry(key: source, value: added)
                          in topic.ahead.entries)
                        if (of(added) > 0) ...[
                          const SizedBox(width: 4),
                          UnreleasedBadge(
                            key:
                                ValueKey('rogue-ahead-${topic.id}-${tab.name}'),
                            label: '+${of(added)} ${source.toUpperCase()}',
                            tooltip: i18n.t(
                              'rogue.unreleased.note',
                              {'source': source.toUpperCase()},
                            ),
                          ),
                        ],
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// `2025-12-18`, the day on the device's calendar.
String rogueDate(int epochSeconds) {
  final date = DateTime.fromMillisecondsSinceEpoch(
    epochSeconds * Duration.millisecondsPerSecond,
  );
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${two(date.month)}-${two(date.day)}';
}
