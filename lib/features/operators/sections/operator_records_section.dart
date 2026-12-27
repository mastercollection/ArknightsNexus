import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/operator_extras.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../../stories/stories_providers.dart';
import '../../stories/stories_tool.dart';
import '../../tools/tool_registry.dart';
import '../operator_detail_widgets.dart';
import '../paradox/operator_extras_widgets.dart';
import 'operator_files_section.dart';
import 'operator_section.dart';

/// The operator records (story sets) of an operator: what each is about,
/// what opens it, and the way into the reader. Loads the operator's shard of
/// the `operator_extras` pack when the tab is opened.
const operatorRecordsSection = OperatorSection(
  id: 'records',
  titleKey: 'rd.operators.detail2.sections.records',
  builder: _build,
  available: true,
);

Widget _build(BuildContext context, OperatorSectionContext section) {
  final i18n = section.i18n;
  return OperatorExtrasLoader(
    operatorId: section.operator.id,
    i18n: i18n,
    emptyKey: 'rd.operators.detail2.records.empty',
    builder: (context, extras) => extras.records.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final record in extras.records)
                _RecordCard(
                  key: ValueKey('operator-record-${record.id}'),
                  record: record,
                  i18n: i18n,
                ),
            ],
          ),
  );
}

class _RecordCard extends ConsumerWidget {
  const _RecordCard({required this.record, required this.i18n, super.key});

  final OperatorRecordSet record;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = record.unreleasedSource;
    final hasReader = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == storiesTool.id && tool.available);
    // The region's own records are in its archive. One of a region ahead
    // has a page only when the archive lists it as well; until the archive
    // is loaded nothing can be said about it.
    final archive = hasReader && source != null
        ? ref.watch(storiesDataProvider).orLoading
        : null;
    final stories = archive?.valueOrNull;
    final readable =
        hasReader && (source == null || stories?.set(record.id) != null);
    return RdInset.section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          DetailHeaderWrap(
            children: [
              RdHeading(record.name, color: RdColors.heading),
              for (final condition in record.unlock)
                ...operatorTextUnlockChips(condition, const {}, i18n),
            ],
          ),
          if (source != null)
            OperatorTextSourceNote(i18n: i18n, source: source),
          for (final (index, story) in record.stories.indexed)
            _StoryRow(
              // The set has the only name; its stories have a number.
              name: record.stories.length < 2
                  ? record.name
                  : '${record.name} (${index + 1}/${record.stories.length})',
              number: record.stories.length < 2 ? null : index + 1,
              intro: story.intro,
              i18n: i18n,
              onRead: readable
                  ? () => context.push(
                        storyEpisodePath(
                          record.id,
                          storyEpisodeIdOf(story.script),
                        ),
                      )
                  : null,
            ),
          if (stories != null && !readable)
            Text(
              i18n.t('rd.operators.detail2.records.later'),
              style: RdText.small,
            ),
          if (archive case AsyncError(:final error) when stories == null)
            ToolFailureView(
              i18n: i18n,
              error: error,
              layout: RdStateLayout.inline,
              onRetry: () => ref.invalidate(storiesDataOfProvider),
            ),
        ],
      ),
    );
  }
}

/// The game's line about a story, and the button that opens it.
class _StoryRow extends StatelessWidget {
  const _StoryRow({
    required this.name,
    required this.number,
    required this.intro,
    required this.i18n,
    required this.onRead,
  });

  final String name;

  /// Which story of its set this is; null for the only one.
  final int? number;
  final String intro;
  final NexusI18n i18n;

  /// Null while there is no page to open.
  final VoidCallback? onRead;

  @override
  Widget build(BuildContext context) {
    final onRead = this.onRead;
    final read = i18n.t('rd.operators.detail2.records.read');
    return Row(
      spacing: 12,
      children: [
        if (number case final number?)
          Text(
            '$number',
            style: RdText.mono(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: RdColors.text3,
            ),
          ),
        Expanded(child: Text(intro, style: detailBodyStyle)),
        if (onRead != null)
          Semantics(
            button: true,
            label: i18n.t(
              'rd.operators.detail2.records.readNamed',
              {'name': name},
            ),
            onTap: onRead,
            excludeSemantics: true,
            child: RdButton(
              label: read,
              icon: Icons.menu_book_outlined,
              variant: RdButtonVariant.tonal,
              onPressed: onRead,
            ),
          ),
      ],
    );
  }
}
