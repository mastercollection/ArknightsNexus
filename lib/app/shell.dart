import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/home/home_sidebar_panel.dart';
import '../features/search/search_entry.dart';
import '../features/search/search_rows.dart'
    show SearchKeyCap, searchShortcutLabel;
import '../features/settings/app_notices.dart';
import '../features/shared/region_sync.dart';
import '../features/tools/tool_registry.dart';
import '../i18n/nexus_i18n.dart';
import '../ui/redesign/rd_widgets.dart';
import 'page_transitions.dart';

/// Top-level sections of the app, in navigation order.
enum NexusSection {
  home(
    '/',
    Icons.home_outlined,
    'shell.nav.home',
    'shell.nav.home',
    inTabBar: true,
  ),
  operators(
    '/operators',
    Icons.diamond_outlined,
    'shell.nav.operators',
    'shell.nav.operators',
    inTabBar: true,
  ),
  plan(
    '/plan',
    Icons.view_agenda_outlined,
    'shell.nav.plan',
    'shell.nav.planShort',
    inTabBar: true,
  ),
  items(
    '/items',
    Icons.grid_view_outlined,
    'shell.nav.items',
    'shell.nav.items',
    inTabBar: true,
  ),
  stages(
    '/stages',
    Icons.terrain_outlined,
    'shell.nav.stages',
    'shell.nav.stages',
  ),

  /// The tools hub; on phones its tab is "More" and also stands for the
  /// sections that have no tab. Shown only once a tool is available.
  tools(
    '/tools',
    Icons.widgets_outlined,
    'shell.nav.tools',
    'shell.nav.more',
    inTabBar: true,
  ),
  account(
    '/account',
    Icons.person_outline,
    'shell.nav.account',
    'shell.nav.account',
  ),
  settings(
    '/settings',
    Icons.settings_outlined,
    'shell.nav.settings',
    'shell.nav.settings',
  );

  const NexusSection(
    this.path,
    this.icon,
    this.labelKey,
    this.tabLabelKey, {
    this.inTabBar = false,
  });

  final String path;
  final IconData icon;
  final String labelKey;
  final String tabLabelKey;

  /// On the phone tab bar once the Tools hub is on.
  final bool inTabBar;

  /// The tab that stands for this section on phones.
  NexusSection get tab => inTabBar ? this : NexusSection.tools;

  static NexusSection of(String location) {
    final path = Uri.parse(location).path;
    for (final section in values.skip(1)) {
      if (path == section.path || path.startsWith('${section.path}/')) {
        return section;
      }
    }
    return home;
  }
}

/// Responsive frame around every page (the redesign's navigation):
/// - compact (phones): page + bottom tab bar;
/// - medium/expanded: 76px icon rail + page;
/// - expanded home: the full sidebar with region / sync / settings.
///
/// Rail and tab taps switch section with `go` (the section's root replaces
/// the stack); links inside pages keep pushing, so back returns to them.
/// Back with nothing left to pop climbs to the section root, then home, and
/// only leaves the app from home.
///
/// Once a tool is available ([toolsHubEnabledProvider]) the Tools section
/// joins the rail and the sidebar, and the phone tab bar shrinks to the
/// sections with [NexusSection.inTabBar]: the last tab, "More", opens the
/// tools hub, which links to the sections that lost their tab.
///
/// The rail and the sidebar start with a button for the search palette while
/// [searchEnabledProvider] is true; phones open it from home and the hub.
class NexusShell extends ConsumerWidget {
  const NexusShell({
    required this.location,
    required this.child,
    this.sectionSwitch,
    super.key,
  });

  final String location;
  final Widget child;

  /// Makes rail / tab switches instant; without it they are plain `go`s.
  final SectionSwitchSignal? sectionSwitch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Starts the selected region's data check/download with the app.
    ref.listen(regionEnsureProvider, (_, __) {});
    final i18n = ref.watch(i18nProvider);
    final section = NexusSection.of(location);
    final layout = context.rdLayout;
    final atSectionRoot = Uri.parse(location).path == section.path;
    final hub = ref.watch(toolsHubEnabledProvider);
    final onSearch =
        ref.watch(searchEnabledProvider) ? () => openSearch(context) : null;
    final sections = [
      for (final candidate in NexusSection.values)
        if (hub || candidate != NexusSection.tools) candidate,
    ];

    void select(NexusSection target) {
      if (target == section && atSectionRoot) {
        return;
      }
      final signal = sectionSwitch;
      if (signal != null) {
        signal.go(context, target.path);
      } else {
        context.go(target.path);
      }
    }

    final page = AppNotices(child: child);
    Widget body;
    switch (layout) {
      case RdLayout.compact:
        body = Column(
          children: [
            Expanded(child: page),
            _BottomTabs(
              i18n: i18n,
              tabs: [
                for (final candidate in sections)
                  if (!hub || candidate.inTabBar) candidate,
              ],
              selected: hub ? section.tab : section,
              onSelect: select,
            ),
          ],
        );
      case RdLayout.medium:
      case RdLayout.expanded:
        final fullSidebar =
            layout == RdLayout.expanded && section == NexusSection.home;
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (fullSidebar)
              _Sidebar(
                i18n: i18n,
                sections: sections,
                current: section,
                onSelect: select,
                onSearch: onSearch,
              )
            else
              _IconRail(
                i18n: i18n,
                sections: sections,
                current: section,
                onSelect: select,
                onSearch: onSearch,
              ),
            Expanded(child: page),
          ],
        );
    }

    // Only reached when the page stack inside the shell has nothing left to
    // pop: a section page opened directly climbs to its section root, a
    // section root returns home, and home leaves the app.
    return PopScope(
      canPop: section == NexusSection.home && atSectionRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          context.go(
            _backTarget(
              location,
              section,
              viaHub: hub && layout == RdLayout.compact,
            ),
          );
        }
      },
      child: Material(color: RdColors.bg, child: body),
    );
  }
}

/// Where back leads from [location] when nothing is left to pop.
///
/// Inside Tools it climbs one level at a time: a tool's inner page, the
/// tool's first page (`/tools/<slug>`), the hub. With [viaHub] (phones with
/// the "More" tab) the sections without a tab return to the hub they were
/// opened from; every other section root returns home. A page of an operator
/// returns to the operator.
String _backTarget(
  String location,
  NexusSection section, {
  required bool viaHub,
}) {
  final path = Uri.parse(location).path;
  if (section == NexusSection.tools) {
    final segments = [
      for (final segment in path.split('/'))
        if (segment.isNotEmpty) segment,
    ];
    // A guide's own pages (`/tools/<slug>/<theme>/<page>` and deeper) lead
    // back to the theme they belong to.
    if (segments.length > 3) {
      // Except below a list of its own (`/tools/crisis/history/<season>/<map>`):
      // the season is a page too, and the one the map belongs to.
      if (segments.length > 4 && segments[2] == 'history') {
        return '${section.path}/${segments.sublist(1, 4).join('/')}';
      }
      return '${section.path}/${segments[1]}/${segments[2]}';
    }
    if (segments.length > 2) {
      return '${section.path}/${segments[1]}';
    }
    if (segments.length == 2) {
      return section.path;
    }
  }
  // A page of an operator (`/operators/<id>/<page>`) leads back to it.
  if (section == NexusSection.operators) {
    final page = path.lastIndexOf('/');
    if (page > section.path.length) {
      return path.substring(0, page);
    }
  }
  if (path != section.path) {
    return section.path;
  }
  if (viaHub && !section.inTabBar) {
    return NexusSection.tools.path;
  }
  return NexusSection.home.path;
}

class _IconRail extends StatelessWidget {
  const _IconRail({
    required this.i18n,
    required this.sections,
    required this.current,
    required this.onSelect,
    required this.onSearch,
  });

  final NexusI18n i18n;

  /// The sections to show, in order; Settings goes below the spacer.
  final List<NexusSection> sections;
  final NexusSection current;
  final ValueChanged<NexusSection> onSelect;

  /// Null hides the search button.
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    Widget item(NexusSection section) => _RailButton(
          key: Key('rail-${section.name}'),
          icon: section.icon,
          label: i18n.t(section.labelKey),
          selected: section == current,
          onTap: () => onSelect(section),
        );

    return Semantics(
      container: true,
      label: i18n.t('shell.nav.label'),
      child: Container(
        width: 76,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        decoration: const BoxDecoration(
          color: RdColors.surface1,
          border: Border(right: BorderSide(color: RdColors.border)),
        ),
        child: SafeArea(
          right: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final entries = Column(
                children: [
                  if (onSearch case final onSearch?) ...[
                    _RailButton(
                      key: const Key('rail-search'),
                      icon: Icons.search,
                      label: i18n.t('search.title'),
                      hint: searchShortcutLabel(),
                      onTap: onSearch,
                    ),
                    const SizedBox(height: 8),
                  ],
                  for (final section in sections)
                    if (section != NexusSection.settings) ...[
                      item(section),
                      const SizedBox(height: 8),
                    ],
                  const Spacer(),
                  item(NexusSection.settings),
                ],
              );
              // 48px buttons, 8px apart. The rail scrolls only in a window
              // too low for them, so at normal heights the page's scroll
              // view stays the first one in the shell.
              final entryCount = sections.length + (onSearch == null ? 0 : 1);
              final needed = 56.0 * (entryCount - 1) + 48;
              if (constraints.maxHeight >= needed) {
                return entries;
              }
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(child: entries),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.hint,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;

  /// The keys that do the same, after the label of the tooltip.
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: hint == null ? label : '$label ($hint)',
      waitDuration: const Duration(milliseconds: 400),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: selected ? RdColors.accentSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(RdRadii.control),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(
                icon,
                size: 22,
                color: selected ? RdColors.accentHover : RdColors.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.i18n,
    required this.sections,
    required this.current,
    required this.onSelect,
    required this.onSearch,
  });

  final NexusI18n i18n;

  /// The sections to show, in order; Settings is the panel at the bottom.
  final List<NexusSection> sections;
  final NexusSection current;
  final ValueChanged<NexusSection> onSelect;

  /// Null hides the search button.
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: i18n.t('shell.nav.label'),
      child: Container(
        width: 248,
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        decoration: const BoxDecoration(
          color: RdColors.surface1,
          border: Border(right: BorderSide(color: RdColors.border)),
        ),
        child: SafeArea(
          right: false,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            const RdAppMark(),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'Arknights Nexus',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: RdColors.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (onSearch case final onSearch?) ...[
                        const SizedBox(height: 20),
                        _SidebarSearch(
                          key: const Key('sidebar-search'),
                          label: i18n.t('search.title'),
                          hint: searchShortcutLabel(),
                          onTap: onSearch,
                        ),
                        const SizedBox(height: 16),
                      ] else
                        const SizedBox(height: 28),
                      for (final section in sections)
                        if (section != NexusSection.settings)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _SidebarLink(
                              key: Key('sidebar-${section.name}'),
                              icon: section.icon,
                              label: i18n.t(section.labelKey),
                              selected: section == current,
                              onTap: () => onSelect(section),
                            ),
                          ),
                      const Spacer(),
                      const SizedBox(height: 28),
                      HomeSidebarPanel(
                        onOpenSettings: () => onSelect(NexusSection.settings),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The search palette's button: it looks like the field it opens.
class _SidebarSearch extends StatelessWidget {
  const _SidebarSearch({
    required this.label,
    required this.hint,
    required this.onTap,
    super.key,
  });

  final String label;

  /// The keys that do the same; null on a device without them.
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.control),
      side: const BorderSide(color: RdColors.border),
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: RdColors.surface3,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(Icons.search, size: 20, color: RdColors.text3),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, color: RdColors.text3),
                  ),
                ),
                if (hint case final hint?) SearchKeyCap(hint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarLink extends StatelessWidget {
  const _SidebarLink({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? RdColors.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? RdColors.accentHover : RdColors.text2,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? RdColors.text : RdColors.text2,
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

class _BottomTabs extends StatelessWidget {
  const _BottomTabs({
    required this.i18n,
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });

  final NexusI18n i18n;
  final List<NexusSection> tabs;

  /// The lit tab; a section outside [tabs] lights none.
  final NexusSection selected;
  final ValueChanged<NexusSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: i18n.t('shell.nav.label'),
      child: Container(
        decoration: const BoxDecoration(
          color: RdColors.surface1,
          border: Border(top: BorderSide(color: RdColors.border)),
        ),
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        // The tab InkWells need a Material ancestor for their ink.
        child: SafeArea(
          top: false,
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              children: [
                for (final section in tabs)
                  Expanded(
                    child: _TabButton(
                      key: Key('tab-${section.name}'),
                      icon: section.icon,
                      label: i18n.t(section.tabLabelKey),
                      selected: section == selected,
                      onTap: () => onSelect(section),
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

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? RdColors.accentHover : RdColors.text2;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // The selected tab's icon sits on an accent-soft pill.
              Container(
                width: 52,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? RdColors.accentSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
