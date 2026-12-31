import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/packs/skins.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/skin_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../account/account_providers.dart' show storedItemCountsProvider;
import '../shared/number_format.dart';
import '../shared/region_async.dart';
import '../skins/outfit_sheet.dart';
import '../skins/skins_filter.dart';
import '../skins/skins_providers.dart';
import 'skin_planner_controller.dart';
import 'skin_planner_help.dart';
import 'skin_planner_tool.dart';
import 'skin_planner_widgets.dart';

/// The two halves of the page, side by side where there is room.
enum _View { catalog, list }

/// `/tools/skin-planner`: what the store sells when, and whether the prime
/// lasts for the outfits on the buy list. With [outfitId] (a link) that
/// outfit stands on top.
class SkinPlannerScreen extends ConsumerStatefulWidget {
  const SkinPlannerScreen({this.outfitId, super.key});

  static const routeName = 'skin-planner';

  final String? outfitId;

  @override
  ConsumerState<SkinPlannerScreen> createState() => _SkinPlannerScreenState();
}

class _SkinPlannerScreenState extends ConsumerState<SkinPlannerScreen> {
  final _search = TextEditingController();
  final _catalogScroll = ScrollController();
  _View _view = _View.catalog;

  /// The outfit of the link, until its card is closed.
  late String? _linked = widget.outfitId;

  /// Whether no other page lies over this one; false before the first look.
  bool _wasOnTop = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // An item page changes the depot without telling anyone: one opened from
    // here, or one that lies below.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && !_wasOnTop) {
      Future.microtask(() {
        if (mounted) {
          ref.invalidate(storedItemCountsProvider);
        }
      });
    }
    _wasOnTop = onTop;
  }

  @override
  void didUpdateWidget(SkinPlannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.outfitId != widget.outfitId) {
      _linked = widget.outfitId;
      _view = _View.catalog;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _catalogScroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_catalogScroll.hasClients) {
      _catalogScroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final expanded = context.rdLayout == RdLayout.expanded;
    final calendar = ref.watch(skinPlannerCalendarProvider).orLoading;
    final catalog = ref.watch(skinsCatalogProvider).orLoading;
    final controller = ref.watch(skinPlannerControllerProvider);
    final depot = ref.watch(skinPlannerDepotProvider);
    // Another region's texts would not match it.
    ref.listen(regionProvider, (_, __) => _search.clear());

    final page = calendar.hasValue && catalog.hasValue && controller.isLoaded
        ? _PageData(
            i18n: i18n,
            calendar: calendar.requireValue,
            catalog: catalog.requireValue,
            controller: controller,
            depot: depot,
            estimatesFailed: ref
                    .watch(
                      skinPlannerAheadOfProvider(ref.watch(regionProvider)),
                    )
                    .valueOrNull
                    ?.failed ??
                const [],
          )
        : null;

    final Widget body;
    if (page == null) {
      final failed = calendar.hasError ? calendar : catalog;
      body = SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: failed.hasError
            ? ToolFailureView(
                i18n: i18n,
                error: failed.error!,
                onRetry: () => retrySkinsData(ref),
              )
            : RdToolLoading(i18n: i18n),
      );
    } else {
      final sales = _SaleCalendar(
        page: page,
        search: _search,
        scroll: _catalogScroll,
        linked: _linked,
        onFilter: () => setState(_toTop),
        onCloseLinked: () => setState(() => _linked = null),
      );
      if (expanded) {
        body = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 372, child: _BuyList(page: page)),
            const SizedBox(width: 18),
            Expanded(child: sales),
          ],
        );
      } else if (_view == _View.list) {
        body = _BuyList(page: page);
      } else {
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: sales),
            if (page.budget.steps.isNotEmpty)
              _SummaryBar(
                page: page,
                onTap: () => setState(() => _view = _View.list),
              ),
          ],
        );
      }
    }

    final count = page?.budget.steps.length ?? 0;
    return RdToolPage(
      title: i18n.t(skinPlannerTool.titleKey),
      subtitle: i18n.t(skinPlannerTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        RdIconButton(
          key: const Key('planner-help'),
          icon: Icons.help_outline,
          tooltip: i18n.t('skin_planner.help.title'),
          onPressed: () => showSkinPlannerHelp(context),
        ),
      ],
      headerBottom: expanded
          ? null
          : RdSegmented<_View>(
              semanticLabel: i18n.t('skin_planner.view'),
              selected: _view,
              onChanged: (view) => setState(() => _view = view),
              segments: [
                RdSegment(
                  _View.catalog,
                  i18n.t('skin_planner.view.catalog'),
                ),
                RdSegment(
                  _View.list,
                  count == 0
                      ? i18n.t('skin_planner.view.list')
                      : i18n.t(
                          'skin_planner.view.listCount',
                          {'count': count},
                        ),
                ),
              ],
            ),
      child: body,
    );
  }
}

/// What both halves are made of.
class _PageData {
  _PageData({
    required this.i18n,
    required this.calendar,
    required this.catalog,
    required this.controller,
    required this.depot,
    required this.estimatesFailed,
  });

  final NexusI18n i18n;
  final SkinPlannerCalendar calendar;
  final SkinsCatalog catalog;
  final SkinPlannerController controller;

  /// Prime in the depot, when it has any.
  final int? depot;

  /// The regions whose outfits, and so the estimates from them, are missing.
  final List<RegionCode> estimatesFailed;

  SkinPlannerState get state => controller.state;

  /// Everything on the list, also what the catalogue hides: it was put there
  /// by hand.
  late final PlannerBudget budget = PlannerBudget.of(
    entries: [
      for (final id in state.wanted)
        if (calendar.entry(id) case final entry?) entry,
    ],
    owned: state.owned ?? depot ?? 0,
    income: state.income,
    priceOf: (entry) => state.priceOf(entry.id),
    now: calendar.now,
  );

  /// Outfits on the list this region's data does not have.
  int get unknown => state.wanted.length - budget.steps.length;

  String operatorName(Outfit outfit) => catalog.operatorName(outfit.operatorId);

  /// `에포크/XXIX` names its brand; a collaboration does not.
  String seriesOf(Outfit outfit) => outfit.series.isNotEmpty
      ? outfit.series
      : calendar.data.brand(outfit.brandId)?.name ?? '';
}

/// The store's outfits by the month of their next sale.
class _SaleCalendar extends StatelessWidget {
  const _SaleCalendar({
    required this.page,
    required this.search,
    required this.scroll,
    required this.linked,
    required this.onFilter,
    required this.onCloseLinked,
  });

  final _PageData page;
  final TextEditingController search;
  final ScrollController scroll;
  final String? linked;

  /// The search or the rerun switch changed.
  final VoidCallback onFilter;
  final VoidCallback onCloseLinked;

  @override
  Widget build(BuildContext context) {
    final i18n = page.i18n;
    final controller = page.controller;
    final compact = context.rdLayout == RdLayout.compact;
    final found = {
      for (final outfit in page.catalog.search(SkinsFilter(query: search.text)))
        outfit.id,
    };
    final sections = page.calendar.sections(
      shows: (outfit) => found.contains(outfit.id),
      reruns: controller.state.reruns,
    );
    final linkedId = linked;
    final linkedEntry = linkedId == null ? null : page.calendar.entry(linkedId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: RdSearchField(
                controller: search,
                hintText: i18n.t('skin_planner.search.hint'),
                onChanged: (_) => onFilter(),
                onCleared: onFilter,
              ),
            ),
            const SizedBox(width: 8),
            RdChip(
              key: const Key('planner-reruns'),
              label: i18n.t('skin_planner.reruns'),
              height: 44,
              selected: controller.state.reruns,
              leading: controller.state.reruns
                  ? const Icon(
                      Icons.check,
                      size: 16,
                      color: RdColors.accentText,
                    )
                  : null,
              onPressed: () {
                controller.setReruns(!controller.state.reruns);
                onFilter();
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = rdAutoColumns(constraints.maxWidth, 330, gap: 10);
              Widget grid(List<PlannerOutfit> outfits) => SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: PlannerCard.heightOf(context),
                    ),
                    itemCount: outfits.length,
                    itemBuilder: (context, index) =>
                        _card(context, outfits[index]),
                  );
              return CustomScrollView(
                key: const PageStorageKey('planner-catalog'),
                controller: scroll,
                slivers: [
                  if (page.estimatesFailed.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _NoEstimates(
                          i18n: i18n,
                          regions: page.estimatesFailed,
                        ),
                      ),
                    ),
                  if (linkedId != null && linkedEntry == null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: RdNotice(
                          text: i18n.t('skin_planner.unknown'),
                          tone: RdNoticeTone.warn,
                        ),
                      ),
                    ),
                  if (linkedEntry != null) ...[
                    SliverToBoxAdapter(
                      child: _LinkedHeader(i18n: i18n, onClose: onCloseLinked),
                    ),
                    grid([linkedEntry]),
                    const SliverToBoxAdapter(child: SizedBox(height: 22)),
                  ],
                  if (sections.isEmpty)
                    SliverToBoxAdapter(
                      child: RdStatePanel(
                        kind: RdStateKind.empty,
                        title: page.catalog.outfits.isEmpty
                            ? i18n.t('skins.noData')
                            : i18n.t('skin_planner.empty'),
                        message: page.catalog.outfits.isEmpty
                            ? null
                            : i18n.t('skin_planner.empty.hint'),
                      ),
                    ),
                  for (final (index, section) in sections.indexed) ...[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: index == 0 ? 0 : 22),
                        child: PlannerSectionHeader(
                          i18n: i18n,
                          section: section,
                        ),
                      ),
                    ),
                    grid(section.outfits),
                  ],
                  SliverToBoxAdapter(
                    child: SizedBox(height: compact ? 16 : 24),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _card(BuildContext context, PlannerOutfit entry) {
    final state = page.state;
    final controller = page.controller;
    return PlannerCard(
      key: ValueKey('planner-card-${entry.id}'),
      i18n: page.i18n,
      entry: entry,
      operatorName: page.operatorName(entry.outfit),
      series: page.seriesOf(entry.outfit),
      wanted: state.wanted.contains(entry.id),
      price: state.prices[entry.id],
      defaultPrice: state.price,
      onToggle: () => controller.toggle(entry.id),
      onPrice: (price) => controller.setOutfitPrice(entry.id, price),
      onOpen: () => showOutfitSheet(context, entry.outfit, plannerLink: false),
    );
  }
}

class _LinkedHeader extends StatelessWidget {
  const _LinkedHeader({required this.i18n, required this.onClose});

  final NexusI18n i18n;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: RdHeading(
            i18n.t('skin_planner.section.linked'),
            fontSize: 16,
          ),
        ),
        RdIconButton(
          key: const Key('planner-linked-close'),
          icon: Icons.close,
          tooltip: i18n.t('skin_planner.section.linked.close'),
          filled: false,
          size: 40,
          iconSize: 18,
          onPressed: onClose,
        ),
      ],
    );
  }
}

class _NoEstimates extends ConsumerWidget {
  const _NoEstimates({required this.i18n, required this.regions});

  final NexusI18n i18n;
  final List<RegionCode> regions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RdNotice(
          text: i18n.t('skin_planner.noEstimates', {
            'regions': [
              for (final region in regions) region.value.toUpperCase(),
            ].join(', '),
          }),
          tone: RdNoticeTone.warn,
        ),
        const SizedBox(height: 8),
        RdButton(
          label: i18n.t('kit.retry'),
          variant: RdButtonVariant.tonal,
          height: 40,
          onPressed: () => retrySkinsData(ref),
        ),
      ],
    );
  }
}

/// The totals under the catalogue where the buy list is another view.
class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.page, required this.onTap});

  final _PageData page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final i18n = page.i18n;
    final budget = page.budget;
    final left = i18n.t('skin_planner.sum.barLeft', {
      'left': formatPlanNumber(budget.left),
    });
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Material(
        key: const Key('planner-summary-bar'),
        color: RdColors.accentSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: const BorderSide(color: RdColors.accentLine),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    i18n.t('skin_planner.sum.bar', {
                      'count': budget.steps.length,
                      'needed': formatPlanNumber(budget.needed),
                    }),
                    style: const TextStyle(fontSize: 13, color: RdColors.text),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  budget.isEstimate
                      ? i18n.t('skin_planner.sum.estimate', {'label': left})
                      : left,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: budget.firstShort != null
                        ? RdColors.danger
                        : RdColors.accentText,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: RdColors.accentText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The amounts, their sums and the purchases in order.
class _BuyList extends StatelessWidget {
  const _BuyList({required this.page});

  final _PageData page;

  @override
  Widget build(BuildContext context) {
    final i18n = page.i18n;
    final state = page.state;
    final controller = page.controller;
    final steps = page.budget.steps;
    return CustomScrollView(
      key: const PageStorageKey('planner-list'),
      slivers: [
        SliverToBoxAdapter(child: _Funds(page: page)),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        SliverToBoxAdapter(child: _Summary(page: page)),
        const SliverToBoxAdapter(child: SizedBox(height: 18)),
        if (steps.isEmpty)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('skin_planner.list.empty'),
              message: i18n.t('skin_planner.list.empty.hint'),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RdHeading(i18n.t('skin_planner.list.title')),
            ),
          ),
          SliverList.separated(
            itemCount: steps.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final step = steps[index];
              final outfit = step.entry.outfit;
              return PlannerStepTile(
                key: ValueKey('planner-step-${outfit.id}'),
                i18n: i18n,
                step: step,
                operatorName: page.operatorName(outfit),
                price: state.prices[outfit.id],
                defaultPrice: state.price,
                onPrice: (price) => controller.setOutfitPrice(outfit.id, price),
                onRemove: () => controller.toggle(outfit.id),
                onOpen: () =>
                    showOutfitSheet(context, outfit, plannerLink: false),
              );
            },
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}

/// What the user has, gets and pays.
class _Funds extends StatelessWidget {
  const _Funds({required this.page});

  final _PageData page;

  @override
  Widget build(BuildContext context) {
    final i18n = page.i18n;
    final state = page.state;
    final controller = page.controller;
    final depot = page.depot;
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          RdHeading(i18n.t('skin_planner.fund.title')),
          _row(
            'owned',
            value: state.owned,
            fallback: '${depot ?? 0}',
            onChanged: controller.setOwned,
          ),
          if (depot != null)
            if (state.owned == null)
              Text(i18n.t('skin_planner.fund.owned.depot'), style: RdText.small)
            else if (state.owned != depot)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: RdButton(
                  key: const Key('planner-use-depot'),
                  label: i18n.t(
                    'skin_planner.fund.owned.useDepot',
                    {'count': formatPlanNumber(depot)},
                  ),
                  variant: RdButtonVariant.tonal,
                  height: 38,
                  onPressed: () => controller.setOwned(null),
                ),
              ),
          _row(
            'income',
            value: state.income == 0 ? null : state.income,
            fallback: '0',
            onChanged: controller.setIncome,
          ),
          _row(
            'price',
            value: state.price,
            fallback: i18n.t('skin_planner.price'),
            fallbackCounts: false,
            onChanged: controller.setPrice,
          ),
          Text(i18n.t('skin_planner.fund.price.note'), style: RdText.small),
        ],
      ),
    );
  }

  Widget _row(
    String id, {
    required int? value,
    required String fallback,
    bool fallbackCounts = true,
    required ValueChanged<int?> onChanged,
  }) {
    final label = page.i18n.t('skin_planner.fund.$id');
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 14, color: RdColors.text2),
          ),
        ),
        const SizedBox(width: 10),
        PlannerAmountField(
          key: Key('planner-$id'),
          value: value,
          width: 112,
          height: 42,
          fallback: fallback,
          fallbackCounts: fallbackCounts,
          semanticLabel: label,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// The sums, and what is missing in them.
class _Summary extends StatelessWidget {
  const _Summary({required this.page});

  final _PageData page;

  @override
  Widget build(BuildContext context) {
    final i18n = page.i18n;
    final budget = page.budget;
    final short = budget.firstShort;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        RdAutoGrid(
          columns: 2,
          gap: 8,
          equalHeight: true,
          children: [
            _tile('count', budget.steps.length),
            _tile('needed', budget.needed),
            _tile('income', budget.income, estimate: budget.isEstimate),
            _tile(
              'left',
              budget.left,
              danger: budget.left < 0,
              estimate: budget.isEstimate,
            ),
          ],
        ),
        if (short != null)
          RdNotice(
            text: i18n.t(
              short.isEstimate || short.isDateEstimate
                  ? 'skin_planner.sum.shortEstimate'
                  : 'skin_planner.sum.short',
              {
                'name': short.entry.outfit.name,
                'count': formatPlanNumber(-short.left),
              },
            ),
            tone: RdNoticeTone.danger,
          ),
        if (budget.unpriced > 0)
          RdNotice(
            text: i18n.t(
              'skin_planner.sum.unpriced',
              {'count': budget.unpriced},
            ),
            tone: RdNoticeTone.warn,
          ),
        if (page.unknown > 0)
          RdNotice(
            text: i18n.t('skin_planner.sum.unknown', {'count': page.unknown}),
          ),
      ],
    );
  }

  Widget _tile(
    String id,
    int value, {
    bool danger = false,
    bool estimate = false,
  }) {
    final label = page.i18n.t('skin_planner.sum.$id');
    return RdInset(
      color: RdColors.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            estimate
                ? page.i18n.t('skin_planner.sum.estimate', {'label': label})
                : label,
            style: RdText.small,
          ),
          const SizedBox(height: 4),
          Text(
            formatPlanNumber(value),
            key: Key('planner-sum-$id'),
            style: RdText.mono(
              fontSize: 18,
              color: danger ? RdColors.danger : RdColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
