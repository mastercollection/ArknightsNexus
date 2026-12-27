import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_filter.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// The squads of a theme with their upgrades.
class RogueSquadsTab extends StatelessWidget {
  const RogueSquadsTab({required this.guide, required this.i18n, super.key});

  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RogueTabScroll(
      name: 'squads',
      children: [
        RdAutoGrid(
          minTileWidth: 420,
          children: [
            for (final squad in guide.squads)
              _SquadCard(squad: squad, i18n: i18n),
          ],
        ),
      ],
    );
  }
}

class _SquadCard extends StatelessWidget {
  const _SquadCard({required this.squad, required this.i18n});

  final RogueSquad squad;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final levels = squad.levels;
    return RdCard.tile(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(
            Text(squad.name, style: RdText.sectionTitle),
            source: squad.unreleasedSource,
            i18n: i18n,
          ),
          for (final (index, level) in levels.indexed) ...[
            SizedBox(height: index == 0 ? 6 : 12),
            if (levels.length > 1) ...[
              _Title(
                Text(
                  index == 0
                      ? i18n.t('rogue.squad.base')
                      : i18n.t('rogue.squad.upgrade', {'level': index}),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: RdColors.accentText,
                  ),
                ),
                source: level.unreleasedSource,
                i18n: i18n,
              ),
              const SizedBox(height: 2),
            ],
            RogueText(level.effect),
            if (level.unlock.isNotEmpty) ...[
              const SizedBox(height: 4),
              RogueNoteLine(
                icon: Icons.lock_outline,
                text: i18n.t('rogue.unlock', {'text': level.unlock}),
              ),
            ],
          ],
          if (squad.outcomes.isNotEmpty) ...[
            const SizedBox(height: 12),
            _Outcomes(outcomes: squad.outcomes, i18n: i18n),
          ],
        ],
      ),
    );
  }
}

/// A card's title with the badge of an entry only a region ahead has.
class _Title extends StatelessWidget {
  const _Title(this.title, {required this.source, required this.i18n});

  final Widget title;
  final String? source;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final source = this.source;
    return source == null
        ? title
        : Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              title,
              RogueUnreleasedBadge(source: source, i18n: i18n),
            ],
          );
  }
}

class _Outcomes extends StatefulWidget {
  const _Outcomes({required this.outcomes, required this.i18n});

  final List<String> outcomes;
  final NexusI18n i18n;

  @override
  State<_Outcomes> createState() => _OutcomesState();
}

class _OutcomesState extends State<_Outcomes> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: RdButton(
            label: widget.i18n.t(
              'rogue.squad.outcomes',
              {'count': widget.outcomes.length},
            ),
            icon: _open ? Icons.expand_less : Icons.expand_more,
            variant: RdButtonVariant.ghost,
            height: 40,
            onPressed: () => setState(() => _open = !_open),
          ),
        ),
        if (_open)
          for (final outcome in widget.outcomes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: RdInset(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: RogueText(outcome),
              ),
            ),
      ],
    );
  }
}

/// The modes and difficulty grades with their rules and what a run starts
/// with.
class RogueDifficultyTab extends StatelessWidget {
  const RogueDifficultyTab({
    required this.guide,
    required this.i18n,
    super.key,
  });

  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RogueTabScroll(
      name: 'difficulty',
      children: [
        for (final mode in guide.modes) ...[
          RogueSectionHeader(
            title: mode.name,
            note: [
              if (mode.text.isNotEmpty) mode.text,
              if (mode.grades.length > 1) i18n.t('rogue.grade.note'),
            ].join('\n').nullIfEmpty,
          ),
          RdCard.tile(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, grade) in mode.grades.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, color: RdColors.hairline),
                  _GradeRow(
                    grade: grade,
                    numbered: mode.grades.length > 1,
                    // Said once, then only where it changes.
                    start: index > 0 &&
                            mapEquals(
                              mode.grades[index - 1].start,
                              grade.start,
                            )
                        ? const {}
                        : grade.start,
                    summary: index > 0 &&
                            mode.grades[index - 1].summary == grade.summary
                        ? ''
                        : grade.summary,
                    guide: guide,
                    i18n: i18n,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
        ],
      ],
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({
    required this.grade,
    required this.numbered,
    required this.start,
    required this.summary,
    required this.guide,
    required this.i18n,
  });

  final RogueGrade grade;
  final bool numbered;
  final Map<RogueResource, int> start;
  final String summary;
  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (numbered)
            SizedBox(
              width: 34,
              child: Text(
                '${grade.grade}',
                style: RdText.mono(
                  fontSize: 16,
                  color: RdColors.accentText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (grade.unreleasedSource case final source?) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: RogueUnreleasedBadge(source: source, i18n: i18n),
                  ),
                  const SizedBox(height: 6),
                ],
                RogueText(
                  grade.rule,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: RdColors.text,
                  ),
                ),
                if (summary.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  RogueText(
                    summary,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: RdColors.text3,
                    ),
                  ),
                ],
                if (start.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(i18n.t('rogue.grade.start'), style: RdText.small),
                      for (final MapEntry(key: resource, value: amount)
                          in start.entries)
                        RdPill(
                          label: '${guide.resources[resource] ?? i18n.t(
                                'rogue.resource.${resource.name}',
                              )} $amount',
                        ),
                    ],
                  ),
                ],
                if (grade.unlock.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  RogueNoteLine(
                    icon: Icons.lock_outline,
                    text: i18n.t('rogue.unlock', {'text': grade.unlock}),
                  ),
                ],
              ],
            ),
          ),
          if (grade.scorePercent > 0) ...[
            const SizedBox(width: 10),
            Tooltip(
              message: i18n.t('rogue.grade.score'),
              child: RdPill(
                label: i18n.t(
                  'rogue.grade.scoreValue',
                  {'percent': grade.scorePercent},
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The endings with the game's text, their last operations and the hints of
/// the stories they unlock.
class RogueEndingsTab extends StatelessWidget {
  const RogueEndingsTab({
    required this.topicId,
    required this.guide,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RogueTabScroll(
      name: 'endings',
      children: [
        RdAutoGrid(
          minTileWidth: 460,
          children: [
            for (final ending in guide.endings)
              _EndingCard(
                topicId: topicId,
                guide: guide,
                ending: ending,
                i18n: i18n,
              ),
          ],
        ),
      ],
    );
  }
}

class _EndingCard extends StatelessWidget {
  const _EndingCard({
    required this.topicId,
    required this.guide,
    required this.ending,
    required this.i18n,
  });

  final String topicId;
  final RogueGuide guide;
  final RogueEnding ending;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title(
            RdHeading(ending.name, fontSize: 16),
            source: ending.unreleasedSource,
            i18n: i18n,
          ),
          const SizedBox(height: 8),
          RogueText(ending.text),
          if (ending.change.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(i18n.t('rogue.ending.change'), style: RdText.small),
            const SizedBox(height: 4),
            RogueText(ending.change),
          ],
          if (ending.operations.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(i18n.t('rogue.ending.operations'), style: RdText.small),
            const SizedBox(height: 6),
            for (final id in ending.operations)
              if (guide.operation(id) case final operation?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: RogueLink(
                    key: ValueKey('rogue-ending-op-${ending.id}-$id'),
                    label: operation.name,
                    badge: RogueUnreleasedBadge.inLine(
                      i18n,
                      operation.unreleasedSource,
                    ),
                    note: rogueBriefingRule(operation.text),
                    onTap: () => context.push(rogueOperationPath(topicId, id)),
                  ),
                ),
          ],
          if (ending.stories.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(i18n.t('rogue.ending.stories'), style: RdText.small),
            const SizedBox(height: 6),
            for (final story in ending.stories)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: RdInset(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        story.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                      if (story.unlock.isNotEmpty) RogueText(story.unlock),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
