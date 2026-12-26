import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'home_section_header.dart';

/// How many tools home links to; the hub has the rest.
const _shortcutCount = 8;

/// The available tools home links to, in the hub's order: by group, then by
/// position in the group.
List<NexusTool> homeShortcutTools(List<NexusTool> tools) {
  final available = [
    for (final tool in tools)
      if (tool.available) tool,
  ]..sort((a, b) {
      final byGroup = a.group.index.compareTo(b.group.index);
      if (byGroup != 0) {
        return byGroup;
      }
      final byOrder = a.order.compareTo(b.order);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
  return available.take(_shortcutCount).toList();
}

/// Compact grid of links to the tools, with a link to the hub. Nothing while
/// no tool is available. [gap] is the space kept above it.
class HomeToolShortcuts extends ConsumerWidget {
  const HomeToolShortcuts({this.gap = 0, super.key});

  final double gap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = homeShortcutTools(ref.watch(nexusToolsProvider));
    if (tools.isEmpty) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: Semantics(
        container: true,
        child: Column(
          key: const Key('home-tools'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeSectionHeader(
              title: i18n.t('tools.title'),
              linkLabel: i18n.t('rd.home.tools.all'),
              linkKey: const Key('home-tools-all'),
              // A section root like the rail's and the tab bar's: those
              // replace each other instead of stacking.
              onLink: () => context.go(NexusSection.tools.path),
            ),
            const SizedBox(height: 4),
            RdAutoGrid(
              minTileWidth: 132,
              maxColumns: 4,
              gap: 10,
              equalHeight: true,
              children: [
                for (final tool in tools)
                  _ShortcutTile(
                    key: Key('home-tool-${tool.id}'),
                    icon: tool.icon,
                    title: i18n.t(tool.titleKey),
                    onTap: () => context.push(tool.path),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.title,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: const BorderSide(color: RdColors.line2),
    );
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: RdColors.accentHover),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
