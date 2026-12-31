import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'app_prefs.dart';
import 'operator_search.dart';
import 'region_async.dart';

/// Lets the user pick one operator: a full-height sheet on phones, a dialog
/// on wider windows. Completes with its id, or with null when the sheet is
/// closed.
///
/// [disabled] operators are listed but cannot be picked (already in the
/// team); the ones [where] refuses are not listed.
Future<String?> showOperatorPicker(
  BuildContext context, {
  required String title,
  Set<String> disabled = const {},
  bool Function(OperatorSummary operator)? where,
}) {
  return _show<String>(
    context,
    _OperatorPicker(title: title, disabled: disabled, where: where),
  );
}

/// Lets the user pick several operators, [max] at most. Completes with their
/// ids in the order they were picked, starting with [selected], or with null
/// when it is closed without confirming.
Future<List<String>?> showOperatorMultiPicker(
  BuildContext context, {
  required String title,
  List<String> selected = const [],
  int? max,
  bool Function(OperatorSummary operator)? where,
}) {
  return _show<List<String>>(
    context,
    _OperatorPicker(title: title, selected: selected, max: max, where: where),
  );
}

Future<T?> _show<T>(BuildContext context, Widget picker) {
  return showRdSheet<T>(
    context: context,
    maxWidth: 680,
    dialogMaxHeight: _dialogMaxHeight,
    builder: (_) => picker,
  );
}

const _dialogMaxHeight = 760.0;

/// Below these heights of the picker's body (a keyboard, a phone on its
/// side) the chips scroll with the list, then the portraits of the picked
/// operators go, then the row of the buttons.
const _roomForChips = 420.0;
const _roomForSelection = 260.0;
const _roomForButtons = 160.0;

/// The region's operators as the operator list has them, newest first.
final _operatorsOfProvider = FutureProvider.autoDispose
    .family<List<OperatorSummary>, RegionCode>((ref, region) async {
  ref.watch(dataRevisionProvider);
  final operators = await ref
      .watch(operatorServiceProvider)
      .listOperators(OperatorQuery(region: region));
  return [
    ...operators.where((operator) => !operator.isUnreleased),
    ...operators.where((operator) => operator.isUnreleased),
  ];
});

/// [_operatorsOfProvider] of the selected region.
final _operatorsProvider = ofSelectedRegionAutoDispose(_operatorsOfProvider);

/// The professions in the game's order.
const _professions = [
  'Vanguard',
  'Guard',
  'Defender',
  'Sniper',
  'Caster',
  'Medic',
  'Supporter',
  'Specialist',
];

class _OperatorPicker extends ConsumerStatefulWidget {
  const _OperatorPicker({
    required this.title,
    this.disabled = const {},
    this.selected,
    this.max,
    this.where,
  });

  final String title;
  final Set<String> disabled;

  /// Null picks one operator.
  final List<String>? selected;
  final int? max;
  final bool Function(OperatorSummary operator)? where;

  @override
  ConsumerState<_OperatorPicker> createState() => _OperatorPickerState();
}

class _OperatorPickerState extends ConsumerState<_OperatorPicker> {
  final _query = TextEditingController();
  final _list = ScrollController();
  Set<String> _class = const {};
  Set<int> _rarity = const {};
  bool _ownedOnly = false;
  late final List<String> _picked = {...?widget.selected}.toList();

  // The search text of every operator, folded once per list.
  OperatorSearchIndex? _index;
  Object? _indexKey;

  bool get _multi => widget.selected != null;

  bool get _isFull {
    final max = widget.max;
    return max != null && _picked.length >= max;
  }

  @override
  void dispose() {
    _query.dispose();
    _list.dispose();
    super.dispose();
  }

  /// Applies a change of the search or a filter and shows the best matches.
  void _filter(VoidCallback change) {
    setState(change);
    if (_list.hasClients) {
      _list.jumpTo(0);
    }
  }

  void _tap(OperatorSummary operator) {
    if (!_multi) {
      Navigator.of(context).pop(operator.id);
      return;
    }
    setState(() {
      if (!_picked.remove(operator.id)) {
        _picked.add(operator.id);
      }
    });
  }

  List<OperatorSummary> _matches(
    List<OperatorSummary> operators,
    NexusI18n i18n,
  ) {
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final where = widget.where;
    final listed = [
      for (final operator in operators)
        if ((includeUnreleased || !operator.isUnreleased) &&
            (_class.isEmpty || _class.contains(operator.profession)) &&
            (_rarity.isEmpty || _rarity.contains(operator.rarity)) &&
            (!_ownedOnly ||
                account == null ||
                account.operator(operator.id) != null) &&
            (where == null || where(operator)))
          operator,
    ];

    // Skill and talent names come with the whole snapshot, a moment later.
    final names = ref.watch(operatorSearchNamesProvider).valueOrNull;
    final needle = operatorSearchNeedle(_query.text);
    if (needle.isEmpty) {
      return listed;
    }
    final key = (operators, names, i18n.region);
    if (_index == null || _indexKey != key) {
      _index = OperatorSearchIndex(operators, i18n, names: names ?? const {});
      _indexKey = key;
    }
    // Name matches first; the list's own order within a rank.
    final byRank = SplayTreeMap<int, List<OperatorSummary>>();
    for (final operator in listed) {
      final hit = _index!.hit(operator.id, needle);
      if (hit != null) {
        byRank.putIfAbsent(hit.rank, () => []).add(operator);
      }
    }
    return [for (final group in byRank.values) ...group];
  }

  // -------------------------------------------------------------------------
  // Widgets
  // -------------------------------------------------------------------------

  Widget _chips(NexusI18n i18n, {required bool compact}) {
    final height = compact ? 40.0 : 34.0;
    final hasAccount = ref.watch(accountProfileProvider).valueOrNull != null;
    Set<T> toggled<T>(Set<T> set, T value) =>
        set.contains(value) ? ({...set}..remove(value)) : {...set, value};

    final classes = [
      if (hasAccount)
        RdChip(
          key: const ValueKey('operator-picker-owned'),
          label: i18n.t('kit.picker.ownedOnly'),
          height: height,
          selected: _ownedOnly,
          onPressed: () => _filter(() => _ownedOnly = !_ownedOnly),
        ),
      for (final profession in _professions)
        RdChip(
          key: ValueKey('operator-picker-class-$profession'),
          label: i18n.profession(profession),
          height: height,
          selected: _class.contains(profession),
          onPressed: () => _filter(() => _class = toggled(_class, profession)),
        ),
    ];
    final rarities = [
      for (var rarity = 6; rarity >= 1; rarity--)
        RdChip(
          key: ValueKey('operator-picker-rarity-$rarity'),
          label: '$rarity ★',
          height: height,
          selected: _rarity.contains(rarity),
          onPressed: () => _filter(() => _rarity = toggled(_rarity, rarity)),
        ),
    ];

    if (!compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(spacing: 6, runSpacing: 6, children: classes),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: rarities),
        ],
      );
    }
    // One line each, so the list keeps its room above a phone's keyboard.
    Widget row(List<Widget> children) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(spacing: 6, children: children),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row(classes), const SizedBox(height: 6), row(rarities)],
    );
  }

  /// The list, or the state that stands for it, as a sliver.
  Widget _results(
    AsyncValue<List<OperatorSummary>> operators,
    NexusI18n i18n,
  ) {
    Widget top(Widget child) => SliverToBoxAdapter(child: child);

    final loaded = operators.valueOrNull;
    if (loaded == null) {
      return operators.hasError && !operators.isLoading
          ? top(
              ToolFailureView(
                i18n: i18n,
                error: operators.error!,
                layout: RdStateLayout.left,
                onRetry: () => ref.invalidate(_operatorsOfProvider),
              ),
            )
          : top(RdToolLoading(i18n: i18n));
    }
    final matches = _matches(loaded, i18n);
    if (matches.isEmpty) {
      return top(
        RdStatePanel(
          kind: RdStateKind.empty,
          layout: RdStateLayout.left,
          surface: RdStateSurface.inset,
          title: i18n.t('operatorsList.states.emptyTitle'),
          message: i18n.t('operatorsList.states.emptyDescription'),
        ),
      );
    }
    return SliverList.separated(
      itemCount: matches.length,
      separatorBuilder: (context, index) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final operator = matches[index];
        final position = _picked.indexOf(operator.id);
        return _OperatorRow(
          key: ValueKey('operator-picker-${operator.id}'),
          operator: operator,
          i18n: i18n,
          order: !_multi ? null : position + 1,
          onTap: widget.disabled.contains(operator.id) ||
                  (_multi && position < 0 && _isFull)
              ? null
              : () => _tap(operator),
        );
      },
    );
  }

  /// The picked operators in their order; a tap takes one out.
  Widget _selection(List<OperatorSummary> operators, NexusI18n i18n) {
    final names = {
      for (final operator in operators) operator.id: operator.name,
    };
    return SizedBox(
      height: 44,
      child: ListView.separated(
        key: const ValueKey('operator-picker-selection'),
        scrollDirection: Axis.horizontal,
        itemCount: _picked.length,
        separatorBuilder: (context, index) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final id = _picked[index];
          final name = names[id] ?? id;
          return _PickedPortrait(
            key: ValueKey('operator-picker-picked-$id'),
            id: id,
            name: name,
            tooltip: i18n.t('kit.picker.remove', {'name': name}),
            onPressed: () => setState(() => _picked.remove(id)),
          );
        },
      ),
    );
  }

  /// How many are picked, and the button that returns them.
  Widget _buttons(NexusI18n i18n) {
    final max = widget.max;
    // Large text has no room for the count beside the buttons.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text(
          max == null
              ? i18n.t('kit.picker.count', {'count': _picked.length})
              : i18n.t('kit.picker.countOf', {
                  'count': _picked.length,
                  'max': max,
                }),
          style: RdText.secondary,
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 4,
          children: [
            RdButton(
              key: const ValueKey('operator-picker-clear'),
              label: i18n.t('kit.picker.clear'),
              variant: RdButtonVariant.ghost,
              onPressed: _picked.isEmpty ? null : () => setState(_picked.clear),
            ),
            RdButton(
              key: const ValueKey('operator-picker-confirm'),
              label: i18n.t('kit.picker.confirm'),
              variant: RdButtonVariant.primary,
              onPressed: () =>
                  Navigator.of(context).pop(List<String>.of(_picked)),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final operators = ref.watch(_operatorsProvider);
    final compact = RdSheetFrame.isSheet(context);
    final media = MediaQuery.of(context);
    final frame = RdSheetFrame(
      title: widget.title,
      closeLabel: i18n.t('common.close'),
      closeKey: const ValueKey('operator-picker-close'),
      sheetHeight: media.size.height - math.max(media.viewPadding.top, 24),
      headerGap: 10,
      scrollable: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Twice the text takes twice the room.
          final height = constraints.maxHeight /
              math.max(1, MediaQuery.textScalerOf(context).scale(10) / 10);
          final chips = Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _chips(i18n, compact: compact),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RdSearchField(
                key: const ValueKey('operator-picker-search'),
                controller: _query,
                hintText: i18n.t('rd.operators.list2.search.placeholder'),
                // On a phone the keyboard would cover half the list.
                autofocus: context.rdLayout == RdLayout.expanded,
                onChanged: (_) => _filter(() {}),
              ),
              const SizedBox(height: 10),
              if (height >= _roomForChips) chips,
              Expanded(
                child: CustomScrollView(
                  key: const ValueKey('operator-picker-list'),
                  controller: _list,
                  slivers: [
                    if (height < _roomForChips)
                      SliverToBoxAdapter(child: chips),
                    _results(operators, i18n),
                  ],
                ),
              ),
              if (_multi) ...[
                if (_picked.isNotEmpty && height >= _roomForSelection) ...[
                  const SizedBox(height: 12),
                  _selection(operators.valueOrNull ?? const [], i18n),
                ],
                if (height >= _roomForButtons) ...[
                  const SizedBox(height: 10),
                  _buttons(i18n),
                ],
              ],
            ],
          );
        },
      ),
    );
    if (compact) {
      return frame;
    }
    // The sheet stands on the keyboard by itself, the dialog does not. It is
    // centred, so the keyboard first fills the room below it.
    final below = math.max(16.0, (media.size.height - _dialogMaxHeight) / 2);
    return Padding(
      padding: EdgeInsets.only(
        bottom: math.max(0.0, media.viewInsets.bottom - below + 16),
      ),
      child: frame,
    );
  }
}

class _OperatorRow extends StatelessWidget {
  const _OperatorRow({
    required this.operator,
    required this.i18n,
    required this.order,
    required this.onTap,
    super.key,
  });

  final OperatorSummary operator;
  final NexusI18n i18n;

  /// Place among the picked ones, 0 when it is not picked; null in a picker
  /// of one.
  final int? order;

  /// Null when it cannot be picked.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final order = this.order;
    final picked = order != null && order > 0;
    final source = operator.unreleasedSource;
    final radius = BorderRadius.circular(RdRadii.inner);
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        selected: order == null ? null : picked,
        child: Material(
          color: picked ? RdColors.accentSoft : RdColors.sheetOption,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(
              color: picked ? RdColors.accentLine : RdColors.white8,
            ),
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  RdPortrait(
                    charId: operator.id,
                    name: operator.name,
                    size: 44,
                    radius: RdRadii.control,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              operator.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: RdColors.text,
                              ),
                            ),
                            if (source != null)
                              UnreleasedBadge(
                                label: unreleasedLabel(i18n, source),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${operator.rarity} ★',
                                style: const TextStyle(color: RdColors.rarity),
                              ),
                              TextSpan(
                                text: [
                                  '',
                                  i18n.profession(operator.profession),
                                  if (operator.branch.isNotEmpty)
                                    operator.branch,
                                ].join(' · '),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: RdColors.text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (order != null) ...[
                    const SizedBox(width: 12),
                    _OrderMark(order: order),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The place of a picked operator, or an empty circle.
class _OrderMark extends StatelessWidget {
  const _OrderMark({required this.order});

  final int order;

  @override
  Widget build(BuildContext context) {
    final picked = order > 0;
    return Container(
      constraints: const BoxConstraints(minWidth: 26),
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: picked ? RdColors.accent : null,
        borderRadius: BorderRadius.circular(RdRadii.pill),
        border: Border.all(color: picked ? RdColors.accent : RdColors.handle),
      ),
      child: picked
          ? Text(
              '$order',
              style: const TextStyle(
                fontSize: 12,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: RdColors.onAccent,
              ),
            )
          : null,
    );
  }
}

class _PickedPortrait extends StatelessWidget {
  const _PickedPortrait({
    required this.id,
    required this.name,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final String id;
  final String name;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onPressed,
        child: GestureDetector(
          onTap: onPressed,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Stack(
              children: [
                RdPortrait(
                  charId: id,
                  name: name,
                  size: 44,
                  radius: RdRadii.control,
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: RdColors.surface3,
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(RdRadii.chip),
                        topRight: Radius.circular(RdRadii.control),
                      ),
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 14,
                      color: RdColors.text2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
