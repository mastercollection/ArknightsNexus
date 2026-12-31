import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/stories.dart';
import '../../../domain/packs/story_cast.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/number_format.dart';
import '../../shared/region_async.dart';
import '../../stories/stories_format.dart';
import '../../stories/stories_providers.dart';
import '../../stories/stories_tool.dart';
import '../../tools/tool_registry.dart';
import '../paradox/operator_extras_providers.dart';
import '../paradox/operator_extras_widgets.dart';
import 'operator_section.dart';

/// The stories an operator speaks in, from the region's `story_cast` pack,
/// which is loaded when the tab is opened.
const operatorAppearancesSection = OperatorSection(
  id: 'appearances',
  titleKey: 'rd.operators.detail2.sections.appearances',
  builder: _build,
  available: true,
);

/// How many stories show before "show all"; our own number. The median
/// operator speaks in four, a few in more than forty.
const _shownAppearances = 10;

Widget _build(BuildContext context, OperatorSectionContext section) {
  final id = section.operator.id;
  final i18n = section.i18n;
  return Consumer(
    builder: (context, ref, _) =>
        ref.watch(operatorAppearancesProvider(id)).orLoading.when(
              skipLoadingOnReload: true,
              loading: () => RdToolLoading(i18n: i18n),
              error: (error, _) => ToolFailureView(
                i18n: i18n,
                error: error,
                onRetry: () => retryOperatorAppearances(ref),
              ),
              data: (appearances) {
                final sets = appearances.sets;
                if (sets == null) {
                  return OperatorExtrasEmpty(
                    i18n: i18n,
                    titleKey: 'rd.operators.detail2.extras.noData',
                  );
                }
                return OperatorExtrasOwnerNote(
                  i18n: i18n,
                  owner: appearances.owner,
                  child: sets.isEmpty
                      ? OperatorExtrasEmpty(
                          i18n: i18n,
                          titleKey: 'rd.operators.detail2.appearances.empty',
                        )
                      : _Appearances(
                          key: ValueKey('operator-appearances-$id'),
                          sets: sets,
                          i18n: i18n,
                        ),
                );
              },
            ),
  );
}

class _Appearances extends ConsumerStatefulWidget {
  const _Appearances({required this.sets, required this.i18n, super.key});

  final List<(StorySet, StoryAppearance)> sets;
  final NexusI18n i18n;

  @override
  ConsumerState<_Appearances> createState() => _AppearancesState();
}

class _AppearancesState extends ConsumerState<_Appearances> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final sets = widget.sets;
    final operators =
        ref.watch(storyOperatorsProvider).valueOrNull ?? StoryOperators.empty;
    final linked = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == storiesTool.id && tool.available);
    final more = sets.length > _shownAppearances;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(
          i18n.t('rd.operators.detail2.appearances.note'),
          style: RdText.muted,
        ),
        RdAutoGrid(
          minTileWidth: 300,
          gap: 8,
          equalHeight: true,
          children: [
            for (final (set, appearance)
                in more && !_all ? sets.take(_shownAppearances) : sets)
              _AppearanceTile(
                key: ValueKey('operator-appearance-${set.id}'),
                set: set,
                appearance: appearance,
                operators: operators,
                i18n: i18n,
                onTap: linked ? () => context.push(storySetPath(set.id)) : null,
              ),
          ],
        ),
        if (more)
          RdButton(
            key: const ValueKey('operator-appearances-all'),
            label: _all
                ? i18n.t('rd.operators.detail2.appearances.showLess')
                : i18n.t(
                    'rd.operators.detail2.appearances.showAll',
                    {'count': sets.length},
                  ),
            onPressed: () => setState(() => _all = !_all),
          ),
      ],
    );
  }
}

class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile({
    required this.set,
    required this.appearance,
    required this.operators,
    required this.i18n,
    required this.onTap,
    super.key,
  });

  final StorySet set;
  final StoryAppearance appearance;
  final StoryOperators operators;
  final NexusI18n i18n;

  /// Null while the stories have no page.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // The chapter says that it is the main story; a date or a name needs
    // the kind next to it.
    final kind = i18n.t('stories.tab.${set.kind.name}');
    final place = storySetLabel(i18n, set, operators);
    final counts = [
      i18n.t(
        'rd.operators.detail2.appearances.lines',
        {'lines': formatWholeNumber(appearance.lines)},
      ),
      i18n.t(
        'rd.operators.detail2.appearances.episodes',
        {'episodes': appearance.episodes},
      ),
    ].join(' · ');
    return Semantics(
      button: onTap != null,
      child: Material(
        color: RdColors.surface2,
        borderRadius: BorderRadius.circular(RdRadii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 3,
                    children: [
                      Text(
                        set.chapter != null || place == kind
                            ? place
                            : '$kind · $place',
                        style: RdText.small,
                      ),
                      Text(
                        set.name,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                      Text(counts, style: RdText.muted),
                    ],
                  ),
                ),
                if (onTap != null)
                  const Icon(
                    Icons.chevron_right,
                    size: 20,
                    color: RdColors.text3,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
