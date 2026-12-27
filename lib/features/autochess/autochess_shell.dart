import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/autochess.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../operators/operators_common.dart';
import '../shared/app_prefs.dart';
import '../shared/region_async.dart';
import 'autochess_page.dart';
import 'autochess_providers.dart';
import 'autochess_tool.dart';

/// The registered pages. Tests override this; nothing reads `autochessPages`
/// directly except this provider.
final autochessPagesProvider =
    Provider<List<AutochessPage>>((ref) => autochessPages);

/// The seasons of [index] to show, newest first: one of a region ahead only
/// while the user wants unreleased content.
List<AutochessSeasonInfo> visibleAutochessSeasons(
  AutochessIndex index, {
  required bool includeUnreleased,
}) =>
    [
      for (final season in index.seasons)
        if (includeUnreleased || season.unreleasedSource == null) season,
    ];

/// The season the tool opens with, of [seasons] (newest first): the one that
/// runs in the region at [epochSeconds], else its newest, else the newest of
/// a region ahead. Null without any.
AutochessSeasonInfo? defaultAutochessSeason(
  List<AutochessSeasonInfo> seasons,
  int epochSeconds,
) {
  final own = [
    for (final season in seasons)
      if (season.unreleasedSource == null) season,
  ];
  return own.where((season) => season.isRunningAt(epochSeconds)).firstOrNull ??
      own.firstOrNull ??
      seasons.firstOrNull;
}

/// Every address of the tool: the title, the season and the pages it can
/// show, with the one of the address below.
///
/// Without a season in the address it shows [defaultAutochessSeason]; a page
/// that does not exist or is not ready shows the first one.
class AutochessShell extends ConsumerWidget {
  const AutochessShell({required this.state, super.key});

  static const routeName = 'autochess';

  final GoRouterState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final index = ref.watch(autochessIndexProvider).orLoading;
    final pages = [
      for (final page in ref.watch(autochessPagesProvider))
        if (page.available) page,
    ];
    final page = pages
            .where((page) => page.id == state.pathParameters['page'])
            .firstOrNull ??
        pages.firstOrNull;

    final seasons = switch (index.valueOrNull) {
      final value? => visibleAutochessSeasons(
          value,
          includeUnreleased: ref.watch(includeUnreleasedProvider),
        ),
      null => const <AutochessSeasonInfo>[],
    };
    final seasonId = state.pathParameters['seasonId'];
    final season = seasonId == null
        ? defaultAutochessSeason(
            seasons,
            ref.watch(eventsClockProvider)().millisecondsSinceEpoch ~/ 1000,
          )
        : seasons.where((season) => season.id == seasonId).firstOrNull;

    Widget top(Widget child) =>
        Align(alignment: Alignment.topCenter, child: child);
    final Widget body;
    if (season != null && page != null) {
      body = KeyedSubtree(
        key: ValueKey('autochess-${season.id}-${page.id}'),
        child: page.builder(season.id, state),
      );
    } else if (seasons.isNotEmpty && page != null) {
      body = top(
        ToolMissingView(
          title: i18n.t('autochess.season.missing'),
          label: i18n.t('autochess.season.toTool'),
          path: autochessTool.path,
        ),
      );
    } else {
      body = index.when(
        skipLoadingOnReload: true,
        loading: () => top(RdToolLoading(i18n: i18n)),
        error: (error, _) => top(
          ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(autochessIndexOfProvider),
          ),
        ),
        data: (_) => top(
          RdStatePanel(
            kind: RdStateKind.empty,
            title: i18n.t('kit.pack.notPublished'),
          ),
        ),
      );
    }

    return RdToolPage(
      title: i18n.t(autochessTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      headerBottom: season == null || page == null
          ? null
          : _Header(
              seasons: seasons,
              season: season,
              pages: pages,
              page: page,
              i18n: i18n,
            ),
      child: body,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.seasons,
    required this.season,
    required this.pages,
    required this.page,
    required this.i18n,
  });

  final List<AutochessSeasonInfo> seasons;
  final AutochessSeasonInfo season;
  final List<AutochessPage> pages;
  final AutochessPage page;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final source = season.unreleasedSource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          spacing: 8,
          children: [
            Flexible(
              child: seasons.length < 2
                  ? Text(autochessSeasonLabel(season), style: RdText.secondary)
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: RdSelect<String>(
                        key: const ValueKey('autochess-season'),
                        label: i18n.t('autochess.season.choose'),
                        value: season.id,
                        height: 44,
                        options: [
                          for (final season in seasons)
                            RdSelectOption(
                              season.id,
                              autochessSeasonLabel(season),
                            ),
                        ],
                        // The same page of the other season, in the place
                        // of this one: back leads out of both.
                        onChanged: (id) => context.replace(
                          autochessSeasonPath(id, page: page.id),
                        ),
                      ),
                    ),
            ),
            if (source != null)
              UnreleasedBadge(label: unreleasedLabel(i18n, source)),
          ],
        ),
        if (pages.length > 1)
          _PageStrip(
            seasonId: season.id,
            pages: pages,
            selected: page,
            i18n: i18n,
          ),
      ],
    );
  }
}

/// The pages as one row of chips; it scrolls where they do not all fit.
class _PageStrip extends StatefulWidget {
  const _PageStrip({
    required this.seasonId,
    required this.pages,
    required this.selected,
    required this.i18n,
  });

  final String seasonId;
  final List<AutochessPage> pages;
  final AutochessPage selected;
  final NexusI18n i18n;

  @override
  State<_PageStrip> createState() => _PageStripState();
}

class _PageStripState extends State<_PageStrip> {
  final _selected = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(_PageStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected.id != widget.selected.id) {
      _reveal();
    }
  }

  /// A link can open a page whose chip starts off the edge of a phone.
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
    return RdScrollStrip(
      background: RdColors.bg,
      child: Row(
        spacing: 6,
        children: [
          for (final page in widget.pages)
            KeyedSubtree(
              key: page.id == widget.selected.id ? _selected : null,
              child: RdChip(
                key: ValueKey('autochess-page-${page.id}'),
                label: widget.i18n.t(page.titleKey),
                selected: page.id == widget.selected.id,
                height: 40,
                onPressed: page.id == widget.selected.id
                    ? null
                    : () => context.replace(
                          autochessSeasonPath(widget.seasonId, page: page.id),
                        ),
              ),
            ),
        ],
      ),
    );
  }
}
