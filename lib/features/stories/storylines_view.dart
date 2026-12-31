import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/stories.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'stories_tool.dart';
import 'stories_widgets.dart';

/// The game's storylines, one below the other: a tap opens one and lists its
/// sets in the game's order.
class StorylinesSliver extends StatelessWidget {
  const StorylinesSliver({
    required this.data,
    required this.operators,
    required this.i18n,
    required this.open,
    required this.onToggle,
    super.key,
  });

  final StoriesData data;
  final StoryOperators operators;
  final NexusI18n i18n;

  /// The opened lines, by id.
  final Set<String> open;
  final ValueChanged<String> onToggle;

  static const _maxWidth = 860.0;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[
      RdNotice(text: i18n.t('stories.lines.note')),
      for (final line in data.storylines) ...[
        _LineHeader(
          key: ValueKey('stories-line-${line.id}'),
          line: line,
          count: data.countOn(line),
          open: open.contains(line.id),
          i18n: i18n,
          onTap: () => onToggle(line.id),
        ),
        if (open.contains(line.id))
          for (final (index, step) in line.steps.indexed)
            if (data.set(step.setId) case final set?)
              _Step(
                key: ValueKey('stories-step-${set.id}'),
                number: data.numberOf((line: line, index: index)),
                step: step,
                set: set,
                data: data,
                operators: operators,
                i18n: i18n,
              ),
      ],
    ];
    return SliverList.separated(
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, index) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: SizedBox(width: double.infinity, child: rows[index]),
        ),
      ),
    );
  }
}

class _LineHeader extends StatelessWidget {
  const _LineHeader({
    required this.line,
    required this.count,
    required this.open,
    required this.i18n,
    required this.onTap,
    super.key,
  });

  final Storyline line;

  /// The region's own sets on it.
  final int count;
  final bool open;
  final NexusI18n i18n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      expanded: open,
      child: StoryTile(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(line.name, style: RdText.sectionTitle),
                  if (line.independent) ...[
                    const SizedBox(height: 2),
                    Text(
                      i18n.t('stories.lines.independent'),
                      style: RdText.small,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              i18n.t('stories.lines.count', {'count': count}),
              style: RdText.muted,
            ),
            const SizedBox(width: 8),
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              size: 20,
              color: RdColors.text3,
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.step,
    required this.set,
    required this.data,
    required this.operators,
    required this.i18n,
    super.key,
  });

  /// Null for a set of a region ahead, which counts for nothing here.
  final int? number;
  final StorylineStep step;
  final StorySet set;
  final StoriesData data;
  final StoryOperators operators;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (step.act.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
            child: Semantics(
              header: true,
              child: Text(step.act, style: RdText.eyebrow),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 34,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  '${number ?? ''}',
                  textAlign: TextAlign.center,
                  style: RdText.muted,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StoryTile(
                    onTap: () => context.push(storySetPath(set.id)),
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        StoryLabelLine(
                          label: storySetLabel(i18n, set, operators),
                          style: RdText.small,
                          source: set.unreleasedSource,
                          i18n: i18n,
                        ),
                        Text(
                          set.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: RdColors.text,
                          ),
                        ),
                        if (set.tags.isNotEmpty)
                          Text(set.tags.join(' · '), style: RdText.small),
                      ],
                    ),
                  ),
                  if (step.before.isNotEmpty || step.after.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    StoryReadLinks(
                      data: data,
                      step: step,
                      operators: operators,
                      i18n: i18n,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
