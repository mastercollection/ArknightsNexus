import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../domain/region_reference.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_cursor.dart';
import '../../services/sim/sim_drawing.dart';
import '../../services/sim/sim_layout.dart';
import '../../services/sim/sim_loadout.dart';
import '../../services/sim/sim_range.dart';
import '../../services/sim/sim_squad.dart';
import '../../services/sim/sim_summons.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../shared/operator_picker.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stage_enemy_view.dart';
import '../stages/stage_legend.dart';
import '../stages/stage_map_geometry.dart';
import '../stages/stage_player.dart';
import '../stages/stage_providers.dart';
import '../stages/stages_screen.dart';
import 'sim_controller.dart';
import 'sim_dialogs.dart';
import 'sim_draw_bar.dart';
import 'sim_help.dart';
import 'sim_layouts_sheet.dart';
import 'sim_map_semantics.dart';
import 'sim_menu.dart';
import 'sim_overlay.dart';
import 'sim_stage_state.dart';
import 'sim_tool.dart';
import 'sim_tray.dart';
import 'sim_unit_panel.dart';

/// The simulator on one stage's map.
class SimBoardScreen extends ConsumerStatefulWidget {
  const SimBoardScreen({required this.stageId, super.key});

  static const routeName = 'sim-stage';

  final String stageId;

  @override
  ConsumerState<SimBoardScreen> createState() => _SimBoardScreenState();
}

class _SimBoardScreenState extends ConsumerState<SimBoardScreen> {
  // Read at once: `ref` is gone when the page is disposed.
  late final SimController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(simControllerProvider.notifier);
  }

  @override
  void dispose() {
    _controller.flush();
    super.dispose();
  }

  /// Whether taps on the map draw instead of placing.
  bool _drawing = false;

  /// Counts the layouts opened over this board: the table begins anew.
  int _opened = 0;

  Future<void> _openLayouts(String key) async {
    final state = ref.read(simControllerProvider);
    final units = ref.read(simUnitsProvider);
    final battle = ref.read(simStageProvider(widget.stageId)).valueOrNull;
    final replaced = await openSimLayouts(
      context,
      openStageId: widget.stageId,
      current: battle == null
          ? null
          : SimLayout.of(
              stageId: widget.stageId,
              squad: state.squad,
              units: units,
              placements:
                  battle.board.standing(state.boards[key] ?? const [], units),
              drawings: state.drawings[key] ?? const [],
            ),
    );
    if (replaced && mounted) {
      setState(() {
        _opened++;
        _drawing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final stageId = widget.stageId;
    final key = simBoardKey(ref.watch(regionProvider).value, stageId);
    final placed =
        ref.watch(simControllerProvider.select((s) => s.boards[key]));
    final found = watchSimStage(
      ref,
      i18n,
      stageId,
      missing: ToolMissingView(
        title: i18n.t('stages.missing'),
        label: i18n.t('sim.pick'),
        path: simTool.path,
      ),
    );
    final stage = found.stage;
    final battle = found.battle;

    final clear = placed == null || placed.isEmpty
        ? null
        : () => _controller.setBoard(key, const []);
    void openStage() =>
        unawaited(context.push(StagesScreen.detailPath(stageId)));
    // A phone has room for three buttons beside the title.
    final compact = context.rdLayout == RdLayout.compact;

    return RdToolPage(
      title: stage == null
          ? i18n.t('sim.tool.title')
          : '${stage.code} ${stage.name}',
      subtitle: stage == null
          ? null
          : ref.watch(stageZoneNamesProvider).headingOf(stage),
      backTooltip: i18n.t('kit.back'),
      backFallback: simTool.path,
      actions: [
        if (battle != null) ...[
          RdIconButton(
            key: const Key('sim-draw'),
            icon: Icons.draw_outlined,
            tooltip: i18n.t('sim.draw'),
            active: _drawing,
            toggled: _drawing,
            onPressed: () => setState(() => _drawing = !_drawing),
          ),
          RdIconButton(
            key: const Key('sim-layouts'),
            icon: Icons.bookmarks_outlined,
            tooltip: i18n.t('sim.layouts'),
            onPressed: () => unawaited(_openLayouts(key)),
          ),
          if (!compact)
            RdIconButton(
              key: const Key('sim-clear'),
              icon: Icons.layers_clear_outlined,
              tooltip: i18n.t('sim.clear'),
              onPressed: clear,
            ),
        ],
        if (stage != null && (!compact || battle == null))
          RdIconButton(
            key: const Key('sim-open-stage'),
            icon: Icons.info_outline,
            tooltip: i18n.t('sim.openStage'),
            onPressed: openStage,
          ),
        if (!compact || battle == null)
          SimHelpButton(i18n: i18n)
        else
          SimMenuButton(
            key: const Key('sim-more'),
            tooltip: i18n.t('sim.more'),
            items: [
              SimMenuItem(
                name: 'clear',
                icon: Icons.layers_clear_outlined,
                label: i18n.t('sim.clear'),
                onPressed: clear,
              ),
              SimMenuItem(
                name: 'stage',
                icon: Icons.info_outline,
                label: i18n.t('sim.openStage'),
                onPressed: openStage,
              ),
              SimMenuItem(
                name: 'help',
                icon: Icons.help_outline,
                label: i18n.t('sim.help'),
                onPressed: () => SimHelpButton.open(context, i18n),
              ),
            ],
          ),
      ],
      scrollable: false,
      child: battle != null && stage != null
          ? _SimTable(
              key: ValueKey((key, _opened)),
              boardKey: key,
              stage: stage,
              battle: battle,
              drawing: _drawing,
              onDrawingDone: () => setState(() => _drawing = false),
            )
          : ListView(children: [found.instead!]),
    );
  }
}

/// The map with the squad: beside each other where there is room, else the
/// squad in a dock under the map.
class _SimTable extends ConsumerStatefulWidget {
  const _SimTable({
    required this.boardKey,
    required this.stage,
    required this.battle,
    required this.drawing,
    required this.onDrawingDone,
    super.key,
  });

  final String boardKey;
  final StageSummary stage;
  final SimStage battle;
  final bool drawing;
  final VoidCallback onDrawingDone;

  @override
  ConsumerState<_SimTable> createState() => _SimTableState();
}

class _SimTableState extends ConsumerState<_SimTable> {
  /// From this width of the page's body on, the squad stands beside the map.
  static const _twoColumns = 900.0;
  static const _panelWidth = 420.0;

  /// Below this height (a phone on its side) a dock would leave no room for
  /// the map: the columns then begin at [_shortColumns] already, and a
  /// window too narrow for them scrolls as a whole.
  static const _dockHeight = 460.0;
  static const _shortColumns = 600.0;

  /// From this height on, the squad stays in place above the scrolling
  /// details of a member.
  static const _pinnedTray = 640.0;

  /// The least side of a tile a finger finds; a wider map scrolls sideways.
  static const _minCell = 24.0;

  final _mapKey = GlobalKey();
  final _playerKey = GlobalKey();
  final _mapScroll = ScrollController();
  final _mapScrollKey = GlobalKey();

  /// Focused while the arrow keys move the cursor over the map.
  final _mapFocus = FocusNode(debugLabel: 'simulator map');

  /// Where the focus was when a member was taken with the keyboard.
  FocusNode? _cameFrom;

  /// The tile the arrow keys are on; null while the map is used with the
  /// pointer alone.
  GridPosition? _cursor;

  /// The board before the unit whose direction is being chosen was put
  /// down.
  List<SimPlacement>? _beforePut;

  /// The [SimUnit.id] of the member or summon the next tap on the map
  /// places.
  String? _inHand;

  /// The [SimUnit.id] of the unit on the map whose range shows.
  String? _selected;

  /// True after a unit was put down: the next tap says where it looks.
  bool _facing = false;
  bool _allRanges = false;
  final _view = ValueNotifier(SimRangeView.attack);

  /// The tile under a dragged unit or the mouse.
  GridPosition? _pointer;
  SimRefusal? _refusal;

  SimDrawTool _tool = SimDrawTool.arrow;

  /// Where the arrow being drawn begins.
  GridPosition? _arrowFrom;

  /// True after a drawing was refused because the map has the most it can.
  bool _drawingsFull = false;

  /// The drawings before each change made since the drawing began.
  final _drawingsBefore = <List<SimDrawing>>[];

  /// Units a change of training took off the map, and why.
  final _lost = ValueNotifier(const <String, SimRefusal>{});

  final _portraits = <String, ui.Image>{};
  final _requested = <String>{};

  /// Whether no other page was over this one when last looked.
  bool _wasOnTop = false;

  SimBoard get _board => widget.battle.board;
  SimController get _controller => ref.read(simControllerProvider.notifier);
  Map<String, SimUnit> get _units => ref.read(simUnitsProvider);

  List<SimPlacement> get _placed => _board.standing(
        ref.read(simControllerProvider).boards[widget.boardKey] ?? const [],
        _units,
      );

  List<SimDrawing> get _drawings =>
      ref.read(simControllerProvider).drawings[widget.boardKey] ?? const [];

  /// The unit in hand or selected. A summon the operator stopped bringing
  /// since is neither.
  String? _activeIn(Map<String, SimUnit> units) {
    final id = _inHand ?? _selected;
    return id == null ||
            units.containsKey(id) ||
            simUnitIdParts(id).tokenId == null
        ? id
        : null;
  }

  SimPlacement? _placementOf(String? id, List<SimPlacement> placed) =>
      placed.where((p) => p.id == id).firstOrNull;

  @override
  void initState() {
    super.initState();
    _view.addListener(_rebuild);
    _lost.addListener(_rebuild);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A layout of another stage opens over this page: once that one is
    // closed, this is the board opened last again.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_wasOnTop) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onOpened());
    }
    _wasOnTop = onTop;
  }

  void _onOpened() {
    if (!mounted) {
      return;
    }
    _controller.openedStage(widget.stage.stageId);
    // A member may have been trained otherwise on another stage.
    _settle(
      ref.read(simControllerProvider).boards[widget.boardKey] ?? const [],
    );
  }

  @override
  void didUpdateWidget(_SimTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.drawing != widget.drawing) {
      _lost.value = const {};
      _inHand = null;
      _selected = null;
      _facing = false;
      _pointer = null;
      _refusal = null;
      _arrowFrom = null;
      _drawingsFull = false;
      _drawingsBefore.clear();
      if (widget.drawing) {
        // For the arrow keys and Escape.
        _mapFocus.requestFocus();
      }
    }
  }

  @override
  void dispose() {
    _mapFocus.dispose();
    _view.dispose();
    _lost.dispose();
    _mapScroll.dispose();
    for (final image in _portraits.values) {
      image.dispose();
    }
    super.dispose();
  }

  void _rebuild() => setState(() {});

  // --- Portraits on the map -------------------------------------------------

  /// Decodes the portrait of the character [id] for the map, once; without
  /// one the map shows the initial.
  Future<void> _loadPortrait(String id) async {
    if (!_requested.add(id)) {
      return;
    }
    try {
      final resolved = await ref
          .read(imageCacheServiceProvider)
          .resolve(ImageRequest(kind: CachedImageKind.portrait, id: id));
      final provider = resolvedImageProvider(resolved);
      if (provider == null || !mounted) {
        return;
      }
      final stream = provider.resolve(createLocalImageConfiguration(context));
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          stream.removeListener(listener);
          if (!mounted) {
            info.dispose();
            return;
          }
          setState(() {
            _portraits[id]?.dispose();
            _portraits[id] = info.image.clone();
          });
          info.dispose();
        },
        onError: (_, __) => stream.removeListener(listener),
      );
      stream.addListener(listener);
    } catch (error, stackTrace) {
      ref
          .read(appLoggerProvider)
          .warning('simulator portrait failed', error, stackTrace);
    }
  }

  // --- Placing --------------------------------------------------------------

  /// Changes the training of [id]; what then may not stand where it does
  /// leaves the map, [id] before any other.
  void _train(String id, SimLoadout? loadout) {
    final before = _placed;
    _controller.setLoadout(id, loadout);
    _lost.value = const {};
    _settle(before, changed: id);
  }

  /// Takes the members of [placed] off the map that may not stand there now
  /// and says so.
  void _settle(List<SimPlacement> placed, {String? changed}) {
    final units = _units;
    final kept = _board.standing(placed, units, changed: changed);
    final lost = <String, SimRefusal>{};
    for (final placement in placed) {
      // Who left the squad is no surprise.
      if (!units.containsKey(placement.operatorId) ||
          kept.contains(placement)) {
        continue;
      }
      final unit = units[placement.id];
      // A summon the operator no longer brings goes like one whose operator
      // left the map.
      lost[placement.id] = unit == null
          ? SimRefusal.summoner
          : _board.refusal(
                unit,
                placement.tile,
                placed: kept,
                units: units,
              ) ??
              SimRefusal.tile;
    }
    if (lost.isEmpty) {
      return;
    }
    _controller.setBoard(widget.boardKey, kept);
    if (lost.containsKey(_selected)) {
      _facing = false;
      // Off the map a summon has nothing to show; it is with its operator.
      if (simUnitIdParts(_selected!).tokenId != null) {
        _selected = null;
      }
    }
    _lost.value = lost;
  }

  /// Names who is in [_lost]; null when nobody is.
  String? _lostText(NexusI18n i18n, Map<String, SimUnit> units) {
    final lost = _lost.value;
    if (lost.isEmpty) {
      return null;
    }
    final names = <String, List<String>>{};
    for (final MapEntry(key: id, value: why) in lost.entries) {
      final text = switch (why) {
        SimRefusal.limit => 'sim.lost.limit',
        SimRefusal.summoner => 'sim.lost.summon',
        _ => 'sim.lost.tile',
      };
      (names[text] ??= []).add(_nameOf(id, units));
    }
    return [
      for (final text in ['sim.lost.tile', 'sim.lost.limit', 'sim.lost.summon'])
        if (names[text] case final names?)
          i18n.t(text, {'names': names.join(', ')}),
    ].join('\n');
  }

  /// The name of a unit, also of a summon its operator no longer brings.
  static String _nameOf(String id, Map<String, SimUnit> units) {
    if (units[id] case final unit?) {
      return unit.name;
    }
    final (:operatorId, :tokenId) = simUnitIdParts(id);
    return units[operatorId]
            ?.operator
            .tokens
            .where((token) => token.id == tokenId)
            .firstOrNull
            ?.detail
            .name ??
        id;
  }

  void _tapMember(String id) {
    _lost.value = const {};
    final unit = _units[id];
    if (unit == null) {
      setState(() {
        _inHand = null;
        _facing = false;
        _refusal = null;
        _selected = _selected == id ? null : id;
      });
      return;
    }
    if (_inHand == id) {
      _letGo();
      return;
    }
    if (_placementOf(id, _placed) != null) {
      setState(() {
        _inHand = null;
        _facing = false;
        _refusal = null;
        _selected = _selected == id ? null : id;
      });
      return;
    }
    _take(id);
  }

  static final _presses = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
  };

  /// Whether what happens now came from a key that presses buttons.
  static bool get _byKey =>
      HardwareKeyboard.instance.logicalKeysPressed.any(_presses.contains);

  void _take(String id) {
    _lost.value = const {};
    final byKey = _byKey;
    _cameFrom = byKey ? FocusManager.instance.primaryFocus : null;
    _cursor = byKey ? _firstTile(id) : null;
    _mapFocus.requestFocus();
    setState(() {
      _inHand = id;
      _selected = null;
      _facing = false;
      _pointer = null;
      _refusal = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _showMap());
  }

  /// Scrolls the map into sight for the unit in hand: a stage with many
  /// routes has rows of their chips above it.
  void _showMap() {
    final map = _mapKey.currentContext?.findRenderObject();
    final view = _mapScrollKey.currentContext?.findRenderObject();
    if (!mounted ||
        map is! RenderBox ||
        view is! RenderBox ||
        !_mapScroll.hasClients) {
      return;
    }
    final top = map.localToGlobal(Offset.zero, ancestor: view).dy;
    if (top >= 0 && top + map.size.height <= view.size.height) {
      return;
    }
    final position = _mapScroll.position;
    final target =
        (position.pixels + top - 8).clamp(0.0, position.maxScrollExtent);
    if (target != position.pixels) {
      unawaited(
        _mapScroll.animateTo(
          target.toDouble(),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  void _letGo() {
    _lost.value = const {};
    _leaveMap();
    setState(() {
      _inHand = null;
      _selected = null;
      _facing = false;
      _pointer = null;
      _refusal = null;
    });
  }

  void _tapTile(GridPosition tile) {
    if (widget.drawing) {
      _draw(tile);
      return;
    }
    _lost.value = const {};
    final placed = _placed;
    if (_inHand case final id?) {
      _put(id, tile);
      return;
    }
    final selected = _placementOf(_selected, placed);
    if (_facing && selected != null) {
      final facing = SimFacing.towards(selected.tile, tile);
      if (facing != null) {
        _turn(selected.id, facing);
      }
      _finishFacing();
      return;
    }
    final there = placed.where((p) => p.tile == tile).firstOrNull;
    setState(() {
      _selected = there?.id;
      _refusal = null;
    });
  }

  /// Puts [id] on [tile] if it may stand there; [dropped] units go back to
  /// the tray if not, tapped ones stay in hand.
  void _put(String id, GridPosition tile, {bool dropped = false}) {
    final units = _units;
    final unit = units[id];
    if (unit == null) {
      return;
    }
    final placed = _placed;
    final refusal = _board.refusal(unit, tile, placed: placed, units: units);
    if (refusal != null) {
      setState(() {
        _refusal = refusal;
        _pointer = null;
        if (dropped) {
          _inHand = null;
          _selected = _placementOf(id, placed) == null ? null : id;
        }
      });
      return;
    }
    final facing = _placementOf(id, placed)?.facing ?? SimFacing.right;
    _beforePut = placed;
    _controller.setBoard(widget.boardKey, [
      for (final other in placed)
        if (other.id != id) other,
      SimPlacement.of(id, tile: tile, facing: facing),
    ]);
    setState(() {
      _inHand = null;
      _selected = id;
      _facing = true;
      _pointer = null;
      _refusal = null;
    });
  }

  void _finishFacing() {
    _leaveMap();
    setState(() {
      _facing = false;
      _pointer = null;
    });
  }

  void _turn(String id, SimFacing facing) {
    _controller.setBoard(widget.boardKey, [
      for (final placement in _placed)
        placement.id == id
            ? SimPlacement.of(id, tile: placement.tile, facing: facing)
            : placement,
    ]);
  }

  /// Takes [id] off the map, an operator with its summons.
  void _remove(String id) {
    _controller.setBoard(widget.boardKey, [
      for (final placement in _placed)
        if (placement.id != id && placement.operatorId != id) placement,
    ]);
    _letGo();
  }

  void _dismiss(String id) {
    _controller.dismiss(id);
    _letGo();
  }

  GridPosition? _tileAt(Offset global) {
    final box = _mapKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      return null;
    }
    return StageMapGeometry.fit(widget.battle.detail.map, box.size)
        .tileAt(box.globalToLocal(global));
  }

  void _point(Offset? global) {
    if (_inHand == null && !_facing && _arrowFrom == null) {
      return;
    }
    final tile = global == null ? null : _tileAt(global);
    if (tile != _pointer) {
      setState(() => _pointer = tile);
    }
  }

  // --- The keyboard ---------------------------------------------------------

  /// Tiles the cursor can go to: those open to the unit in hand, else all.
  Set<GridPosition> get _cursorTiles {
    if (_units[_inHand] case final hand?) {
      return _openTo(hand, _units, _placed);
    }
    final map = widget.battle.detail.map;
    return {
      for (var row = 0; row < map.height; row++)
        for (var col = 0; col < map.width; col++)
          GridPosition(row: row, col: col),
    };
  }

  /// Where the cursor begins with [id] in hand: where the unit stands, else
  /// in the middle of the tiles open to it.
  GridPosition? _firstTile(String id) {
    final placed = _placed;
    final unit = _units[id];
    return _placementOf(id, placed)?.tile ??
        (unit == null
            ? null
            : simFirstTile(
                _openTo(unit, _units, placed),
                widget.battle.detail.map,
              ));
  }

  /// Gives the focus back to the member a key took from the squad.
  void _leaveMap() {
    final from = _cameFrom;
    _cameFrom = null;
    if (from != null && from.context != null && _mapFocus.hasFocus) {
      from.requestFocus();
      _cursor = null;
    }
  }

  void _mapFocusChanged(bool focused) {
    if (!focused) {
      setState(() => _cursor = null);
    } else if (_cursor == null &&
        _inHand == null &&
        HardwareKeyboard.instance.logicalKeysPressed
            .contains(LogicalKeyboardKey.tab)) {
      _moveCursor(
        _placementOf(_selected, _placed)?.tile ??
            simFirstTile(_cursorTiles, widget.battle.detail.map),
      );
    }
  }

  void _moveCursor(GridPosition? tile) {
    if (tile == null) {
      return;
    }
    setState(() {
      _cursor = tile;
      _pointer = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _mapKey.currentContext?.findRenderObject();
      if (mounted && box is RenderBox) {
        box.showOnScreen(
          rect: StageMapGeometry.fit(widget.battle.detail.map, box.size)
              .tileRect(tile.row, tile.col)
              .inflate(12),
        );
      }
    });
  }

  KeyEventResult _mapKeyEvent(FocusNode node, KeyEvent event) {
    if (!node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final facing = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => SimFacing.right,
      LogicalKeyboardKey.arrowUp => SimFacing.up,
      LogicalKeyboardKey.arrowLeft => SimFacing.left,
      LogicalKeyboardKey.arrowDown => SimFacing.down,
      _ => null,
    };
    if (facing != null) {
      if (event is! KeyUpEvent) {
        _arrowKey(facing);
      }
      return KeyEventResult.handled;
    }
    if (_presses.contains(event.logicalKey)) {
      // Held down since the tray, it repeats here: only a new press counts.
      if (event is KeyDownEvent) {
        _enterKey();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _arrowKey(SimFacing direction) {
    if (_facing && _placementOf(_selected, _placed) != null) {
      _turn(_selected!, direction);
      setState(() => _pointer = null);
      return;
    }
    final cursor = _cursor;
    final tiles = _cursorTiles;
    _moveCursor(
      cursor == null
          ? _placementOf(_inHand ?? _selected, _placed)?.tile ??
              simFirstTile(tiles, widget.battle.detail.map)
          : simNextTile(tiles, cursor, direction),
    );
  }

  void _enterKey() {
    if (_facing) {
      _finishFacing();
    } else if (_cursor case final cursor?) {
      _tapTile(cursor);
    }
  }

  /// Escape takes back the step under way, and only without one leaves the
  /// page.
  KeyEventResult _tableKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    if (_arrowFrom != null) {
      setState(() {
        _arrowFrom = null;
        _pointer = null;
      });
    } else if (widget.drawing) {
      widget.onDrawingDone();
    } else if (_facing) {
      if (_beforePut case final before?) {
        _controller.setBoard(widget.boardKey, before);
      }
      _letGo();
    } else if (_inHand != null) {
      _letGo();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // --- Drawing --------------------------------------------------------------

  void _draw(GridPosition tile) {
    switch (_tool) {
      case SimDrawTool.arrow:
        final from = _arrowFrom;
        if (from == null) {
          if (_drawings.length >= simMaxDrawings) {
            setState(() => _drawingsFull = true);
            return;
          }
          setState(() => _arrowFrom = tile);
          return;
        }
        if (tile != from) {
          _addDrawing(SimArrow(from, tile));
        }
        setState(() {
          _arrowFrom = null;
          _pointer = null;
        });
      case SimDrawTool.label:
        _editLabel(tile);
      case SimDrawTool.erase:
        final drawing = simDrawingAt(_drawings, tile);
        if (drawing != null) {
          _setDrawings([
            for (final other in _drawings)
              if (!identical(other, drawing)) other,
          ]);
        }
    }
  }

  void _addDrawing(SimDrawing drawing) {
    final next = simWithDrawing(_drawings, drawing);
    if (next != null) {
      _setDrawings(next);
    } else if (!_drawings.contains(drawing)) {
      setState(() => _drawingsFull = true);
    }
  }

  void _setDrawings(List<SimDrawing> drawings, {bool undo = false}) {
    if (!undo) {
      _drawingsBefore.add(_drawings);
    }
    _controller.setDrawings(widget.boardKey, drawings);
    setState(() => _drawingsFull = false);
  }

  void _editLabel(GridPosition tile) {
    final label = simLabelAt(_drawings, tile);
    if (label == null && _drawings.length >= simMaxDrawings) {
      setState(() => _drawingsFull = true);
      return;
    }
    final i18n = ref.read(i18nProvider);
    unawaited(
      showSimTextDialog(
        context,
        i18n: i18n,
        title: i18n.t('sim.draw.label'),
        hint: i18n.t('sim.draw.label.field'),
        confirm: i18n.t(
          label == null ? 'sim.draw.label.add' : 'sim.draw.label.change',
        ),
        maxLength: simMaxLabelLength,
        initial: label?.text ?? '',
        onSubmit: (text) async {
          final next = SimLabel.tryCreate(tile, text);
          if (next != null && mounted) {
            _addDrawing(next);
          }
          return null;
        },
        onDelete: label == null
            ? null
            : () => _setDrawings([
                  for (final other in _drawings)
                    if (other != label) other,
                ]),
      ),
    );
  }

  // --- The squad ------------------------------------------------------------

  Future<void> _editSquad() async {
    final i18n = ref.read(i18nProvider);
    final squad = ref.read(simControllerProvider).squad;
    final picked = await showOperatorMultiPicker(
      context,
      title: i18n.t('sim.squad.pick'),
      selected: [for (final member in squad.members) member.operatorId],
      max: SimSquad.size,
      where: (operator) => operator.id != squad.support?.operatorId,
    );
    if (picked != null && mounted) {
      _controller.setMembers(picked);
      _letGo();
    }
  }

  Future<void> _pickSupport() async {
    final i18n = ref.read(i18nProvider);
    final squad = ref.read(simControllerProvider).squad;
    final picked = await showOperatorPicker(
      context,
      title: i18n.t('sim.support.pick'),
      disabled: {for (final member in squad.all) member.operatorId},
    );
    if (picked != null && mounted) {
      _controller.setSupport(picked);
      _letGo();
    }
  }

  /// The training of a member, on phones.
  void _openDetails(NexusI18n i18n, String id) {
    // The sheet is still drawn while it closes, and this page may be gone
    // by then: what it builds from is its own.
    final board = _board;
    final boardKey = widget.boardKey;
    final changes = Listenable.merge([_view, _lost]);
    unawaited(
      showRdSheet<void>(
        context: context,
        builder: (sheet) => Consumer(
          builder: (_, ref, __) {
            final units = ref.watch(simUnitsProvider);
            final placed = board.standing(
              ref.watch(
                    simControllerProvider.select((s) => s.boards[boardKey]),
                  ) ??
                  const [],
              units,
            );
            return RdSheetFrame(
              title: _nameOf(id, units),
              closeLabel: i18n.t('sim.close'),
              child: ListenableBuilder(
                listenable: changes,
                builder: (_, __) => SimUnitDetails(
                  operatorId: id,
                  view: _view.value,
                  onView: (view) {
                    if (mounted) {
                      _view.value = view;
                    }
                  },
                  onLoadout: (loadout) {
                    if (mounted) {
                      _train(id, loadout);
                    }
                  },
                  placed: {for (final placement in placed) placement.id},
                  // The map is behind the sheet.
                  onSummon: (summon) {
                    Navigator.of(sheet).pop();
                    if (mounted) {
                      _take(summon);
                    }
                  },
                  // The status line is too.
                  notice: _lost.value.keys
                          .any((lost) => simUnitIdParts(lost).operatorId == id)
                      ? _lostText(i18n, units)
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- Layout ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final squad = ref.watch(simControllerProvider.select((s) => s.squad));
    final units = ref.watch(simUnitsProvider);
    ref.watch(simControllerProvider.select((s) => s.boards[widget.boardKey]));
    ref.watch(
      simControllerProvider.select((s) => s.drawings[widget.boardKey]),
    );
    final placed = _placed;
    final onMap = {for (final placement in placed) placement.id, _inHand};
    for (final unit in units.values) {
      // A summon most squads never place need not be fetched.
      if (unit.summon == null || onMap.contains(unit.id)) {
        unawaited(_loadPortrait(unit.portraitId));
      }
    }

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _tableKeyEvent,
      child: _layout(i18n, squad, units, placed),
    );
  }

  Widget _layout(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final short = constraints.maxHeight < _dockHeight;
        final wide =
            constraints.maxWidth >= (short ? _shortColumns : _twoColumns);
        final panelWidth =
            math.min(_panelWidth, (constraints.maxWidth - 24) * 0.5);
        final mapWidth = wide
            ? constraints.maxWidth - panelWidth - 24
            : constraints.maxWidth;
        final map = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MapKey(i18n: i18n),
            const SizedBox(height: 10),
            _map(i18n, units, placed, mapWidth),
          ],
        );
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: mapWidth,
                child: _scrollingMap(map, bottom: 32),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: panelWidth,
                child: _sidePanel(
                  i18n,
                  squad,
                  units,
                  placed,
                  pinTray: constraints.maxHeight >= _pinnedTray,
                ),
              ),
            ],
          );
        }
        final dock = _dock(i18n, squad, units, placed);
        if (short) {
          return _scrollingMap(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [map, const SizedBox(height: 16), dock],
            ),
            bottom: 16,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _scrollingMap(map, bottom: 16),
            ),
            dock,
          ],
        );
      },
    );
  }

  Widget _scrollingMap(Widget map, {required double bottom}) =>
      SingleChildScrollView(
        key: _mapScrollKey,
        controller: _mapScroll,
        padding: EdgeInsets.only(bottom: bottom),
        child: map,
      );

  Widget _map(
    NexusI18n i18n,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
    double width,
  ) {
    final detail = widget.battle.detail;
    final reference = ref.watch(regionReferenceProvider).valueOrNull ??
        const RegionReference();
    final immunity = ref.watch(stageImmunityInfoProvider).valueOrNull ??
        const StageImmunityInfo();
    final overlay = _overlay(units, placed);
    final player = Focus(
      key: const Key('sim-map'),
      focusNode: _mapFocus,
      includeSemantics: false,
      onFocusChange: _mapFocusChanged,
      onKeyEvent: _mapKeyEvent,
      child: MouseRegion(
        onHover: (event) => _point(event.position),
        onExit: (_) => _point(null),
        child: CustomPaint(
          key: _playerKey,
          foregroundPainter: SimMapSemantics(
            map: detail.map,
            paintKey: _playerKey,
            mapKey: _mapKey,
            cursor: overlay.cursor,
            labelOf: (tile) => simTileText(i18n, _board, overlay, tile),
            onTap: _tapTile,
          ),
          child: StagePlayer(
            detail: detail,
            code: widget.stage.code,
            i18n: i18n,
            immunity: immunity,
            legend: stageLegend(detail, reference),
            overlays: [overlay],
            tileTapsOnly: _inHand != null || _facing || widget.drawing,
            onTileTap: _tapTile,
            mapKey: _mapKey,
          ),
        ),
      ),
    );
    final least = detail.map.width * _minCell + 4;
    return DragTarget<String>(
      onMove: (details) => _point(details.offset),
      onLeave: (_) => _point(null),
      onAcceptWithDetails: (details) {
        final tile = _tileAt(details.offset);
        if (tile == null) {
          _letGo();
        } else {
          _put(details.data, tile, dropped: true);
        }
      },
      builder: (context, _, __) => least > width
          ? SingleChildScrollView(
              key: const Key('sim-map-scroll'),
              scrollDirection: Axis.horizontal,
              child: SizedBox(width: least, child: player),
            )
          : player,
    );
  }

  /// The tiles [unit] can go to now: at the limit none is open to a member
  /// that would need a slot.
  Set<GridPosition> _openTo(
    SimUnit unit,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) =>
      _placementOf(unit.id, placed) == null &&
              (!_board.hasRoom(unit, placed: placed, units: units) ||
                  _placementOf(unit.operator.id, placed) == null &&
                      unit.summon != null)
          ? const {}
          : _board.openTiles(unit, placed);

  SimOverlay _overlay(Map<String, SimUnit> units, List<SimPlacement> placed) {
    final map = widget.battle.detail.map;
    final hand = units[_inHand];
    final pointer = _pointer ?? _cursor;
    final open =
        hand == null ? const <GridPosition>{} : _openTo(hand, units, placed);

    // What stands on the map now, with the unit under the pointer as if it
    // stood there and the one being turned as if it looked there.
    final shown = <SimPlacement>[];
    SimPlacement? ghost;
    for (final placement in placed) {
      if (placement.id == _inHand) {
        // In hand to be moved: shown where it stands until it hovers.
        if (pointer == null || !open.contains(pointer)) {
          shown.add(placement);
        }
        continue;
      }
      final turned = _facing && placement.id == _selected && pointer != null
          ? SimFacing.towards(placement.tile, pointer)
          : null;
      shown.add(
        turned == null
            ? placement
            : SimPlacement.of(
                placement.id,
                tile: placement.tile,
                facing: turned,
              ),
      );
    }
    if (hand != null && pointer != null && open.contains(pointer)) {
      ghost = SimPlacement.of(
        hand.id,
        tile: pointer,
        facing: _placementOf(hand.id, placed)?.facing ?? SimFacing.right,
      );
    }

    final active = ghost?.id ?? _inHand ?? _selected;
    final range = <GridPosition>{
      for (final placement in [...shown, if (ghost != null) ghost])
        if (placement.id == active || _allRanges)
          ...units[placement.id]!
              .ranges
              .of(_view.value)
              .tilesOn(map, placement.tile, placement.facing),
    };
    final cover = _board.coverage(range);
    SimMapUnit unit(SimPlacement placement, {bool ghost = false}) => SimMapUnit(
          operatorId: placement.operatorId,
          tokenId: placement.tokenId,
          name: units[placement.id]!.name,
          tile: placement.tile,
          facing: placement.facing,
          portrait: _portraits[units[placement.id]!.portraitId],
          selected: placement.id == active,
          ghost: ghost,
        );
    return SimOverlay(
      range: range,
      covered: cover.ground.union(cover.air),
      open: open,
      taken: hand == null ? const {} : _board.blockedTiles(hand),
      refused: hand != null && pointer != null && !open.contains(pointer)
          ? pointer
          : null,
      units: [
        for (final placement in shown) unit(placement),
        if (ghost != null) unit(ghost, ghost: true),
      ],
      facingFrom: _facing ? _placementOf(_selected, placed)?.tile : null,
      drawings: _drawings,
      arrowFrom: _arrowFrom,
      arrowTo: _arrowFrom == null ? null : pointer,
      // The arrows round the unit say what the keys do then.
      cursor: _facing ? null : _cursor,
    );
  }

  Widget _squadBar(
    NexusI18n i18n,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) {
    final limit = _board.limit;
    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        RdChip(
          key: const Key('sim-all-ranges'),
          label: i18n.t('sim.allRanges'),
          selected: _allRanges,
          onPressed: () => setState(() => _allRanges = !_allRanges),
        ),
        RdButton(
          key: const Key('sim-edit-squad'),
          label: i18n.t('sim.squad.edit'),
          icon: Icons.group_add_outlined,
          height: 36,
          variant: RdButtonVariant.tonal,
          onPressed: () => unawaited(_editSquad()),
        ),
      ],
    );
    if (limit == null) {
      return Align(alignment: Alignment.centerRight, child: controls);
    }
    // The count goes on a line of its own where the controls leave no room
    // for all of it, in a long language or with larger text.
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          i18n.t('sim.limit', {
            'count': _board.deployed(placed, units),
            'limit': limit,
          }),
          key: const Key('sim-limit'),
          style: RdText.sectionTitle,
        ),
        controls,
      ],
    );
  }

  Widget _tray(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed, {
    required bool inRow,
  }) {
    return SimTray(
      i18n: i18n,
      squad: squad,
      units: units,
      placed: {for (final placement in placed) placement.id},
      active: _inHand ?? _selected,
      inRow: inRow,
      onTap: _tapMember,
      onEdit: () => unawaited(_editSquad()),
      onSupport: () => unawaited(_pickSupport()),
      onDragStarted: _take,
      onDragCanceled: _letGo,
    );
  }

  /// What to do next, why a tile was refused, or what the selected unit
  /// covers.
  Widget _status(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) {
    final refusal = _refusal;
    final hand = units[_inHand];
    final selected = _placementOf(_selected, placed);
    final String text;
    var warn = false;
    if (widget.drawing) {
      warn = _drawingsFull;
      text = _drawingsFull
          ? i18n.t('sim.draw.full', {'max': simMaxDrawings})
          : i18n.t(
              switch (_tool) {
                SimDrawTool.arrow when _arrowFrom == null =>
                  'sim.draw.hint.from',
                SimDrawTool.arrow => 'sim.draw.hint.to',
                SimDrawTool.label => 'sim.draw.hint.label',
                SimDrawTool.erase => 'sim.draw.hint.erase',
              },
            );
    } else if (_lostText(i18n, units) case final lost?) {
      text = lost;
      warn = true;
    } else if (refusal != null) {
      text = i18n.t(
        refusal == SimRefusal.tile && hand?.summon != null
            ? 'sim.refused.tile.summon'
            : 'sim.refused.${refusal.name}',
      );
      warn = true;
    } else if (hand != null) {
      warn = _placementOf(hand.id, placed) == null &&
          !_board.hasRoom(hand, placed: placed, units: units);
      text = i18n.t(
        warn
            ? 'sim.refused.limit'
            : _cursor != null
                ? 'sim.hint.place.keys'
                : 'sim.hint.place',
      );
    } else if (_activeIn(units) case final id? when units[id] == null) {
      text = i18n.t('sim.member.unknown');
      warn = true;
    } else if (selected != null) {
      text = _facing
          ? i18n.t(
              _cursor != null ? 'sim.hint.face.keys' : 'sim.hint.face',
            )
          : _coverage(i18n, units[selected.id]!, selected);
    } else {
      text = i18n.t(squad.all.isEmpty ? 'sim.hint.empty' : 'sim.hint.idle');
    }
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        key: const Key('sim-status'),
        style: RdText.muted.copyWith(
          height: 1.35,
          color: warn ? RdColors.warningText : RdColors.text2,
        ),
      ),
    );
  }

  String _coverage(NexusI18n i18n, SimUnit unit, SimPlacement placement) {
    final detail = widget.battle.detail;
    final tiles = unit.ranges
        .of(_view.value)
        .tilesOn(detail.map, placement.tile, placement.facing);
    final cover = _board.coverage(tiles);
    if (cover.ground.isEmpty && cover.air.isEmpty) {
      return i18n.t('sim.cover.none');
    }
    return [
      if (cover.ground.isNotEmpty)
        i18n.t('sim.cover.ground', {'count': cover.ground.length}),
      if (cover.air.isNotEmpty)
        i18n.t('sim.cover.air', {'count': cover.air.length}),
      i18n.t('sim.cover.lanes', {
        'count': _board.lanesThrough(tiles).length,
        'total': detail.lanes.length,
      }),
    ].join(' · ');
  }

  /// What can be done with the member in hand or selected.
  List<Widget> _actions(
    NexusI18n i18n,
    String id,
    SimPlacement? placement, {
    required bool details,
  }) {
    final units = _units;
    Widget button(
      String name,
      IconData icon,
      String label,
      VoidCallback? onPressed, {
      bool active = false,
    }) =>
        RdIconButton(
          key: ValueKey('sim-$name'),
          icon: icon,
          tooltip: i18n.t(label),
          size: 40,
          iconSize: 19,
          active: active,
          onPressed: onPressed,
        );
    return [
      if (placement != null) ...[
        button(
          'move',
          Icons.open_with,
          'sim.move',
          () => _inHand == id ? _letGo() : _take(id),
          active: _inHand == id,
        ),
        button(
          'remove',
          Icons.delete_outline,
          'sim.remove',
          () => _remove(id),
        ),
      ],
      if (details)
        button(
          'details',
          Icons.tune,
          units[id]?.summon == null ? 'sim.training' : 'sim.summon.details',
          () => _openDetails(i18n, id),
        ),
      if (placement == null && units[id]?.summon == null)
        button(
          'dismiss',
          Icons.person_remove_outlined,
          'sim.dismiss',
          () => _dismiss(id),
        ),
    ];
  }

  Widget _sidePanel(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed, {
    required bool pinTray,
  }) {
    final active = _activeIn(units);
    final tray = RdCard(
      padding: const EdgeInsets.all(14),
      child: widget.drawing
          ? _drawBar(i18n, squad, units, placed)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _squadBar(i18n, units, placed),
                const SizedBox(height: 12),
                _tray(i18n, squad, units, placed, inRow: false),
                const SizedBox(height: 12),
                _status(i18n, squad, units, placed),
              ],
            ),
    );
    final member =
        active == null ? null : _memberCard(i18n, active, units, placed);
    const gap = SizedBox(height: 14);
    const bottom = EdgeInsets.only(bottom: 32);
    if (!pinTray) {
      return SingleChildScrollView(
        padding: bottom,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tray,
            if (member != null) ...[gap, member],
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tray,
        gap,
        if (member != null)
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey('sim-details-$active'),
              padding: bottom,
              child: member,
            ),
          ),
      ],
    );
  }

  Widget _memberCard(
    NexusI18n i18n,
    String id,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) {
    final placement = _placementOf(id, placed);
    final unit = units[id];
    return RdCard(
      key: const Key('sim-unit'),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 6,
            children: [
              Expanded(
                child: Text(
                  _nameOf(id, units),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RdText.sectionTitle.copyWith(fontSize: 17),
                ),
              ),
              ..._actions(i18n, id, placement, details: false),
            ],
          ),
          const SizedBox(height: 10),
          if (placement != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(i18n.t('sim.facing'), style: RdText.muted),
                ),
                _facingButtons(i18n, placement),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (unit != null)
            SimUnitDetails(
              operatorId: id,
              view: _view.value,
              onView: (view) => _view.value = view,
              onLoadout: (loadout) => _train(id, loadout),
              placed: {for (final placement in placed) placement.id},
              onSummon: _take,
            ),
        ],
      ),
    );
  }

  Widget _facingButtons(NexusI18n i18n, SimPlacement placement) =>
      SimFacingButtons(
        i18n: i18n,
        facing: placement.facing,
        onChanged: (facing) {
          _turn(placement.id, facing);
          _finishFacing();
        },
      );

  Widget _drawBar(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) =>
      SimDrawBar(
        i18n: i18n,
        tool: _tool,
        count: _drawings.length,
        status: _status(i18n, squad, units, placed),
        onTool: (tool) => setState(() {
          _tool = tool;
          _arrowFrom = null;
          _pointer = null;
          _drawingsFull = false;
        }),
        onUndo: _drawingsBefore.isEmpty
            ? null
            : () => _setDrawings(_drawingsBefore.removeLast(), undo: true),
        onClear: _drawings.isEmpty ? null : () => _setDrawings(const []),
        onDone: widget.onDrawingDone,
      );

  Widget _dock(
    NexusI18n i18n,
    SimSquad squad,
    Map<String, SimUnit> units,
    List<SimPlacement> placed,
  ) {
    final active = _activeIn(units);
    final placement = _placementOf(active, placed);
    final unit = units[active];
    return Container(
      key: const Key('sim-dock'),
      padding: const EdgeInsets.only(top: 10, bottom: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: RdColors.border)),
      ),
      child: widget.drawing
          ? _drawBar(i18n, squad, units, placed)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (active != null) ...[
                  Text.rich(
                    TextSpan(
                      text: _nameOf(active, units),
                      style: RdText.sectionTitle,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                ],
                _status(i18n, squad, units, placed),
                const SizedBox(height: 8),
                if (active != null) ...[
                  if (unit != null && unit.ranges.views.length > 1) ...[
                    SimViewSwitch(
                      i18n: i18n,
                      unit: unit,
                      view: _view.value,
                      onChanged: (view) => _view.value = view,
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    spacing: 4,
                    children: [
                      if (placement != null) _facingButtons(i18n, placement),
                      const Spacer(),
                      ..._actions(
                        i18n,
                        active,
                        placement,
                        details: unit != null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                _tray(i18n, squad, units, placed, inRow: true),
                const SizedBox(height: 8),
                _squadBar(i18n, units, placed),
              ],
            ),
    );
  }
}

/// What the simulator's colours on the map mean.
class _MapKey extends StatelessWidget {
  const _MapKey({required this.i18n});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    Widget entry(String key, Color fill, Color line) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: line),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(child: Text(i18n.t(key), style: RdText.small)),
          ],
        );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        entry(
          'sim.key.range',
          RdColors.accent.withValues(alpha: 0.4),
          Colors.transparent,
        ),
        entry(
          'sim.key.route',
          RdColors.accent.withValues(alpha: 0.6),
          RdColors.accentText,
        ),
        entry(
          'sim.key.open',
          RdColors.success.withValues(alpha: 0.26),
          RdColors.success.withValues(alpha: 0.75),
        ),
      ],
    );
  }
}
