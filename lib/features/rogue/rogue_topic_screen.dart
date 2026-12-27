import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_mechanics.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'rogue_enemies.dart';
import 'rogue_enemies_tab.dart';
import 'rogue_events_tab.dart';
import 'rogue_mechanics_tab.dart';
import 'rogue_operations_tab.dart';
import 'rogue_overview_tab.dart';
import 'rogue_providers.dart';
import 'rogue_relics_tab.dart';
import 'rogue_runs_tabs.dart';
import 'rogue_theme_gate.dart';
import 'rogue_tool.dart';

/// `/tools/rogue/:topicId?tab=`: the guide of one theme.
class RogueTopicScreen extends ConsumerStatefulWidget {
  const RogueTopicScreen({
    required this.topicId,
    this.tab = RogueTab.overview,
    this.relicId,
    this.enemyId,
    super.key,
  });

  static const routeName = 'rogue-topic';

  final String topicId;

  /// The page keeps the open tab in its address, so a link to it and the way
  /// back from an entry both lead there.
  final RogueTab tab;

  /// The collectible a link opens over [RogueTab.relics].
  final String? relicId;

  /// The enemy a link opens over [RogueTab.enemies].
  final String? enemyId;

  @override
  ConsumerState<RogueTopicScreen> createState() => _RogueTopicScreenState();
}

class _RogueTopicScreenState extends ConsumerState<RogueTopicScreen> {
  /// The collectible or enemy of the address once its sheet was opened. The
  /// tab is built anew whenever another region's guide loads and must not
  /// open it again.
  String? _opened;

  @override
  void didUpdateWidget(RogueTopicScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topicId != widget.topicId ||
        oldWidget.relicId != widget.relicId ||
        oldWidget.enemyId != widget.enemyId) {
      _opened = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final RogueTopicScreen(:topicId, :tab, :relicId, :enemyId) = widget;
    final i18n = ref.watch(i18nProvider);
    final guide = ref.watch(visibleRogueGuideProvider(topicId));
    final topic = ref.watch(rogueIndexProvider).valueOrNull?.topic(topicId);
    // Held here so that a tab keeps its search while another one is open.
    ref
      ..watch(rogueEnemyFilterProvider(topicId).select((_) => null))
      ..watch(rogueRelicFilterProvider(topicId).select((_) => null))
      ..watch(rogueEventFilterProvider(topicId).select((_) => null))
      ..watch(rogueMechanicFilterProvider(topicId).select((_) => null));

    return RdToolPage(
      title: topic?.name ?? i18n.t(rogueTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: rogueTool.path,
      scrollable: false,
      headerBottom: isRogueThemeMissing(ref, topicId)
          ? null
          : _TabBar(topicId: topicId, selected: tab, i18n: i18n),
      child: RogueThemeGate(
        topicId: topicId,
        child: guide.orLoading.when(
          skipLoadingOnReload: true,
          loading: () => Align(
            alignment: Alignment.topCenter,
            child: RdToolLoading(i18n: i18n),
          ),
          error: (error, _) => Align(
            alignment: Alignment.topCenter,
            child: ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(rogueGuideOfProvider),
            ),
          ),
          data: (guide) => switch (tab) {
            RogueTab.overview => RogueOverviewTab(guide: guide, i18n: i18n),
            RogueTab.operations =>
              RogueOperationsTab(topicId: topicId, guide: guide, i18n: i18n),
            RogueTab.enemies => RogueEnemiesTab(
                topicId: topicId,
                guide: guide,
                linkedEnemyId: enemyId,
                isLinkOpened: enemyId == _opened,
                onLinkOpened: () => _opened = enemyId,
              ),
            RogueTab.relics => RogueRelicsTab(
                topicId: topicId,
                guide: guide,
                linkedRelicId: relicId,
                isLinkOpened: relicId == _opened,
                onLinkOpened: () => _opened = relicId,
              ),
            RogueTab.events => RogueEventsTab(topicId: topicId, guide: guide),
            RogueTab.mechanics =>
              RogueMechanicsTab(topicId: topicId, guide: guide),
            RogueTab.squads => RogueSquadsTab(guide: guide, i18n: i18n),
            RogueTab.difficulty => RogueDifficultyTab(guide: guide, i18n: i18n),
            RogueTab.endings =>
              RogueEndingsTab(topicId: topicId, guide: guide, i18n: i18n),
          },
        ),
      ),
    );
  }
}

/// The tabs as one row of chips; it scrolls where they do not all fit.
class _TabBar extends StatefulWidget {
  const _TabBar({
    required this.topicId,
    required this.selected,
    required this.i18n,
  });

  final String topicId;
  final RogueTab selected;
  final NexusI18n i18n;

  @override
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> {
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_TabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _reveal();
    }
  }

  /// A link can open a tab whose chip starts off the edge of a phone.
  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selected.currentContext;
      if (chip != null && chip.mounted) {
        Scrollable.ensureVisible(chip, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      for (final tab in RogueTab.values)
        if (tab != RogueTab.mechanics ||
            rogueThemesWithMechanics.contains(widget.topicId))
          tab,
    ];
    return RdScrollStrip(
      background: RdColors.bg,
      child: Row(
        children: [
          for (final tab in tabs) ...[
            if (tab != tabs.first) const SizedBox(width: 6),
            KeyedSubtree(
              key: tab == widget.selected ? _selected : null,
              child: RdChip(
                key: ValueKey('rogue-tab-${tab.name}'),
                label: widget.i18n.t('rogue.tab.${tab.name}'),
                selected: tab == widget.selected,
                height: 40,
                onPressed: tab == widget.selected
                    ? null
                    : () => context.replace(
                          roguePath(widget.topicId, tab: tab),
                        ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
