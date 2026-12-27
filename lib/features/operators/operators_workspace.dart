import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/workspace_navigation.dart';
import 'operator_detail_view.dart';
import 'operators_common.dart';
import 'operators_filters.dart';
import 'operators_list_controller.dart';
import 'operators_list_view.dart';
import 'operators_screen.dart' show operatorsAddressFollowsProvider;

/// Window width from which the operators section is a master-detail
/// workspace (list next to the detail pane) instead of pushing the detail
/// page. Lower than [RdBreakpoints.expanded]: below that the filter sidebar
/// folds into a filter button, so the list and the pane fit side by side.
const operatorsMasterDetailWidth = 1000.0;

/// Whether `/operators` and `/operators/:id` render [OperatorsWorkspace].
bool operatorsMasterDetail(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= operatorsMasterDetailWidth;

/// PC master-detail: filter sidebar (expanded width only) | list | detail
/// pane.
///
/// Both `/operators` and `/operators/:id` render this widget; the selection
/// is the route, and picking an operator changes it ([openInWorkspace]: the
/// stack does not grow, and `/operators/a` -> `/operators/b` keeps the same page so the
/// detail state carries over). List state is shared through
/// [operatorsListControllerProvider].
class OperatorsWorkspace extends ConsumerStatefulWidget {
  const OperatorsWorkspace({this.selectedId, super.key});

  final String? selectedId;

  @override
  ConsumerState<OperatorsWorkspace> createState() => _OperatorsWorkspaceState();
}

class _OperatorsWorkspaceState extends ConsumerState<OperatorsWorkspace> {
  @override
  void initState() {
    super.initState();
    ref.read(operatorsListControllerProvider).ensureLoaded();
  }

  void _open(OperatorSummary operator) => openInWorkspace(
        context,
        '/operators/${operator.id}',
        paneOpen: widget.selectedId != null,
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // The grid, the search box and the sidebar watch the list themselves;
    // this frame only needs what its header shows, so paging the grid
    // (`loadMore`) does not rebuild the detail pane.
    ref.watch(
      operatorsListControllerProvider.select(
        (list) => (list.filters, list.options),
      ),
    );
    final list = ref.read(operatorsListControllerProvider);
    // Expanded windows get the filter sidebar; narrower ones carry the
    // title, the sort and filter buttons and the phone chip row over the
    // list instead.
    final withSidebar = context.rdLayout == RdLayout.expanded;
    final search = OperatorsSearchField(
      height: withSidebar ? 44 : 42,
      showCount: true,
      onOpenOperator: _open,
    );

    final Widget top;
    if (withSidebar) {
      final chips = list.activeChips(i18n);
      top = Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            search,
            // The applied filters, each removable, next to the order.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Semantics(
                    container: true,
                    child: chips.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              i18n.t('operatorsList.states.noFilters'),
                              style: RdText.small,
                            ),
                          )
                        : Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final chip in chips)
                                _ActiveChip(
                                  key: ValueKey('operators-chip-${chip.id}'),
                                  chip: chip,
                                  removeLabel: i18n.t(
                                    'rd.operators.list2.chip.remove',
                                    {'value': chip.label},
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                const OperatorsSortControl(),
              ],
            ),
          ],
        ),
      );
    } else {
      top = Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 6,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      i18n.t('operatorsList.topBar.title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.pageTitle,
                    ),
                  ),
                ),
                const OperatorsSortButton(size: 40),
                RdIconButton(
                  key: const Key('operators-filter-button'),
                  icon: Icons.filter_alt_outlined,
                  tooltip: i18n.t('operatorsList.filters.title'),
                  size: 40,
                  active: list.filters.hasDimension,
                  onPressed: () => showOperatorFiltersSheet(context),
                ),
              ],
            ),
            search,
            const OperatorsFilterChipRow(),
          ],
        ),
      );
    }

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        top,
        const SizedBox(height: 12),
        Expanded(
          child: OperatorsGridView(
            compact: false,
            selectedId: widget.selectedId,
            padding: EdgeInsets.fromLTRB(
              withSidebar ? 20 : 16,
              2,
              withSidebar ? 20 : 16,
              24,
            ),
            onSelect: _open,
          ),
        ),
      ],
    );

    final selectedId = widget.selectedId;
    final pane = selectedId == null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                i18n.t('rd.operators.detail.none'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: RdColors.text3),
              ),
            ),
          )
        : OperatorDetailView(
            operatorId: selectedId,
            mode: OperatorDetailMode.pane,
            onBack: () => closeWorkspacePane(
              context,
              listPath: ref.read(operatorsAddressFollowsProvider)
                  ? list.link.location
                  : '/operators',
            ),
          );

    return Material(
      color: RdColors.bg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sidebar = withSidebar ? OperatorsFilterSidebar.width : 0.0;
          final rest = constraints.maxWidth - sidebar;
          final bounds =
              withSidebar ? _PaneBounds.wide(rest) : _PaneBounds.narrow(rest);
          final paneWidth =
              (ref.watch(operatorDetailPaneWidthProvider) ?? bounds.initial)
                  .clamp(bounds.min, bounds.max);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (withSidebar)
                SizedBox(
                  width: sidebar,
                  child: const DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(color: RdColors.border),
                      ),
                    ),
                    child: OperatorsFilterSidebar(),
                  ),
                ),
              Expanded(child: main),
              _PaneResizeHandle(
                label: i18n.t('rd.operators.detail.resize'),
                width: paneWidth,
                bounds: bounds,
                onChanged: (width) => ref
                    .read(operatorDetailPaneWidthProvider.notifier)
                    .state = width,
              ),
              Container(
                width: paneWidth,
                color: RdColors.surface1,
                child: pane,
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Width the user dragged the PC detail pane to; `null` until they do, so
/// the pane starts at [_PaneBounds.initial]. Kept for the session, so it
/// survives leaving and reopening the operators section.
final operatorDetailPaneWidthProvider = StateProvider<double?>((ref) => null);

/// Limits of the detail pane for the width left next to the filter sidebar
/// (or the rail): the list keeps a minimum width, the pane at least
/// [_minPane].
class _PaneBounds {
  const _PaneBounds(this.min, this.max, this.initial);

  /// With the sidebar: the pane starts at half the room, up to 720px; the
  /// list keeps 320px.
  factory _PaneBounds.wide(double available) {
    final max = _max(available, 320);
    return _PaneBounds(
      _minPane,
      max,
      (available * 0.5).clamp(_minPane, 720.0).clamp(_minPane, max),
    );
  }

  /// Without the sidebar (narrower windows): the list starts at 404px and
  /// keeps 360px.
  factory _PaneBounds.narrow(double available) {
    // The 9px resize handle sits between the list and the pane.
    final max = _max(available, 360 + 9);
    return _PaneBounds(
      _minPane,
      max,
      (available - 404 - 9).clamp(_minPane, max),
    );
  }

  static double _max(double available, double minList) =>
      (available - minList).clamp(_minPane, double.infinity);

  static const _minPane = 400.0;

  final double min;
  final double max;
  final double initial;
}

/// Draggable border between the list and the detail pane. Double-click
/// restores the initial width; with keyboard focus the arrow keys move it.
class _PaneResizeHandle extends StatefulWidget {
  const _PaneResizeHandle({
    required this.label,
    required this.width,
    required this.bounds,
    required this.onChanged,
  });

  final String label;
  final double width;
  final _PaneBounds bounds;
  final ValueChanged<double?> onChanged;

  @override
  State<_PaneResizeHandle> createState() => _PaneResizeHandleState();
}

class _PaneResizeHandleState extends State<_PaneResizeHandle> {
  static const _step = 24.0;

  bool _hovered = false;
  bool _dragging = false;
  bool _focused = false;

  // Width and pointer x when the drag began: the width follows the pointer's
  // total travel, so it keeps pace with the cursor however events batch.
  double _dragStartWidth = 0;
  double _dragStartX = 0;

  void _resizeBy(double delta) {
    widget.onChanged(
      (widget.width + delta).clamp(widget.bounds.min, widget.bounds.max),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _dragging || _focused;
    return Semantics(
      label: widget.label,
      value: '${widget.width.round()}',
      increasedValue: '${(widget.width + _step).round()}',
      decreasedValue: '${(widget.width - _step).round()}',
      onIncrease: () => _resizeBy(_step),
      onDecrease: () => _resizeBy(-_step),
      child: FocusableActionDetector(
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        onShowHoverHighlight: (value) => setState(() => _hovered = value),
        mouseCursor: SystemMouseCursors.resizeColumn,
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.arrowLeft): _GrowIntent(),
          SingleActivator(LogicalKeyboardKey.arrowRight): _ShrinkIntent(),
        },
        actions: {
          _GrowIntent: CallbackAction<_GrowIntent>(
            onInvoke: (_) => _resizeBy(_step),
          ),
          _ShrinkIntent: CallbackAction<_ShrinkIntent>(
            onInvoke: (_) => _resizeBy(-_step),
          ),
        },
        child: GestureDetector(
          key: const Key('operator-detail-resize'),
          behavior: HitTestBehavior.opaque,
          // Track from the press point so the border stays under the cursor.
          dragStartBehavior: DragStartBehavior.down,
          // The pane is on the right, so dragging left widens it.
          onHorizontalDragStart: (details) => setState(() {
            _dragging = true;
            _dragStartWidth = widget.width;
            _dragStartX = details.globalPosition.dx;
          }),
          onHorizontalDragUpdate: (details) => widget.onChanged(
            (_dragStartWidth - (details.globalPosition.dx - _dragStartX))
                .clamp(widget.bounds.min, widget.bounds.max),
          ),
          onHorizontalDragEnd: (_) => setState(() => _dragging = false),
          onHorizontalDragCancel: () => setState(() => _dragging = false),
          onDoubleTap: () => widget.onChanged(null),
          child: SizedBox(
            width: 9,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: active ? 3 : 1,
                color: active ? RdColors.accent : RdColors.line,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GrowIntent extends Intent {
  const _GrowIntent();
}

class _ShrinkIntent extends Intent {
  const _ShrinkIntent();
}

/// An applied filter above the list; its ✕ removes it. A value only
/// unreleased operators have carries the unreleased badge.
class _ActiveChip extends StatelessWidget {
  const _ActiveChip({
    required this.chip,
    required this.removeLabel,
    super.key,
  });

  final OperatorActiveChip chip;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    final source = chip.unreleasedSource;
    return Tooltip(
      message: removeLabel,
      waitDuration: const Duration(milliseconds: 600),
      child: Semantics(
        button: true,
        label: removeLabel,
        excludeSemantics: true,
        child: Material(
          color: RdColors.surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            side: const BorderSide(color: RdColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: chip.onRemove,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 5, 7, 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      chip.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: RdColors.text2,
                      ),
                    ),
                  ),
                  if (source != null) ...[
                    const SizedBox(width: 5),
                    UnreleasedBadge(label: source, small: true),
                  ],
                  const SizedBox(width: 5),
                  const Icon(Icons.close, size: 13, color: RdColors.text3),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
