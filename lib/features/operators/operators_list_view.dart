import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/account_profile.dart';
import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import '../shared/operator_favorites.dart';
import 'operators_common.dart';
import 'operators_list_controller.dart';

const _loadingCardCount = 12;

/// Tile heights (fixed so the grid can lay out lazily): padding, portrait
/// (64 on phones, 72 on PC), 5px gaps and borders, then the lines of name,
/// stars and profession, which grow with the user's text size.
double _tileExtent(BuildContext context, {required bool compact}) {
  final scaler = MediaQuery.textScalerOf(context);
  double line(double size, double height) => scaler.scale(size) / size * height;
  return (compact ? 10 + 64 : 12 + 72) +
      5 +
      line(13, 18) +
      5 +
      line(11, 12) +
      5 +
      line(12, 16) +
      10 +
      2;
}

/// Height of the "more" footer that also acts as the paging sentinel.
const _sentinelHeight = 48.0;

/// Scrollable operator grid with the list states (loading skeletons, error,
/// empty) and `useInfiniteSlice` paging: 36 tiles first, then 24 more each
/// time the footer comes within 240px of the viewport.
///
/// Every tile carries a favourite star ([operatorFavoritesProvider], which
/// the detail page shares), and names the stat the list is ordered by.
class OperatorsGridView extends ConsumerStatefulWidget {
  const OperatorsGridView({
    required this.compact,
    required this.onSelect,
    this.selectedId,
    this.padding = EdgeInsets.zero,
    this.onScroll,
    super.key,
  });

  /// Phone tiles (stars under the portrait) instead of the PC tiles.
  final bool compact;
  final ValueChanged<OperatorSummary> onSelect;
  final String? selectedId;
  final EdgeInsets padding;

  /// Scroll offset listener (condensing header).
  final ValueChanged<double>? onScroll;

  @override
  ConsumerState<OperatorsGridView> createState() => _OperatorsGridViewState();
}

class _OperatorsGridViewState extends ConsumerState<OperatorsGridView> {
  late final ScrollController _scrollController;
  late final OperatorsListController _list;

  @override
  void initState() {
    super.initState();
    _list = ref.read(operatorsListControllerProvider);
    _scrollController =
        ScrollController(initialScrollOffset: _list.scrollOffset)
          ..addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// IntersectionObserver with `rootMargin: 240px` on the footer sentinel.
  bool get _sentinelNearViewport {
    if (!_scrollController.hasClients) {
      return false;
    }
    final position = _scrollController.position;
    return position.extentAfter - _sentinelHeight <= 240;
  }

  void _handleScroll() {
    final list = ref.read(operatorsListControllerProvider);
    list.scrollOffset = _scrollController.position.pixels;
    if (list.hasMore && _sentinelNearViewport) {
      list.loadMore();
    }
    widget.onScroll?.call(_scrollController.position.pixels);
  }

  void _scheduleSentinelCheck(OperatorsListController list) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && list.hasMore && _sentinelNearViewport) {
        list.loadMore();
      }
    });
  }

  Future<void> _toggleFavorite(OperatorSummary operator) async {
    try {
      await ref
          .read(operatorFavoritesProvider.notifier)
          .toggle(_list.favoriteIdOf(operator.id));
    } catch (_) {
      if (mounted) {
        showNexusMessage(
          context,
          ref.read(i18nProvider).t('operatorDetail.messages.favoriteFailed'),
        );
      }
    }
  }

  String _favoriteLabel(NexusI18n i18n, OperatorSummary operator, bool on) =>
      i18n.t(
        on
            ? 'rd.operators.list2.favorite.remove'
            : 'rd.operators.list2.favorite.add',
        {'name': operator.name},
      );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final account = ref.watch(accountProfileProvider).valueOrNull;
    final favorites =
        ref.watch(operatorFavoritesProvider).valueOrNull ?? const <String>{};
    final list = ref.watch(operatorsListControllerProvider);

    final List<Widget> slivers;
    if (list.errorMessage.isNotEmpty) {
      slivers = [
        SliverToBoxAdapter(
          child: RdStatePanel(
            kind: RdStateKind.error,
            title: i18n.t('operatorsList.states.errorTitle'),
            message: list.errorMessage,
            action: RdButton(
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: list.load,
            ),
          ),
        ),
      ];
    } else if (list.isLoading) {
      slivers = [
        SliverToBoxAdapter(
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i18n.t('operatorsList.states.loadingTitle'),
                  style: TextStyle(
                    fontSize: widget.compact ? 16 : 17,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  i18n.t('operatorsList.states.loadingDescription'),
                  style: RdText.muted,
                ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 14)),
        _grid(
          _loadingCardCount,
          (context, index) => _LoadingTile(compact: widget.compact),
        ),
      ];
    } else {
      _scheduleSentinelCheck(list);
      final hasOperators =
          list.operatorList.isNotEmpty || list.unreleasedList.isNotEmpty;
      slivers = [
        if (hasOperators && list.sort.isStat)
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 10),
            sliver: SliverToBoxAdapter(
              // The stat orders compare numbers without trust, potential or
              // modules; the list says so where the numbers are.
              child: Text(
                i18n.t('rd.operators.list2.sort.statNote'),
                key: const Key('operators-sort-note'),
                style: RdText.small,
              ),
            ),
          ),
        if (list.unreleasedList.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.only(
              bottom: list.operatorList.isEmpty
                  ? 0
                  : widget.compact
                      ? 12
                      : 14,
            ),
            sliver: SliverToBoxAdapter(
              child: UnreleasedStrip(
                operators: list.unreleasedList,
                expanded: list.unreleasedExpanded,
                compact: widget.compact,
                selectedId: widget.selectedId,
                favorites: favorites,
                favoriteLabel: (operator) => _favoriteLabel(
                  i18n,
                  operator,
                  favorites.contains(operator.id),
                ),
                onToggleFavorite: _toggleFavorite,
                onToggle: list.toggleUnreleasedExpanded,
                onSelect: widget.onSelect,
              ),
            ),
          ),
        if (list.reserveLoading ||
            list.filters.reserve && list.reserveFailed ||
            list.reserveList.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.only(
              // The strip above leaves this gap only over the grid.
              top: list.operatorList.isEmpty && list.unreleasedList.isNotEmpty
                  ? 12
                  : 0,
              bottom: widget.compact ? 12 : 14,
            ),
            sliver: SliverToBoxAdapter(
              child: ReserveStrip(
                operators: list.reserveList,
                loading: list.reserveLoading,
                failed: list.reserveFailed,
                expanded: list.reserveExpanded,
                compact: widget.compact,
                selectedId: widget.selectedId,
                onToggle: list.toggleReserveExpanded,
                onRetry: list.retryReserve,
                onSelect: widget.onSelect,
              ),
            ),
          ),
        if (!hasOperators)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('operatorsList.states.emptyTitle'),
              message: i18n.t('operatorsList.states.emptyDescription'),
            ),
          ),
        _grid(
          list.visibleCount,
          (context, index) {
            final operator = list.operatorList[index];
            final favorite = favorites.contains(list.favoriteIdOf(operator.id));
            final profession = i18n.profession(operator.profession);
            final forms = [
              for (final form in list.formsOf(operator.id))
                i18n.profession(form.profession),
            ];
            return OperatorTile(
              key: ValueKey('operator-tile-${operator.id}'),
              operator: operator,
              compact: widget.compact,
              selected: operator.id == widget.selectedId,
              professionLabel: profession,
              professionLine: forms.isEmpty
                  ? null
                  : i18n.t('rd.operators.list2.forms.line', {
                      'class': profession,
                      'count': forms.length,
                      'total': forms.length + 1,
                    }),
              formsLabel: forms.isEmpty
                  ? null
                  : i18n.t('rd.operators.list2.forms.others', {
                      'classes': forms.join(', '),
                    }),
              isForm: list.isForm(operator.id),
              sortLabel: list.sortValueLabel(operator, i18n),
              account: account,
              ownedLabel: i18n.t('account.owned'),
              notOwnedLabel: i18n.t('account.notOwned'),
              favorite: favorite,
              favoriteLabel: _favoriteLabel(i18n, operator, favorite),
              onToggleFavorite: () => _toggleFavorite(operator),
              onTap: () => widget.onSelect(operator),
            );
          },
        ),
        if (list.hasMore)
          SliverToBoxAdapter(
            child: SizedBox(
              height: _sentinelHeight,
              child: Center(
                child: Text(
                  i18n.t('rd.operators.list.more'),
                  style: RdText.small,
                ),
              ),
            ),
          ),
      ];
    }

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverPadding(
          padding: widget.padding,
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
      ],
    );
  }

  /// `repeat(auto-fill, minmax(112px, 1fr))` (PC) / three columns on phones.
  Widget _grid(int count, NullableIndexedWidgetBuilder builder) {
    final gap = widget.compact ? 8.0 : 10.0;
    final minTile = widget.compact ? 100.0 : 112.0;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = rdAutoColumns(width, minTile, gap: gap, min: 2);
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
            mainAxisExtent: _tileExtent(context, compact: widget.compact),
          ),
          delegate: SliverChildBuilderDelegate(builder, childCount: count),
        );
      },
    );
  }
}

/// Operator card of the list grid: portrait, name, rarity and profession,
/// with the favourite star in its corner.
class OperatorTile extends StatefulWidget {
  const OperatorTile({
    required this.operator,
    required this.compact,
    required this.selected,
    required this.professionLabel,
    required this.onTap,
    this.professionLine,
    this.formsLabel,
    this.isForm = false,
    this.sortLabel,
    this.account,
    this.ownedLabel = '',
    this.notOwnedLabel = '',
    this.favorite = false,
    this.favoriteLabel = '',
    this.onToggleFavorite,
    super.key,
  });

  final OperatorSummary operator;
  final bool compact;
  final bool selected;
  final String professionLabel;
  final VoidCallback onTap;

  /// Shown for the profession when the operator has other classes too
  /// ("캐스터 외 2"), and what they are ("다른 직군: 가드, 메딕"): a mark in the
  /// corner carries that, since an order or an account takes the line.
  final String? professionLine;
  final String? formsLabel;

  /// One of an operator's other classes. The operator's own tile has the
  /// same name, so the class is written in the corner whatever the last
  /// line says.
  final bool isForm;

  /// What the list is ordered by, for this operator ("체력 5,988"); shown in
  /// place of the profession. Null keeps the tile's own last line.
  final String? sortLabel;

  /// The imported account: owned operators show their elite and level in
  /// place of the profession, the others are faded.
  final AccountProfile? account;
  final String ownedLabel;
  final String notOwnedLabel;

  /// Whether the operator is a favourite, and the star that changes it; no
  /// star without [onToggleFavorite].
  final bool favorite;
  final String favoriteLabel;
  final VoidCallback? onToggleFavorite;

  @override
  State<OperatorTile> createState() => _OperatorTileState();
}

class _OperatorTileState extends State<OperatorTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final operator = widget.operator;
    final compact = widget.compact;
    final stars = '★' * operator.rarity;
    final selected = widget.selected;
    final borderColor =
        selected || _hovered ? RdColors.accentLine : RdColors.hairline;
    final background = selected ? RdColors.accentSoft : RdColors.surface2;
    final portrait = compact ? 64.0 : 72.0;
    final account = widget.account;
    final owned = account?.operator(operator.id);
    final faded = account != null && owned == null;
    final sortLabel = widget.sortLabel;

    Widget line(String text, double size, double lineHeight, TextStyle style) {
      return Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        strutStyle: StrutStyle(
          fontSize: size,
          height: lineHeight / size,
          forceStrutHeight: true,
        ),
        style: style.copyWith(fontSize: size),
      );
    }

    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 6 : 8,
        compact ? 10 : 12,
        compact ? 6 : 8,
        10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: RdPortrait(
              charId: operator.id,
              name: operator.name,
              size: portrait,
              radius: RdRadii.control,
            ),
          ),
          const SizedBox(height: 5),
          line(
            operator.name,
            13,
            18,
            const TextStyle(fontWeight: FontWeight.w600, color: RdColors.text),
          ),
          const SizedBox(height: 5),
          line(
            stars,
            11,
            12,
            const TextStyle(letterSpacing: -0.5, color: RdColors.rarity),
          ),
          const SizedBox(height: 5),
          if (sortLabel != null)
            line(
              sortLabel,
              12,
              16,
              const TextStyle(color: RdColors.text2),
            )
          else if (owned != null)
            line(
              'E${owned.elite} · Lv.${owned.level}',
              12,
              16,
              const TextStyle(color: RdColors.accentText),
            )
          else
            line(
              widget.professionLine ?? widget.professionLabel,
              12,
              16,
              const TextStyle(color: RdColors.text3),
            ),
        ],
      ),
    );

    final tile = Semantics(
      button: true,
      selected: selected,
      label: [
        operator.name,
        stars,
        widget.professionLabel,
        if (widget.formsLabel case final others?) others,
        if (sortLabel != null) sortLabel,
        if (owned != null)
          '${widget.ownedLabel} E${owned.elite} Lv.${owned.level}'
        else if (faded)
          widget.notOwnedLabel,
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.card),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          child: faded ? Opacity(opacity: 0.45, child: content) : content,
        ),
      ),
    );
    final onToggleFavorite = widget.onToggleFavorite;
    final formsLabel = widget.formsLabel;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: onToggleFavorite == null && formsLabel == null && !widget.isForm
          ? tile
          : Stack(
              fit: StackFit.expand,
              children: [
                tile,
                if (formsLabel != null)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: ExcludeSemantics(
                      child: Tooltip(
                        message: formsLabel,
                        child: const Icon(
                          Icons.swap_horiz_rounded,
                          key: Key('operator-tile-forms'),
                          size: 18,
                          color: RdColors.accentText,
                        ),
                      ),
                    ),
                  ),
                if (widget.isForm)
                  Positioned(
                    top: 6,
                    left: 6,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: _ClassMark(label: widget.professionLabel),
                      ),
                    ),
                  ),
                // Beside the tile, not inside it: the star is a button of
                // its own for the pointer and for screen readers.
                if (onToggleFavorite != null)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: OperatorFavoriteStar(
                      key: ValueKey('operator-favorite-${operator.id}'),
                      favorite: widget.favorite,
                      label: widget.favoriteLabel,
                      size: compact ? 36 : 32,
                      onPressed: onToggleFavorite,
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The class of one of an operator's forms, over the corner of its tile.
class _ClassMark extends StatelessWidget {
  const _ClassMark({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.accentLine),
      ),
      child: Text(
        label,
        maxLines: 1,
        style: const TextStyle(
          fontSize: 10,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: RdColors.accentText,
        ),
      ),
    );
  }
}

/// The favourite star of a list tile: an outline until the operator is a
/// favourite, gold afterwards.
class OperatorFavoriteStar extends StatelessWidget {
  const OperatorFavoriteStar({
    required this.favorite,
    required this.label,
    required this.onPressed,
    this.size = 32,
    this.iconSize = 18,
    this.backdrop = false,
    this.cornerInset,
    super.key,
  });

  final bool favorite;

  /// What a tap does, with the operator's name ("Ash 즐겨찾기에 추가").
  final String label;
  final VoidCallback onPressed;

  /// Side of the tap target.
  final double size;
  final double iconSize;

  /// A dark disc behind the star, for a star drawn over a portrait.
  final bool backdrop;

  /// Draws the star this far from the top right corner of the tap target
  /// instead of in its middle: a target larger than the corner it marks.
  final EdgeInsets? cornerInset;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      favorite ? Icons.star_rounded : Icons.star_outline_rounded,
      size: iconSize,
      color: favorite ? RdColors.gold : RdColors.text3,
    );
    final star = backdrop
        ? Container(
            width: iconSize + 4,
            height: iconSize + 4,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: RdColors.surface2,
              shape: BoxShape.circle,
            ),
            child: icon,
          )
        : icon;
    final cornerInset = this.cornerInset;
    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 600),
      child: Semantics(
        button: true,
        toggled: favorite,
        label: label,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: size / 2,
          child: SizedBox.square(
            dimension: size,
            child: cornerInset == null
                ? Center(child: star)
                : Align(
                    alignment: Alignment.topRight,
                    child: Padding(padding: cornerInset, child: star),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The operators the selected region has not released yet, kept out of the
/// grid: one collapsible card above it ("미실장 17명 · CN 공식 데이터")
/// whose expanded body is a horizontal row of small tiles.
class UnreleasedStrip extends ConsumerWidget {
  const UnreleasedStrip({
    required this.operators,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.onSelect,
    this.selectedId,
    this.favorites = const {},
    this.favoriteLabel,
    this.onToggleFavorite,
    super.key,
  });

  final List<OperatorSummary> operators;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final ValueChanged<OperatorSummary> onSelect;
  final String? selectedId;

  /// The favourite operators' ids, and the star of each tile; no stars
  /// without [onToggleFavorite].
  final Set<String> favorites;
  final String Function(OperatorSummary operator)? favoriteLabel;
  final ValueChanged<OperatorSummary>? onToggleFavorite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final sources = {
      for (final operator in operators)
        operator.unreleasedSource!.toUpperCase(),
    }.join(' · ');
    final title = i18n.t('rd.operators.strip.title', {
      'count': formatWholeNumber(operators.length),
    });
    final portrait = compact ? 52.0 : 56.0;
    final onToggleFavorite = this.onToggleFavorite;
    return _StripCard(
      toggleKey: const Key('operators-unreleased-strip-toggle'),
      semanticLabel: '$title, $sources',
      badge: UnreleasedBadge(label: sources),
      title: title,
      note: i18n.t('rd.operators.strip.source', {'source': sources}),
      peek: operators.take(5).toList(),
      expanded: expanded,
      compact: compact,
      onToggle: onToggle,
      body: _SidewaysList(
        key: const Key('operators-unreleased-strip'),
        // Portrait, the badge hanging 4px below it, gap and the name line,
        // which grows with the user's text size.
        height: portrait +
            4 +
            4 +
            (MediaQuery.textScalerOf(context).scale(12) * 18 / 12)
                .ceilToDouble(),
        compact: compact,
        itemCount: operators.length,
        itemBuilder: (context, index) {
          final operator = operators[index];
          return _UnreleasedTile(
            key: ValueKey('operator-tile-${operator.id}'),
            operator: operator,
            width: compact ? 60 : 68,
            portrait: portrait,
            selected: operator.id == selectedId,
            // A finger needs a larger target than a pointer.
            favoriteSize: compact ? 36 : 30,
            label: [
              operator.name,
              '★' * operator.rarity,
              i18n.profession(operator.profession),
              unreleasedLabel(i18n, operator.unreleasedSource!),
            ].join(', '),
            favorite: favorites.contains(operator.id),
            favoriteLabel: favoriteLabel?.call(operator) ?? '',
            onToggleFavorite: onToggleFavorite == null
                ? null
                : () => onToggleFavorite(operator),
            onTap: () => onSelect(operator),
          );
        },
      ),
    );
  }
}

/// The operators nobody can obtain, when the filter asks for them: a card of
/// their own above the grid, with rarity and class under each name, since
/// several share one with a real operator or with each other. They cannot be
/// favourites.
class ReserveStrip extends ConsumerWidget {
  const ReserveStrip({
    required this.operators,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.onRetry,
    required this.onSelect,
    this.loading = false,
    this.failed = false,
    this.selectedId,
    super.key,
  });

  final List<OperatorSummary> operators;

  /// Their pack is on its way, or could not be loaded.
  final bool loading;
  final bool failed;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final VoidCallback onRetry;
  final ValueChanged<OperatorSummary> onSelect;
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final ready = !loading && !failed;
    final title = ready
        ? i18n.t('rd.operators.list2.reserve.title', {
            'count': formatWholeNumber(operators.length),
          })
        : i18n.t('rd.operators.list2.reserve');
    final side = EdgeInsets.symmetric(horizontal: compact ? 12 : 14);
    final Widget content;
    if (failed) {
      content = Padding(
        padding: side,
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                i18n.t('rd.operators.list2.reserve.failed'),
                style: RdText.muted,
              ),
            ),
            RdButton(
              key: const Key('operators-reserve-retry'),
              label: i18n.t('kit.retry'),
              variant: RdButtonVariant.tonal,
              onPressed: onRetry,
            ),
          ],
        ),
      );
    } else if (loading) {
      content = Padding(
        padding: side,
        child: RdPulse(
          child: RdSkeleton(height: _ReserveTile.heightOf(context)),
        ),
      );
    } else {
      content = _SidewaysList(
        key: const Key('operators-reserve-strip'),
        height: _ReserveTile.heightOf(context),
        compact: compact,
        itemCount: operators.length,
        itemBuilder: (context, index) {
          final operator = operators[index];
          return _ReserveTile(
            key: ValueKey('operator-tile-${operator.id}'),
            operator: operator,
            detail: '★${operator.rarity} · '
                '${i18n.profession(operator.profession)}',
            selected: operator.id == selectedId,
            onTap: () => onSelect(operator),
          );
        },
      );
    }
    return _StripCard(
      toggleKey: const Key('operators-reserve-strip-toggle'),
      semanticLabel: title,
      title: title,
      peek: operators.take(5).toList(),
      expanded: expanded,
      compact: compact,
      onToggle: onToggle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Padding(
            padding: side,
            child: Text(
              i18n.t('rd.operators.list2.reserve.note'),
              style: RdText.small,
            ),
          ),
          content,
        ],
      ),
    );
  }
}

/// A collapsible card above the grid: a 48px header over [body].
class _StripCard extends StatelessWidget {
  const _StripCard({
    required this.toggleKey,
    required this.semanticLabel,
    required this.title,
    required this.expanded,
    required this.compact,
    required this.onToggle,
    required this.body,
    this.badge,
    this.note = '',
    this.peek = const [],
  });

  final Key toggleKey;
  final String semanticLabel;
  final Widget? badge;
  final String title;

  /// Faint text after the title, cut where the header ends.
  final String note;

  /// Portraits shown on the closed card where there is room.
  final List<OperatorSummary> peek;
  final bool expanded;
  final bool compact;
  final VoidCallback onToggle;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    final header = Semantics(
      button: true,
      expanded: expanded,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        key: toggleKey,
        borderRadius: BorderRadius.circular(RdRadii.card),
        onTap: onToggle,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14),
            child: Row(
              children: [
                if (badge != null) ...[badge, const SizedBox(width: 10)],
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    note.isEmpty ? '' : '· $note',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: RdColors.text3),
                  ),
                ),
                if (!expanded && !compact) ...[
                  const SizedBox(width: 8),
                  _PortraitPeek(operators: peek),
                ],
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: const Icon(
                    Icons.keyboard_arrow_down,
                    size: 20,
                    color: RdColors.text3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      container: true,
      child: Material(
        color: RdColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.card),
          side: const BorderSide(color: RdColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (expanded)
              Padding(
                padding: EdgeInsets.only(bottom: compact ? 12 : 14, top: 2),
                child: body,
              ),
          ],
        ),
      ),
    );
  }
}

/// The row of tiles of a [_StripCard]. [key] is the one of the list view.
class _SidewaysList extends StatefulWidget {
  const _SidewaysList({
    required this.height,
    required this.compact,
    required this.itemCount,
    required this.itemBuilder,
    super.key,
  });

  final double height;
  final bool compact;
  final int itemCount;
  final NullableIndexedWidgetBuilder itemBuilder;

  @override
  State<_SidewaysList> createState() => _SidewaysListState();
}

class _SidewaysListState extends State<_SidewaysList> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// A plain mouse wheel scrolls the row sideways (it has no vertical
  /// extent of its own) instead of the list around it.
  void _handleWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_scroll.hasClients) {
      return;
    }
    final delta =
        event.scrollDelta.dx != 0 ? event.scrollDelta.dx : event.scrollDelta.dy;
    final position = _scroll.position;
    if (position.maxScrollExtent <= 0) {
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _scroll.jumpTo(
        (position.pixels + delta)
            .clamp(position.minScrollExtent, position.maxScrollExtent),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    return Listener(
      onPointerSignal: _handleWheel,
      child: SizedBox(
        height: widget.height,
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14),
          itemCount: widget.itemCount,
          separatorBuilder: (context, index) =>
              SizedBox(width: compact ? 8 : 10),
          itemBuilder: widget.itemBuilder,
        ),
      ),
    );
  }
}

/// Small tile of the [ReserveStrip]: portrait, the name on two lines (some
/// are long and only differ at the end), rarity and class.
class _ReserveTile extends StatefulWidget {
  const _ReserveTile({
    required this.operator,
    required this.detail,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final OperatorSummary operator;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  static const _width = 104.0;
  static const _portrait = 56.0;

  /// Font size and line height of the name and of the line under it.
  static const _name = (size: 12.0, height: 16 / 12);
  static const _detail = (size: 11.0, height: 16 / 11);

  /// One line of [font] at the system's text size, in whole pixels.
  static double _line(
    BuildContext context,
    ({double size, double height}) font,
  ) =>
      (MediaQuery.textScalerOf(context).scale(font.size) * font.height)
          .ceilToDouble();

  /// Grows with the system's text size: the last line is what tells
  /// operators of one name apart.
  static double heightOf(BuildContext context) =>
      _portrait + 6 + 2 * _line(context, _name) + 2 + _line(context, _detail);

  @override
  State<_ReserveTile> createState() => _ReserveTileState();
}

class _ReserveTileState extends State<_ReserveTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final operator = widget.operator;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: '${operator.name}, ${widget.detail}',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox(
            width: _ReserveTile._width,
            child: Column(
              children: [
                DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(RdRadii.control),
                    border: Border.all(
                      color: widget.selected || _hovered
                          ? RdColors.accentLine
                          : Colors.transparent,
                      width: widget.selected ? 2 : 1,
                    ),
                  ),
                  child: RdPortrait(
                    charId: operator.id,
                    name: operator.name,
                    size: _ReserveTile._portrait,
                    radius: RdRadii.control,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 2 * _ReserveTile._line(context, _ReserveTile._name),
                  child: Text(
                    operator.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: _ReserveTile._name.size,
                      height: _ReserveTile._name.height,
                      color:
                          widget.selected ? RdColors.accentText : RdColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: _ReserveTile._detail.size,
                    height: _ReserveTile._detail.height,
                    color: RdColors.text3,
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

/// Up to five overlapping portraits on the collapsed strip.
class _PortraitPeek extends StatelessWidget {
  const _PortraitPeek({required this.operators});

  final List<OperatorSummary> operators;

  static const _size = 26.0;
  static const _step = 20.0;

  @override
  Widget build(BuildContext context) {
    if (operators.isEmpty) {
      return const SizedBox.shrink();
    }
    return ExcludeSemantics(
      child: SizedBox(
        width: _size + (operators.length - 1) * _step + 4,
        height: _size + 4,
        child: Stack(
          children: [
            for (final (i, operator) in operators.indexed)
              Positioned(
                left: i * _step,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: RdColors.surface2,
                    borderRadius: BorderRadius.circular(RdRadii.chip + 2),
                  ),
                  child: RdPortrait(
                    charId: operator.id,
                    name: operator.name,
                    size: _size,
                    radius: RdRadii.chip,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small tile of the unreleased strip: portrait with the source badge and
/// the name under it.
class _UnreleasedTile extends StatefulWidget {
  const _UnreleasedTile({
    required this.operator,
    required this.width,
    required this.portrait,
    required this.selected,
    required this.label,
    required this.onTap,
    this.favorite = false,
    this.favoriteLabel = '',
    this.favoriteSize = 30,
    this.onToggleFavorite,
    super.key,
  });

  final OperatorSummary operator;
  final double width;
  final double portrait;
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final bool favorite;

  /// Side of the star's tap target; the star itself stays in the
  /// portrait's corner.
  final double favoriteSize;
  final String favoriteLabel;
  final VoidCallback? onToggleFavorite;

  @override
  State<_UnreleasedTile> createState() => _UnreleasedTileState();
}

class _UnreleasedTileState extends State<_UnreleasedTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final operator = widget.operator;
    final highlight = widget.selected || _hovered;
    final onToggleFavorite = widget.onToggleFavorite;
    final tile = Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: SizedBox(
            width: widget.width,
            child: Column(
              children: [
                SizedBox(
                  width: widget.portrait,
                  height: widget.portrait,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(RdRadii.control),
                          border: Border.all(
                            color: highlight
                                ? RdColors.accentLine
                                : Colors.transparent,
                            width: widget.selected ? 2 : 1,
                          ),
                        ),
                        child: RdPortrait(
                          charId: operator.id,
                          name: operator.name,
                          size: widget.portrait,
                          radius: RdRadii.control,
                        ),
                      ),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: UnreleasedBadge(
                          key: ValueKey('operator-unreleased-${operator.id}'),
                          label: operator.unreleasedSource!.toUpperCase(),
                          small: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  operator.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  strutStyle: const StrutStyle(
                    fontSize: 12,
                    height: 18 / 12,
                    forceStrutHeight: true,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color:
                        widget.selected ? RdColors.accentText : RdColors.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (onToggleFavorite == null) {
      return tile;
    }
    // The star's 18px disc sits in the portrait's top right corner (4px
    // down, 2px in), across from the source badge. Its tap target starts at
    // the tile's edge and reaches over the portrait.
    final side = (widget.width - widget.portrait) / 2;
    return Stack(
      children: [
        tile,
        Positioned(
          top: 0,
          right: 0,
          child: OperatorFavoriteStar(
            key: ValueKey('operator-favorite-${operator.id}'),
            favorite: widget.favorite,
            label: widget.favoriteLabel,
            size: widget.favoriteSize,
            iconSize: 14,
            backdrop: true,
            cornerInset: EdgeInsets.only(top: 4, right: side + 2),
            onPressed: onToggleFavorite,
          ),
        ),
      ],
    );
  }
}

class _LoadingTile extends StatelessWidget {
  const _LoadingTile({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 64.0 : 72.0;
    return Container(
      padding: EdgeInsets.fromLTRB(6, compact ? 10 : 14, 6, 14),
      decoration: BoxDecoration(
        color: RdColors.surface2,
        borderRadius: BorderRadius.circular(RdRadii.card),
        border: Border.all(color: RdColors.line2),
      ),
      child: Column(
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: RdColors.portrait,
              borderRadius: BorderRadius.circular(RdRadii.control),
            ),
            child: const RdPulse(
              child: RdSkeleton(
                width: 44,
                height: 44,
                radius: RdRadii.control,
                color: RdColors.soft,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const RdPulse(child: RdSkeleton(height: 12, widthFactor: 0.72)),
        ],
      ),
    );
  }
}
