import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/account_profile.dart';
import '../../domain/recruit_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/recruit_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/operator_favorites.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'reader/tag_reader_button.dart';
import 'recruit_providers.dart';
import 'recruit_sheets.dart';
import 'recruit_tool.dart';
import 'recruit_widgets.dart';

/// The recruitment calculator: the tags of a recruitment slot on one side,
/// what every combination of them can return on the other.
///
/// With [operatorId] (the link of an operator's page) the page opens on that
/// operator's combinations.
class RecruitScreen extends ConsumerStatefulWidget {
  const RecruitScreen({this.operatorId, super.key});

  static const routeName = 'recruit';

  final String? operatorId;

  @override
  ConsumerState<RecruitScreen> createState() => _RecruitScreenState();
}

class _RecruitScreenState extends ConsumerState<RecruitScreen> {
  /// The operator whose lookup this page already opened by itself.
  String? _lookedUp;

  void _openOperator(String operatorId) =>
      context.push('/operators/${Uri.encodeComponent(operatorId)}');

  void _openLookup(String operatorId) {
    if (mounted) {
      showRecruitLookupSheet(context, operatorId: operatorId);
    }
  }

  /// Opens the lookup of the linked operator once the data is there.
  void _followLink() {
    final operatorId = widget.operatorId?.trim() ?? '';
    if (operatorId.isEmpty || _lookedUp == operatorId) {
      return;
    }
    _lookedUp = operatorId;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _openLookup(operatorId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final view = ref.watch(recruitViewProvider);
    final expanded = context.rdLayout == RdLayout.expanded;
    final ready = view.valueOrNull?.engine.data.isUsable ?? false;
    if (ready) {
      _followLink();
    }

    final Widget body = switch (view.orLoading) {
      AsyncData(:final value) when value.engine.data.isUsable => expanded
          ? _TwoPanes(
              view: value,
              i18n: i18n,
              onOpenOperator: _openOperator,
              onLookup: _openLookup,
            )
          : _OnePane(
              view: value,
              i18n: i18n,
              onOpenOperator: _openOperator,
              onLookup: _openLookup,
            ),
      AsyncData(:final value) => _Padded(
          child: RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            title: i18n.t('recruit.data.missing.title'),
            message: i18n.t('recruit.data.missing.message'),
            detail: value.engine.data.problem,
            action: RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: () => ref.invalidate(regionSnapshotOfProvider),
            ),
          ),
        ),
      AsyncError(:final error) => _Padded(
          child: ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () {
              ref.invalidate(regionSnapshotOfProvider);
              ref.invalidate(recruitViewOfProvider);
            },
          ),
        ),
      _ => _Padded(child: RdToolLoading(i18n: i18n)),
    };

    return RdToolPage(
      title: i18n.t(recruitTool.titleKey),
      subtitle: i18n.t(recruitTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        if (ready)
          RdIconButton(
            key: const Key('recruit-rules'),
            icon: Icons.help_outline,
            tooltip: i18n.t('recruit.rules.title'),
            onPressed: () => showRecruitRulesSheet(context),
          ),
      ],
      child: body,
    );
  }
}

/// A state panel at the top of the page's body.
class _Padded extends StatelessWidget {
  const _Padded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: child,
      ),
    );
  }
}

/// Phones and narrow windows: one list with the picker above the results.
/// The picker fills a phone's screen, so it says what the selection gives
/// and a tap on that scrolls to the results.
class _OnePane extends ConsumerStatefulWidget {
  const _OnePane({
    required this.view,
    required this.i18n,
    required this.onOpenOperator,
    required this.onLookup,
  });

  final RecruitView view;
  final NexusI18n i18n;
  final ValueChanged<String> onOpenOperator;
  final ValueChanged<String> onLookup;

  @override
  ConsumerState<_OnePane> createState() => _OnePaneState();
}

class _OnePaneState extends ConsumerState<_OnePane> {
  final _resultsKey = GlobalKey();

  void _showResults() {
    final target = _resultsKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final results = _Results.of(ref, widget.view);
    final compact = context.rdLayout == RdLayout.compact;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        // One item, so the results' heading is built whenever the picker
        // is and the jump finds it.
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Shortcuts(
              i18n: i18n,
              onLookup: widget.onLookup,
              short: compact,
            ),
            const SizedBox(height: 12),
            _TagPicker(
              view: widget.view,
              i18n: i18n,
              dense: compact,
              summary: results.summary(i18n),
              onShowResults: _showResults,
            ),
            const SizedBox(height: 16),
            KeyedSubtree(key: _resultsKey, child: results.header(i18n)),
          ],
        ),
        const SizedBox(height: 12),
        ...results.items(
          i18n,
          widget.onOpenOperator,
          collapsedCount: compact ? 6 : 12,
        ),
      ],
    );
  }
}

/// Wide windows: the picker stays in view beside the scrolling results.
class _TwoPanes extends ConsumerWidget {
  const _TwoPanes({
    required this.view,
    required this.i18n,
    required this.onOpenOperator,
    required this.onLookup,
  });

  final RecruitView view;
  final NexusI18n i18n;
  final ValueChanged<String> onOpenOperator;
  final ValueChanged<String> onLookup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = _Results.of(ref, view);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 440,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TagPicker(view: view, i18n: i18n),
                const SizedBox(height: 12),
                _Shortcuts(i18n: i18n, onLookup: onLookup),
              ],
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              results.header(i18n),
              const SizedBox(height: 12),
              ...results.items(i18n, onOpenOperator),
            ],
          ),
        ),
      ],
    );
  }
}

/// The links to the three lists beside the calculator.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts({
    required this.i18n,
    required this.onLookup,
    this.short = false,
  });

  final NexusI18n i18n;
  final ValueChanged<String> onLookup;

  /// The short labels (phones), with which the three fit one row of a
  /// 390 px screen in every language. A narrower screen wraps them: a link
  /// is never out of view.
  final bool short;

  @override
  Widget build(BuildContext context) {
    Widget link(String id, IconData icon, VoidCallback onPressed) => RdChip(
          key: Key('recruit-open-$id'),
          label: i18n.t(short ? 'recruit.$id.short' : 'recruit.$id.open'),
          leading: Icon(icon, size: 16, color: RdColors.text2),
          height: 40,
          onPressed: onPressed,
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        link(
          'guaranteed',
          Icons.verified_outlined,
          () => showRecruitGuaranteedSheet(context),
        ),
        link(
          'lookup',
          Icons.person_search_outlined,
          () => showRecruitLookupSheet(context),
        ),
        link(
          'watch',
          Icons.star_outline,
          () => showRecruitWatchSheet(context, onLookup: onLookup),
        ),
      ],
    );
  }
}

/// The tags in four groups, the count of marked ones and the quick input.
class _TagPicker extends ConsumerStatefulWidget {
  const _TagPicker({
    required this.view,
    required this.i18n,
    this.dense = false,
    this.summary,
    this.onShowResults,
  });

  final RecruitView view;
  final NexusI18n i18n;

  /// Smaller chips and gaps, so the picker fits a phone's screen.
  final bool dense;

  /// What the selection gives, shown as a button that calls
  /// [onShowResults]; none while nothing is marked.
  final String? summary;
  final VoidCallback? onShowResults;

  @override
  ConsumerState<_TagPicker> createState() => _TagPickerState();
}

class _TagPickerState extends ConsumerState<_TagPicker> {
  final _input = TextEditingController();

  /// The tags the text in the field marked. Taking a word away clears its
  /// tag again; a tag marked by a tap is not touched.
  List<int> _typed = const [];

  /// Whether the selection is changing because of the text in the field.
  bool _typing = false;

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _onInput(String text) {
    final notifier = ref.read(recruitSelectionProvider.notifier);
    final named = matchRecruitTags(text, widget.view.engine.data.tags);
    final kept = <int>[];
    _typing = true;
    try {
      for (final tagId in _typed) {
        if (named.contains(tagId)) {
          kept.add(tagId);
        } else {
          notifier.deselect(tagId);
        }
      }
      for (final tagId in named) {
        if (!kept.contains(tagId) && notifier.select(tagId)) {
          kept.add(tagId);
        }
      }
    } finally {
      _typing = false;
    }
    _typed = kept;
  }

  /// A tap on a chip or a row of a list took away a tag the field's text
  /// had marked: the text no longer says what is marked, so it goes, and
  /// what is typed next is read afresh.
  void _onSelection(RecruitSelection selection) {
    if (!_typing && _typed.any((id) => !selection.tagIds.contains(id))) {
      _typed = const [];
      _input.clear();
    }
  }

  /// Enter keeps what was typed and empties the field for the next tags.
  void _commit() {
    _typed = const [];
    _input.clear();
  }

  void _clear() {
    _typed = const [];
    _input.clear();
    ref.read(recruitSelectionProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final engine = widget.view.engine;
    ref.listen(recruitSelectionProvider, (_, next) => _onSelection(next));
    final selection = ref.watch(recruitSelectionProvider);
    final band = engine.shorterBand(selection.maxMinutes);
    final marked = {
      for (final tagId in selection.tagIds)
        if (engine.tag(tagId) != null) tagId,
    };
    final full = selection.isFull;
    final dense = widget.dense;
    final gap = dense ? 6.0 : 8.0;
    final summary = widget.summary;

    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: RdHeading(i18n.t('recruit.tags.title'))),
              if (TagReaderButton.maybeOf(ref) case final reader?) ...[
                reader,
                const SizedBox(width: 8),
              ],
              Semantics(
                label: i18n.t('recruit.tags.count', {
                  'count': marked.length,
                  'limit': recruitTagLimit,
                }),
                excludeSemantics: true,
                child: RdPill(
                  key: const Key('recruit-count'),
                  label: '${marked.length}/$recruitTagLimit',
                  color: full ? RdColors.accentSoft : RdColors.surface3,
                  textColor: full ? RdColors.accentText : RdColors.text2,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              RdButton(
                key: const Key('recruit-clear'),
                label: i18n.t('recruit.tags.clear'),
                icon: Icons.restart_alt,
                variant: RdButtonVariant.ghost,
                height: 36,
                onPressed:
                    selection.tagIds.isEmpty && band == null ? null : _clear,
              ),
            ],
          ),
          if (band != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RecruitTimePill(
                key: const Key('recruit-time'),
                label: recruitBandTime(i18n, engine, band),
                removeLabel: i18n.t('recruit.time.reset', {
                  'time': recruitTime(engine.longestBand.maxMinutes),
                }),
                onRemove: () => ref
                    .read(recruitSelectionProvider.notifier)
                    .setMaxMinutes(null),
              ),
            ),
          ],
          if (summary != null && widget.onShowResults != null) ...[
            const SizedBox(height: 10),
            RdButton(
              key: const Key('recruit-summary'),
              label: summary,
              icon: Icons.arrow_downward,
              variant: RdButtonVariant.tonal,
              height: 40,
              expand: true,
              onPressed: widget.onShowResults,
            ),
          ],
          SizedBox(height: dense ? 10 : 12),
          RdSearchField(
            key: const Key('recruit-input'),
            controller: _input,
            hintText: i18n.t('recruit.tags.input'),
            onChanged: _onInput,
            onSubmitted: (_) => _commit(),
            height: dense ? 40 : 44,
          ),
          const SizedBox(height: 6),
          Text(
            i18n.t(full ? 'recruit.tags.full' : 'recruit.tags.inputHelp', {
              'limit': recruitTagLimit,
            }),
            style: RdText.caption.copyWith(
              color: full ? RdColors.accentText : RdColors.text3,
            ),
          ),
          for (final group in RecruitTagGroup.values)
            if (engine.tagsIn(group) case final tags when tags.isNotEmpty) ...[
              SizedBox(height: dense ? 10 : 14),
              Text(
                i18n.t('recruit.group.${group.name}'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text3,
                ),
              ),
              SizedBox(height: gap),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final tag in tags) _chip(tag, marked, full),
                ],
              ),
            ],
        ],
      ),
    );
  }

  Widget _chip(RecruitTag tag, Set<int> marked, bool full) {
    final selected = marked.contains(tag.id);
    final chip = RdChip(
      key: Key('recruit-tag-${tag.id}'),
      label: tag.name,
      selected: selected,
      height: widget.dense ? 34 : 38,
      onPressed: () =>
          ref.read(recruitSelectionProvider.notifier).toggle(tag.id),
    );
    // A sixth tag is refused; the others stay where the user knows them.
    return full && !selected ? Opacity(opacity: 0.45, child: chip) : chip;
  }
}

/// The results of the current selection and what the list shows of them.
class _Results {
  _Results({
    required this.view,
    required this.selection,
    required this.band,
    required this.all,
    required this.account,
    required this.favorites,
    required this.onHideLow,
  });

  factory _Results.of(WidgetRef ref, RecruitView view) {
    final selection = ref.watch(recruitSelectionProvider);
    final band = view.engine.shorterBand(selection.maxMinutes);
    return _Results(
      view: view,
      selection: selection,
      band: band,
      all: view.engine.combinations(selection.tagIds, atMost: band),
      account: ref.watch(accountProfileProvider).valueOrNull,
      favorites:
          ref.watch(operatorFavoritesProvider).valueOrNull ?? const <String>{},
      onHideLow: ref.read(recruitSelectionProvider.notifier).setHideLow,
    );
  }

  final RecruitView view;
  final RecruitSelection selection;

  /// The time band the selection is judged in when it is not the longest.
  final RecruitBand? band;

  /// Highest guarantee first.
  final List<RecruitCombination> all;
  final AccountProfile? account;
  final Set<String> favorites;
  final ValueChanged<bool> onHideLow;

  late final List<RecruitCombination> shown = selection.hideLow
      ? [
          for (final result in all)
            if (result.guaranteedRarity >= recruitHighRarity) result,
        ]
      : all;

  /// "20 combinations, best 5★ guaranteed" for what the list shows; null
  /// without results.
  String? summary(NexusI18n i18n) {
    if (all.isEmpty) {
      return null;
    }
    final listed = shown.isEmpty ? all : shown;
    final best = listed.first;
    return i18n.t('recruit.results.summary', {
      'count': listed.length,
      'guarantee': i18n.t(
        best.singleRarity
            ? 'recruit.guarantee.exact'
            : 'recruit.guarantee.atLeast',
        {'rarity': recruitStars(i18n, best.guaranteedRarity)},
      ),
    });
  }

  /// The recruitment time the results are for, and what a card's time
  /// note means next to it.
  String _basis(NexusI18n i18n) {
    final engine = view.engine;
    final longest = recruitTime(engine.longestBand.maxMinutes);
    final band = this.band;
    if (band == null) {
      return i18n.t('recruit.results.basis', {'time': longest});
    }
    return identical(band, engine.bands.first)
        ? i18n.t('recruit.results.basisAtMost', {
            'time': recruitTime(band.maxMinutes),
            'longest': longest,
          })
        : i18n.t('recruit.results.basisBetween', {
            'from': recruitTime(band.minMinutes),
            'to': recruitTime(band.maxMinutes),
            'longest': longest,
          });
  }

  /// The heading of the results with the switches that hide low ones and
  /// count the coming operators.
  Widget header(NexusI18n i18n) {
    final engine = view.engine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (engine.data.problem != null) ...[
          RdNotice(
            text: i18n.t('recruit.data.partial'),
            tone: RdNoticeTone.warn,
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: RdHeading(
                all.isEmpty
                    ? i18n.t('recruit.results.title')
                    : i18n.t(
                        'recruit.results.count',
                        {'count': shown.length},
                      ),
              ),
            ),
            const SizedBox(width: 8),
            RdChip(
              key: const Key('recruit-hide-low'),
              label: i18n.t(
                'recruit.results.hideLow',
                {'rarity': recruitStars(i18n, recruitHighRarity)},
              ),
              selected: selection.hideLow,
              leading: Icon(
                selection.hideLow
                    ? Icons.check_box_outlined
                    : Icons.check_box_outline_blank,
                size: 16,
                color: selection.hideLow ? RdColors.accentText : RdColors.text3,
              ),
              onPressed: () => onHideLow(!selection.hideLow),
            ),
          ],
        ),
        RecruitComingSwitch(
          view: view,
          i18n: i18n,
          padding: const EdgeInsets.only(top: 8),
        ),
        if (all.isNotEmpty && engine.hasTimes) ...[
          const SizedBox(height: 6),
          Text(
            _basis(i18n),
            key: const Key('recruit-basis'),
            style: RdText.caption,
          ),
        ],
      ],
    );
  }

  /// The result cards, or the state that stands in for them.
  List<Widget> items(
    NexusI18n i18n,
    ValueChanged<String> onOpenOperator, {
    int collapsedCount = 12,
  }) {
    final hidden = all.length - shown.length;
    return [
      if (all.isEmpty)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('recruit.results.empty.title'),
          message: i18n.t(
            'recruit.results.empty.message',
            {'limit': recruitTagLimit, 'size': recruitCombinationSize},
          ),
        )
      else if (shown.isEmpty)
        RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t(
            'recruit.results.allHidden.title',
            {'rarity': recruitStars(i18n, recruitHighRarity)},
          ),
          message: i18n.t('recruit.results.allHidden.message'),
        ),
      for (final (index, result) in shown.indexed) ...[
        if (index > 0) const SizedBox(height: 10),
        RecruitCombinationCard(
          key: ValueKey('recruit-result-${result.tagIds.join('-')}'),
          combination: result,
          change: view.changeOf(result, atMost: band),
          view: view,
          i18n: i18n,
          account: account,
          favorites: favorites,
          collapsedCount: collapsedCount,
          onOpenOperator: onOpenOperator,
        ),
      ],
      if (hidden > 0 && shown.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          i18n.t('recruit.results.hidden', {
            'count': hidden,
            'rarity': recruitStars(i18n, recruitHighRarity),
          }),
          key: const Key('recruit-hidden'),
          style: RdText.caption,
        ),
      ],
    ];
  }
}
