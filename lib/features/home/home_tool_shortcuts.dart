import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'home_section_header.dart';

/// The tools home links to, in this order; the hub has the rest. A new tool
/// gets a shortcut only when it is added here.
const _shortcutIds = [
  'enemies',
  'events',
  'skins',
  'recruit',
  'farm',
  'dps',
  'gacha',
  'modules',
];

/// The tools of [tools] home links to. One that is not available is left
/// out, and nothing takes its place.
List<NexusTool> homeShortcutTools(List<NexusTool> tools) => [
      for (final id in _shortcutIds)
        for (final tool in tools)
          if (tool.id == id && tool.available) tool,
    ];

/// Compact grid of links to the tools, with a link to the hub. Nothing while
/// none of them is available. [gap] is the space kept above it.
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
