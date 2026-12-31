import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_squad.dart';
import '../../ui/redesign/rd_widgets.dart';

/// The squad's twelve slots and the support unit's: a grid beside the map,
/// or one row under it that scrolls sideways. A member is tapped to take it
/// in hand, or dragged onto the map.
class SimTray extends StatelessWidget {
  const SimTray({
    required this.i18n,
    required this.squad,
    required this.units,
    required this.placed,
    required this.active,
    required this.inRow,
    required this.onTap,
    required this.onEdit,
    required this.onSupport,
    required this.onDragStarted,
    required this.onDragCanceled,
    super.key,
  });

  final NexusI18n i18n;
  final SimSquad squad;
  final Map<String, SimUnit> units;

  /// Ids of the members on the map.
  final Set<String> placed;

  /// The member in hand or selected.
  final String? active;
  final bool inRow;
  final ValueChanged<String> onTap;
  final VoidCallback onEdit;
  final VoidCallback onSupport;
  final ValueChanged<String> onDragStarted;
  final VoidCallback onDragCanceled;

  static const _tile = 60.0;
  static const _gap = 6.0;
  static const _nameGap = 3.0;

  /// Lines as tall as the style says: a name in a fallback font would be
  /// taller than the room left for it.
  static const _nameStrut =
      StrutStyle(fontSize: 11, height: 1.3, forceStrutHeight: true);

  /// Of a slot: the portrait and one line of name at the user's text size.
  static double _tileHeight(BuildContext context) =>
      _tile +
      _nameGap +
      (MediaQuery.textScalerOf(context).scale(11) * 1.3).ceilToDouble();

  /// Wider than the portrait with larger text, which would leave one letter
  /// of a name.
  static double _tileWidth(BuildContext context) =>
      _tile * (MediaQuery.textScalerOf(context).scale(11) / 11).clamp(1, 1.5);

  @override
  Widget build(BuildContext context) {
    final members = [
      for (final member in squad.members) _member(member.operatorId),
    ];
    final support = squad.support;
    final supportTile = support == null
        ? _EmptySlot(
            key: const Key('sim-slot-support'),
            label: i18n.t('sim.support'),
            tooltip: i18n.t('sim.support.pick'),
            onTap: onSupport,
          )
        : _member(support.operatorId, support: true);
    Widget empty(int index) => _EmptySlot(
          key: ValueKey('sim-slot-$index'),
          tooltip: i18n.t('sim.squad.pick'),
          onTap: onEdit,
        );

    if (inRow) {
      return SizedBox(
        height: _tileHeight(context),
        // Every tile is built: a dragged one must stay when it scrolls away.
        child: SingleChildScrollView(
          key: const Key('sim-tray'),
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: _gap,
            children: [
              ...members,
              if (members.length < SimSquad.size) empty(members.length),
              supportTile,
            ],
          ),
        ),
      );
    }
    return Wrap(
      key: const Key('sim-tray'),
      spacing: _gap,
      runSpacing: _gap + 2,
      children: [
        ...members,
        for (var i = members.length; i < SimSquad.size; i++) empty(i),
        supportTile,
      ],
    );
  }

  Widget _member(String id, {bool support = false}) {
    final unit = units[id];
    final tile = _SquadTile(
      i18n: i18n,
      operatorId: id,
      name: unit?.operator.name,
      placed: placed.contains(id),
      active: active == id,
      support: support,
      onTap: () => onTap(id),
    );
    if (unit == null) {
      return KeyedSubtree(key: ValueKey('sim-member-$id'), child: tile);
    }
    return Draggable<String>(
      key: ValueKey('sim-member-$id'),
      data: id,
      // The row under the map keeps sideways drags for itself, the column
      // beside the map upright ones.
      affinity: inRow ? Axis.vertical : Axis.horizontal,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
      // Above the pointer: the map shows the unit on the tile under it.
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -1.4),
        child: Opacity(
          opacity: 0.75,
          child: RdPortrait(
            charId: id,
            name: unit.operator.name,
            size: 44,
            radius: 22,
          ),
        ),
      ),
      onDragStarted: () => onDragStarted(id),
      onDraggableCanceled: (_, __) => onDragCanceled(),
      child: tile,
    );
  }
}

class _SquadTile extends StatefulWidget {
  const _SquadTile({
    required this.i18n,
    required this.operatorId,
    required this.name,
    required this.placed,
    required this.active,
    required this.support,
    required this.onTap,
  });

  final NexusI18n i18n;
  final String operatorId;

  /// Null when the region has no such operator.
  final String? name;
  final bool placed;
  final bool active;
  final bool support;
  final VoidCallback onTap;

  @override
  State<_SquadTile> createState() => _SquadTileState();
}

class _SquadTileState extends State<_SquadTile> {
  /// Reached with the keyboard. The portrait hides the ink that shows it
  /// elsewhere.
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final _SquadTile(
      :i18n,
      :operatorId,
      :name,
      :placed,
      :active,
      :support,
      :onTap,
    ) = widget;
    final shown = name ?? i18n.t('sim.member.missing');
    return Semantics(
      button: true,
      selected: active,
      label: [
        shown,
        if (support) i18n.t('sim.support'),
        if (placed) i18n.t('sim.onMap'),
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: name ?? i18n.t('sim.member.unknown'),
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: SizedBox(
            width: SimTray._tileWidth(context),
            height: SimTray._tileHeight(context),
            child: Column(
              children: [
                SizedBox.square(
                  dimension: SimTray._tile,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: name == null
                            ? 0.35
                            : placed && !active
                                ? 0.5
                                : 1,
                        child: RdPortrait(
                          charId: operatorId,
                          name: name ?? '?',
                          size: SimTray._tile,
                          radius: RdRadii.control,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(RdRadii.control),
                          border: Border.all(
                            color: _focused
                                ? RdColors.text
                                : active
                                    ? RdColors.accent
                                    : RdColors.border,
                            width: active || _focused ? 2.5 : 1,
                          ),
                        ),
                      ),
                      if (placed)
                        const Positioned(
                          right: 3,
                          top: 3,
                          child: _Mark(
                            child: Icon(
                              Icons.place,
                              size: 13,
                              color: RdColors.success,
                            ),
                          ),
                        ),
                      if (support)
                        Positioned(
                          left: 3,
                          bottom: 3,
                          right: 3,
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: _Mark(
                              child: Text(
                                i18n.t('sim.support.short'),
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.fade,
                                style: const TextStyle(
                                  fontSize: 10,
                                  height: 1.2,
                                  fontWeight: FontWeight.w700,
                                  color: RdColors.accentText,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: SimTray._nameGap),
                Text(
                  shown,
                  strutStyle: SimTray._nameStrut,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.3,
                    color: active ? RdColors.accentText : RdColors.text2,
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

/// A sign on a portrait, on a dark ground.
class _Mark extends StatelessWidget {
  const _Mark({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
      decoration: BoxDecoration(
        color: RdColors.bg.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(5),
      ),
      child: child,
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({
    required this.tooltip,
    required this.onTap,
    this.label,
    super.key,
  });

  final String tooltip;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = this.label;
    return Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: SizedBox(
            width: SimTray._tileWidth(context),
            height: SimTray._tileHeight(context),
            child: Column(
              children: [
                Container(
                  width: SimTray._tile,
                  height: SimTray._tile,
                  decoration: BoxDecoration(
                    color: RdColors.white3,
                    borderRadius: BorderRadius.circular(RdRadii.control),
                    border: Border.all(color: RdColors.border),
                  ),
                  child: const Icon(
                    Icons.add,
                    size: 20,
                    color: RdColors.muted,
                  ),
                ),
                if (label != null) ...[
                  const SizedBox(height: SimTray._nameGap),
                  Text(
                    label,
                    strutStyle: SimTray._nameStrut,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.3,
                      color: RdColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
