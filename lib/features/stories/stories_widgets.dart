import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/stories.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'stories_tool.dart';
import 'story_source.dart';

/// Equal-width cards, as many in a row as fit [minTileWidth], each row built
/// only when it comes into view: there are some 400 operator stories.
class StorySliverGrid extends StatelessWidget {
  const StorySliverGrid({
    required this.count,
    required this.itemBuilder,
    this.minTileWidth = 320,
    super.key,
  });

  final int count;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final double minTileWidth;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = rdAutoColumns(
          constraints.crossAxisExtent,
          minTileWidth,
          gap: _gap,
        );
        return SliverList.separated(
          itemCount: (count / columns).ceil(),
          separatorBuilder: (_, __) => const SizedBox(height: _gap),
          itemBuilder: (context, row) => IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [
                for (var i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                    child: i < count
                        ? itemBuilder(context, i)
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A card that opens something.
class StoryTile extends StatelessWidget {
  const StoryTile({
    required this.child,
    required this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color = RdColors.card,
    super.key,
  });

  final Widget child;
  final VoidCallback onTap;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: color,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.tile),
          side: const BorderSide(color: RdColors.line2),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

const _labelStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w600,
  color: RdColors.text3,
);

const _nameStyle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w600,
  height: 1.35,
  color: RdColors.text,
);

/// A set in the list. [found] are the episodes a search found in it, which
/// open by themselves.
class StorySetCard extends StatelessWidget {
  const StorySetCard({
    required this.set,
    required this.operators,
    required this.i18n,
    this.lineName,
    this.found = const [],
    super.key,
  });

  final StorySet set;
  final StoryOperators operators;
  final NexusI18n i18n;

  /// The storyline the set is on.
  final String? lineName;
  final List<StoryEpisode> found;

  /// Our own number: a search for `1` finds half of the archive.
  static const _maxFound = 5;

  @override
  Widget build(BuildContext context) {
    final operatorId = set.operatorId;
    final facts = [
      i18n.t('stories.episodes', {'count': set.episodes.length}),
      if (lineName case final name? when name.isNotEmpty) name,
    ];
    return StoryTile(
      onTap: () => context.push(storySetPath(set.id)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (operatorId != null) ...[
                ExcludeSemantics(
                  child: RdPortrait(
                    charId: operatorId,
                    name: operators.byId[operatorId]?.name ?? '',
                    size: 48,
                    radius: RdRadii.chip,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StoryLabelLine(
                      label: storySetLabel(i18n, set, operators),
                      style: _labelStyle,
                      source: set.unreleasedSource,
                      i18n: i18n,
                    ),
                    const SizedBox(height: 2),
                    Text(set.name, style: _nameStyle),
                  ],
                ),
              ),
            ],
          ),
          if (set.description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              set.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: RdColors.text2,
              ),
            ),
          ],
          // Nearly every story of an operator is one episode.
          if (operatorId == null || set.episodes.length > 1) ...[
            const SizedBox(height: 8),
            Text(facts.join(' · '), style: RdText.small),
          ],
          if (found.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final episode in found.take(_maxFound))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: StoryLinkRow(
                  key: ValueKey('stories-found-${episode.id}'),
                  label: storyEpisodeTitle(set, episode),
                  note: episode.tag,
                  onTap: () =>
                      context.push(storyEpisodePath(set.id, episode.id)),
                ),
              ),
            if (found.length > _maxFound)
              Text(
                i18n.t(
                  'stories.search.more',
                  {'count': found.length - _maxFound},
                ),
                style: RdText.small,
              ),
          ],
        ],
      ),
    );
  }
}

/// The quiet line over the name of a set, with the badge of the region ahead
/// ([source]) that has it.
class StoryLabelLine extends StatelessWidget {
  const StoryLabelLine({
    required this.label,
    required this.style,
    required this.source,
    required this.i18n,
    super.key,
  });

  final String label;
  final TextStyle style;
  final String? source;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final text = Text(label, style: style);
    final badge = StorySourceBadge.inLine(i18n, source);
    return badge == null
        ? text
        : Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [text, badge],
          );
  }
}

/// A line that opens another set or an episode.
class StoryLinkRow extends StatelessWidget {
  const StoryLinkRow({
    required this.label,
    required this.onTap,
    this.caption,
    this.note,
    this.badge,
    super.key,
  });

  final String label;

  /// A quiet line above the label: what the link is.
  final String? caption;

  /// Quiet text after the label.
  final String? note;

  /// Before the arrow.
  final Widget? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final caption = this.caption;
    final note = this.note;
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (caption != null) Text(caption, style: RdText.small),
                        Text.rich(
                          TextSpan(
                            text: label,
                            children: [
                              if (note != null && note.isNotEmpty)
                                TextSpan(
                                  text: '  $note',
                                  style: RdText.small,
                                ),
                            ],
                          ),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: RdColors.link,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (badge case final badge?)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: badge,
                    ),
                  const Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: RdColors.text3,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The sets the game says to read before or after another one.
class StoryReadLinks extends StatelessWidget {
  const StoryReadLinks({
    required this.data,
    required this.step,
    required this.operators,
    required this.i18n,
    super.key,
  });

  final StoriesData data;
  final StorylineStep step;
  final StoryOperators operators;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final links = [
      for (final (label, ids) in [
        ('before', step.before),
        ('after', step.after),
      ])
        for (final id in ids)
          if (data.set(id) case final set?)
            StoryLinkRow(
              key: ValueKey('stories-$label-${step.setId}-$id'),
              caption: i18n.t('stories.lines.$label'),
              label: set.name,
              note: storySetLabel(i18n, set, operators),
              badge: StorySourceBadge.inLine(i18n, set.unreleasedSource),
              onTap: () => context.push(storySetPath(id)),
            ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: links,
    );
  }
}
