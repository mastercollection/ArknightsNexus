import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'rogue_event_art.dart';
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_relic_sheet.dart';
import 'rogue_theme_gate.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// `/tools/rogue/:topicId/event/:eventId`: an encounter with its choices and
/// the scenes they lead to.
class RogueEventScreen extends ConsumerWidget {
  const RogueEventScreen({
    required this.topicId,
    required this.eventId,
    super.key,
  });

  static const routeName = 'rogue-event';

  final String topicId;
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    // What a link leads to opens whatever the lists show; an encounter they
    // show has only the choices they count.
    final listed = ref.watch(visibleRogueEventsProvider(topicId));
    final events = listed.valueOrNull?.event(eventId) == null
        ? ref.watch(rogueEventsProvider(topicId))
        : listed;
    // The guide only adds names and links.
    final guide = ref.watch(rogueGuideProvider(topicId)).valueOrNull;
    final event = events.valueOrNull?.event(eventId);
    final kind = event == null ? null : rogueNodeName(guide, event.kind);

    return RdToolPage(
      title: event?.title ?? i18n.t('rogue.tab.events'),
      subtitle: kind == null ? null : '${i18n.t('rogue.event.kind')} · $kind',
      backTooltip: i18n.t('kit.back'),
      backFallback: roguePath(topicId, tab: RogueTab.events),
      child: RogueThemeGate(
        topicId: topicId,
        child: events.orLoading.when(
          skipLoadingOnReload: true,
          loading: () => RdToolLoading(i18n: i18n),
          error: (error, _) => ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(rogueEventsOfProvider),
          ),
          data: (events) => event == null
              ? ToolMissingView(
                  title: i18n.t('rogue.event.missing'),
                  label: i18n.t('kit.toList'),
                  path: roguePath(topicId, tab: RogueTab.events),
                )
              : Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    // A line of prose stays readable on a wide window.
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: _EventBody(
                      // Another version starts with its outcomes folded.
                      key: ValueKey(event.id),
                      topicId: topicId,
                      event: event,
                      versions: rogueEventGroupOf(events, event).events,
                      guide: guide,
                      i18n: i18n,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _EventBody extends StatelessWidget {
  const _EventBody({
    required this.topicId,
    required this.event,
    required this.versions,
    required this.guide,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueEvent event;
  final List<RogueEvent> versions;
  final RogueGuide? guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final others = event.unlinkedScenes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (versions.length > 1) ...[
          Text(i18n.t('rogue.event.versionNote'), style: RdText.small),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (index, version) in versions.indexed)
                RdChip(
                  key: ValueKey('rogue-version-${version.id}'),
                  label: i18n.t('rogue.event.version', {'number': index + 1}),
                  selected: version.id == event.id,
                  onPressed: version.id == event.id
                      ? null
                      : () =>
                          context.replace(rogueEventPath(topicId, version.id)),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (event.unreleasedSource case final source?) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: RogueUnreleasedBadge(source: source, i18n: i18n),
          ),
          const SizedBox(height: 12),
        ],
        if (event.image.isNotEmpty)
          RogueEventArt(imageId: event.image, title: event.title, i18n: i18n),
        if (event.text.isNotEmpty) ...[
          RdCard.tile(child: RogueText(event.text, style: _prose)),
          const SizedBox(height: 22),
        ],
        RogueSectionHeader(
          title: i18n.t('rogue.event.choicesTitle'),
          count: event.choices.length,
          note: i18n.t('rogue.event.choicesNote'),
        ),
        for (final (index, choice) in event.choices.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ChoiceCard(
              key: ValueKey('rogue-choice-$index'),
              topicId: topicId,
              event: event,
              choice: choice,
              guide: guide,
              i18n: i18n,
            ),
          ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 14),
          RogueSectionHeader(
            title: i18n.t('rogue.event.others'),
            count: others.length,
            note: i18n.t('rogue.event.othersNote'),
          ),
          for (final index in others)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: RdCard.tile(
                padding: const EdgeInsets.all(14),
                child: _SceneText(
                  scene: event.scenes[index],
                  i18n: i18n,
                  marked: event.unreleasedSource == null,
                ),
              ),
            ),
        ],
      ],
    );
  }

  static const _prose = TextStyle(
    fontSize: 14,
    height: 1.7,
    color: RdColors.text,
  );
}

class _ChoiceCard extends StatefulWidget {
  const _ChoiceCard({
    required this.topicId,
    required this.event,
    required this.choice,
    required this.guide,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueEvent event;
  final RogueChoice choice;
  final RogueGuide? guide;
  final NexusI18n i18n;

  @override
  State<_ChoiceCard> createState() => _ChoiceCardState();
}

class _ChoiceCardState extends State<_ChoiceCard> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final choice = widget.choice;
    final guide = widget.guide;
    final i18n = widget.i18n;
    return RdCard.tile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Of an encounter the region has: the whole page of another says it
          // once.
          if (choice.unreleasedSource case final source?) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: RogueUnreleasedBadge(source: source, i18n: i18n),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            choice.title,
            style: const TextStyle(
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: RdColors.text,
            ),
          ),
          if (choice.effect.isNotEmpty) ...[
            const SizedBox(height: 4),
            RogueText(choice.effect),
          ],
          if (choice.lock.isNotEmpty) ...[
            const SizedBox(height: 6),
            RogueNoteLine(
              icon: Icons.lock_outline,
              text: choice.lock,
              color: RdColors.warningText,
            ),
          ],
          if (guide != null)
            for (final (index, id) in choice.relicIds.indexed)
              if (guide.relic(id) case final relic?) ...[
                SizedBox(height: index == 0 ? 10 : 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: RogueLink(
                      leading: RogueRelicIcon(relic: relic, size: 36),
                      label: relic.name,
                      badge: RogueUnreleasedBadge.inLine(
                        i18n,
                        relic.unreleasedSource,
                      ),
                      onTap: () => showRogueRelicSheet(
                        context,
                        topicId: widget.topicId,
                        guide: guide,
                        relic: relic,
                      ),
                    ),
                  ),
                ),
              ],
          if (choice.next.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: RdButton(
                label: _open
                    ? i18n.t('rogue.event.hideNext')
                    : choice.next.length > 1
                        ? i18n.t(
                            'rogue.event.showNextMany',
                            {'count': choice.next.length},
                          )
                        : i18n.t('rogue.event.showNext'),
                icon: _open ? Icons.expand_less : Icons.expand_more,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: () => setState(() => _open = !_open),
              ),
            ),
            if (_open)
              for (final index in choice.next)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: RdInset(
                    child: _SceneText(
                      scene: widget.event.scenes[index],
                      i18n: i18n,
                      // The choice says it.
                      marked: choice.unreleasedSource == null,
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _SceneText extends StatelessWidget {
  const _SceneText({
    required this.scene,
    required this.i18n,
    required this.marked,
  });

  final RogueScene scene;
  final NexusI18n i18n;

  /// Whether a scene only a region ahead has says so.
  final bool marked;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (marked)
          if (scene.unreleasedSource case final source?) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: RogueUnreleasedBadge(source: source, i18n: i18n),
            ),
            const SizedBox(height: 6),
          ],
        if (scene.title.isNotEmpty) ...[
          Text(scene.title, style: RdText.sectionTitle),
          const SizedBox(height: 4),
        ],
        RogueText(scene.text),
      ],
    );
  }
}
