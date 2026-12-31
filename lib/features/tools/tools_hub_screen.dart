import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/shell.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../search/search_entry.dart';
import 'nexus_tool.dart';
import 'tool_registry.dart';

/// Root page of the Tools section: the available tools by group and, on
/// phones, links to the sections the "More" tab stands for. The header opens
/// the search palette, which phones have no rail button for.
///
/// Rows switch page with `go`, like the rail: back then follows the shell's
/// rule (tool, hub, home) and section roots never stack.
class ToolsHubScreen extends ConsumerWidget {
  const ToolsHubScreen({super.key});

  static const routeName = 'tools';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final hub = ref.watch(toolsHubEnabledProvider);
    final tools = [
      for (final tool in ref.watch(nexusToolsProvider))
        if (tool.available) tool,
    ];
    final compact = context.rdLayout == RdLayout.compact;

    final blocks = <Widget>[
      // Only phones lose tabs to "More"; the rail still lists every section.
      if (hub && compact)
        _HubBlock(
          title: i18n.t('tools.pages'),
          child: _SectionLinks(
            i18n: i18n,
            sections: [
              for (final section in NexusSection.values)
                if (!section.inTabBar) section,
            ],
          ),
        ),
      for (final group in NexusToolGroup.values)
        if (_inGroup(tools, group) case final members when members.isNotEmpty)
          _HubBlock(
            title: i18n.t('tools.group.${group.name}'),
            child: RdAutoGrid(
              minTileWidth: 280,
              maxColumns: 3,
              equalHeight: true,
              children: [
                for (final tool in members)
                  _ToolTile(
                    key: Key('tool-${tool.id}'),
                    icon: tool.icon,
                    title: i18n.t(tool.titleKey),
                    summary: i18n.t(tool.summaryKey),
                    onTap: () => context.go(tool.path),
                  ),
              ],
            ),
          ),
      if (tools.isEmpty)
        RdStatePanel(
          kind: RdStateKind.empty,
          layout: RdStateLayout.left,
          title: i18n.t('tools.empty'),
        ),
    ];

    final header = RdPageHeader(
      title: i18n.t('tools.title'),
      actions: [
        if (ref.watch(searchEnabledProvider))
          RdIconButton(
            key: const Key('hub-search'),
            icon: Icons.search,
            tooltip: i18n.t('search.title'),
            onPressed: () => openSearch(context),
          ),
      ],
    );
    final gap = compact ? 20.0 : 28.0;
    final content = [
      for (var i = 0; i < blocks.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        blocks[i],
      ],
    ];
    final padding = rdPagePadding(context);

    // A plain Scaffold only provides a ScaffoldMessenger target; navigation
    // chrome comes from the shell.
    return Scaffold(
      backgroundColor: RdColors.bg,
      body: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(
                  child: SingleChildScrollView(
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                  ),
                ),
              ],
            )
          // The rail covers the left edge; the phone branch gets its insets
          // from the header and the tab bar.
          : SafeArea(
              left: false,
              child: SingleChildScrollView(
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header, const SizedBox(height: 18), ...content],
                ),
              ),
            ),
    );
  }
}

/// The tools of [group], by `order` and then by id.
List<NexusTool> _inGroup(List<NexusTool> tools, NexusToolGroup group) {
  return [
    for (final tool in tools)
      if (tool.group == group) tool,
  ]..sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
}

/// A titled block of the hub.
class _HubBlock extends StatelessWidget {
  const _HubBlock({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdHeading(title),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

/// One tool: icon box, title and a summary line.
class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.title,
    required this.summary,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String title;
  final String summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.tile),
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
          child: Padding(
            padding: EdgeInsets.all(compact ? 14 : 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: RdColors.accentSoft,
                    borderRadius: BorderRadius.circular(RdRadii.control),
                  ),
                  child: Icon(icon, size: 22, color: RdColors.accentHover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: RdText.sectionTitle),
                      const SizedBox(height: 4),
                      Text(summary, style: RdText.muted),
                    ],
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

/// Phone list of the sections without a tab, one 52px row each.
class _SectionLinks extends StatelessWidget {
  const _SectionLinks({required this.i18n, required this.sections});

  final NexusI18n i18n;
  final List<NexusSection> sections;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.tile),
      side: const BorderSide(color: RdColors.line2),
    );
    return Material(
      color: RdColors.card,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, section) in sections.indexed) ...[
            if (index > 0)
              const Divider(height: 1, thickness: 1, color: RdColors.hairline),
            Semantics(
              button: true,
              child: InkWell(
                key: Key('hub-section-${section.name}'),
                onTap: () => context.go(section.path),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Icon(section.icon, size: 20, color: RdColors.text2),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          i18n.t(section.labelKey),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.body,
                        ),
                      ),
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
          ],
        ],
      ),
    );
  }
}
