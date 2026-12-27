import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// The encounters of a theme by title.
class RogueEventsTab extends ConsumerStatefulWidget {
  const RogueEventsTab({required this.topicId, required this.guide, super.key});

  final String topicId;
  final RogueGuide guide;

  @override
  ConsumerState<RogueEventsTab> createState() => _RogueEventsTabState();
}

class _RogueEventsTabState extends ConsumerState<RogueEventsTab> {
  late final TextEditingController _search;

  AutoDisposeStateProvider<RogueEventFilter> get _provider =>
      rogueEventFilterProvider(widget.topicId);

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(_provider).query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set({String? query, required String? kind}) {
    final notifier = ref.read(_provider.notifier);
    notifier.state =
        RogueEventFilter(query: query ?? notifier.state.query, kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return ref.watch(visibleRogueEventsProvider(widget.topicId)).orLoading.when(
          skipLoadingOnReload: true,
          loading: () => Align(
            alignment: Alignment.topCenter,
            child: RdToolLoading(i18n: i18n),
          ),
          error: (error, _) => Align(
            alignment: Alignment.topCenter,
            child: ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(rogueEventsOfProvider),
            ),
          ),
          data: (events) => _list(i18n, groupRogueEvents(events.events)),
        );
  }

  Widget _list(NexusI18n i18n, List<RogueEventGroup> groups) {
    final filter = ref.watch(_provider);
    final shown = applyRogueEventFilter(groups, filter);
    final counts = <String, int>{};
    for (final group in applyRogueEventFilter(
      groups,
      RogueEventFilter(query: filter.query),
    )) {
      counts[group.kind] = (counts[group.kind] ?? 0) + 1;
    }
    final kinds = {for (final group in groups) group.kind};
    return CustomScrollView(
      key: const PageStorageKey('rogue-events'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: RdSearchField(
                  controller: _search,
                  hintText: i18n.t('rogue.event.search'),
                  onChanged: (query) => _set(query: query, kind: filter.kind),
                ),
              ),
              const SizedBox(height: 12),
              RdFacetChips<String>(
                compact: true,
                facet: RdFacet(
                  label: i18n.t('rogue.event.kind'),
                  single: true,
                  selected: {if (filter.kind case final kind?) kind},
                  onChanged: (picked) => _set(kind: picked.firstOrNull),
                  options: [
                    for (final type in widget.guide.nodeTypes)
                      if (kinds.contains(type.id))
                        RdFacetOption(
                          value: type.id,
                          label: type.name,
                          count: counts[type.id] ?? 0,
                        ),
                    if (kinds.contains(''))
                      RdFacetOption(
                        value: '',
                        label: i18n.t('rogue.event.otherKind'),
                        count: counts[''] ?? 0,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              RdNotice(text: i18n.t('rogue.event.note')),
              const SizedBox(height: 14),
              Text(
                i18n.t(
                  'rogue.count',
                  {'shown': shown.length, 'total': groups.length},
                ),
                style: RdText.small,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('rogue.empty'),
            ),
          )
        else
          SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 520,
              mainAxisExtent: _EventCard.heightOf(context),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: shown.length,
            itemBuilder: (context, index) => _EventCard(
              key: ValueKey('rogue-event-${shown[index].first.id}'),
              topicId: widget.topicId,
              guide: widget.guide,
              group: shown[index],
              i18n: i18n,
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: rogueListEnd(context))),
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.topicId,
    required this.guide,
    required this.group,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;
  final RogueEventGroup group;
  final NexusI18n i18n;

  static final _meta = RogueCardText.body.copyWith(color: RdColors.accentText);
  static const _textLines = 3;

  static double heightOf(BuildContext context) =>
      RogueTapCard.defaultPadding.vertical +
      rogueCardLines(context, RogueCardText.title) +
      4 +
      rogueCardLines(context, _meta) +
      4 +
      rogueCardLines(context, RogueCardText.body, _textLines);

  @override
  Widget build(BuildContext context) {
    final event = group.first;
    final kind = rogueNodeName(guide, group.kind);
    return RogueTapCard(
      onTap: () => context.push(rogueEventPath(topicId, event.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: RogueCardText(event.title, style: RogueCardText.title),
              ),
              if (event.unreleasedSource case final source?) ...[
                const SizedBox(width: 8),
                RogueUnreleasedBadge(source: source, i18n: i18n, small: true),
              ],
            ],
          ),
          const SizedBox(height: 4),
          RogueCardText(
            [
              if (kind != null) kind,
              i18n.t(
                'rogue.event.choices',
                {'count': event.choices.length},
              ),
              if (group.events.length > 1)
                i18n.t(
                  'rogue.event.versions',
                  {'count': group.events.length},
                ),
            ].join(' · '),
            style: _meta,
          ),
          const SizedBox(height: 4),
          RogueCardText(
            roguePlainText(event.text),
            style: RogueCardText.body,
            maxLines: _textLines,
          ),
        ],
      ),
    );
  }
}
