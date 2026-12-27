import 'package:flutter/material.dart';

import '../../ui/redesign/rd_widgets.dart';

class SimMenuItem {
  const SimMenuItem({
    required this.name,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  /// The item's key is `sim-menu-<name>`.
  final String name;
  final IconData icon;
  final String label;

  /// Null shows the item disabled.
  final VoidCallback? onPressed;
  final bool danger;
}

/// The actions that have no button of their own, behind three dots.
class SimMenuButton extends StatelessWidget {
  const SimMenuButton({
    required this.tooltip,
    required this.items,
    this.filled = true,
    this.size = 44,
    super.key,
  });

  final String tooltip;
  final List<SimMenuItem> items;
  final bool filled;
  final double size;

  Future<void> _open(BuildContext context) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final button = context.findRenderObject()! as RenderBox;
    final overlay = navigator.overlay!.context.findRenderObject()! as RenderBox;
    final picked = await showMenu<SimMenuItem>(
      context: context,
      useRootNavigator: true,
      color: RdColors.surface3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.control),
        side: const BorderSide(color: RdColors.border),
      ),
      position: RelativeRect.fromRect(
        button.localToGlobal(
              button.size.bottomLeft(const Offset(0, 4)),
              ancestor: overlay,
            ) &
            Size(button.size.width, 0),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final item in items)
          PopupMenuItem(
            key: ValueKey('sim-menu-${item.name}'),
            value: item,
            enabled: item.onPressed != null,
            height: 46,
            child: _row(item),
          ),
      ],
    );
    picked?.onPressed?.call();
  }

  Widget _row(SimMenuItem item) {
    final color = item.onPressed == null
        ? RdColors.text3
        : item.danger
            ? RdColors.dangerText
            : RdColors.text2;
    return Row(
      children: [
        Icon(item.icon, size: 18, color: color),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            item.label,
            style: TextStyle(fontSize: 14, color: color),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => RdIconButton(
        icon: Icons.more_vert,
        tooltip: tooltip,
        size: size,
        filled: filled,
        onPressed: () => _open(context),
      );
}
