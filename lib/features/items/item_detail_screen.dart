import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/item.dart';
import '../../domain/packs/item_extras.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart'
    show ItemIcon, NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../farm/farm_providers.dart';
import '../farm/farm_sources_sheet.dart';
import '../farm/farm_tool.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../plan/plan_shortage.dart';
import '../shared/app_prefs.dart';
import '../shared/number_format.dart';
import '../shared/region_snapshot_providers.dart';
import '../tools/tool_registry.dart';
import 'item_codex.dart';
import 'item_detail_drops.dart';
import 'item_detail_sections.dart';
import 'item_detail_widgets.dart';
import 'item_format.dart';
import 'item_refs.dart';
import 'item_usage.dart';
import 'items_filter_panel.dart' show itemKindLabel;
import 'items_providers.dart';
import 'owned_count_editor.dart';

/// Port of `src/pages/items/[itemId].vue`, laid out after the redesign
/// board `PcItemDetail`: a header bar with the icon, tier / kind chips and
/// the inline owned-count stepper; what the item is, how it is made and what
/// takes it on the left, where it comes from on the right (stacked on
/// phones).
///
/// Opens any item of the region's item table. What the region's own data
/// says is there at once; the data packs (events, shops), the operators'
/// needs and the measured drops fill in their own cards as they arrive, and
/// a failure stays in the card that needs it.
class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({
    required this.itemId,
    super.key,
  });

  static const routeName = 'item-detail';

  final String itemId;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  final _savingItemIds = ValueNotifier<Set<String>>(const {});

  /// The count set here, until the depot is read again.
  int? _count;

  /// The last item that had measured drops. Its section then stays when the
  /// server is switched to one without any, or there were no way back.
  String? _measuredItemId;

  String get _itemId => widget.itemId.trim();

  @override
  void initState() {
    super.initState();
    ref.listenManual(itemDepotProvider, (_, next) {
      if (!next.isLoading && next.hasValue && _savingItemIds.value.isEmpty) {
        _count = null;
      }
    });
  }

  @override
  void didUpdateWidget(ItemDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      _count = null;
    }
  }

  @override
  void dispose() {
    _savingItemIds.dispose();
    super.dispose();
  }

  /// Same rules as the list (`updateOwnedCount`): optimistic write,
  /// per-item saving lock, rollback and error toast on failure.
  Future<void> _updateOwnedCount(ItemEntry item, int nextValue) async {
    final itemId = item.itemId;
    final normalized = nextValue < 0 ? 0 : nextValue;
    final previous = _count ?? item.ownedCount;
    if (normalized == previous || _savingItemIds.value.isNotEmpty) {
      return;
    }

    bool current() => _itemId == itemId;

    setState(() => _count = normalized);
    _savingItemIds.value = {itemId};
    try {
      final saved = await ref
          .read(userDataServiceProvider)
          .saveUserItemCount(itemId, normalized);
      if (mounted && current()) {
        setState(() => _count = saved);
        ref.invalidate(itemDepotOfProvider);
        ref.invalidate(planShortageOfProvider);
      }
    } catch (error) {
      if (mounted && current()) {
        setState(() => _count = previous);
        showNexusMessage(context, '$error', type: NexusMessageType.error);
      }
    } finally {
      if (mounted) {
        _savingItemIds.value = const {};
      }
    }
  }

  /// `router.push('/items')`: return to the list (pop when it is underneath).
  void _backToList() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/items');
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final codexState = ref.watch(itemCodexProvider);
    final codex = codexState.valueOrNull;
    final item = codex?.byId[_itemId];
    // An id the region does not know may be one of a region ahead.
    final ahead =
        codex != null && item == null ? ref.watch(itemsAheadProvider) : null;

    final List<Widget> body;
    if (codex != null && item != null) {
      body = _buildDetail(i18n, codex, item, compact);
    } else if (codexState.isLoading || (ahead?.isLoading ?? false)) {
      body = [
        Semantics(
          label: i18n.t('itemsPage.states.loading'),
          child: const _DetailLoading(),
        ),
      ];
    } else if (codexState.hasError) {
      body = [
        RdStatePanel(
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          title: i18n.t('itemsDetail.states.error'),
          message: failureText(i18n, codexState.error!),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: () => ref.invalidate(regionSnapshotOfProvider),
          ),
        ),
      ];
    } else if (ahead != null && ahead.hasError) {
      body = [
        ToolFailureView(
          i18n: i18n,
          error: ahead.error!,
          layout: RdStateLayout.left,
          onRetry: () => retryItemsAhead(ref),
        ),
      ];
    } else {
      body = [
        RdStatePanel(
          kind: RdStateKind.empty,
          layout: RdStateLayout.left,
          title: i18n.t('itemsDetail.states.notFound'),
          message: i18n.t('itemsDetail.states.notFoundDescription'),
          action: RdButton(
            label: i18n.t('itemsDetail.states.backToList'),
            variant: RdButtonVariant.primary,
            height: compact ? 48 : 44,
            onPressed: _backToList,
          ),
        ),
      ];
    }

    final title = item?.name ?? i18n.t('itemsDetail.topBar.title');
    final backTooltip = i18n.t('rd.items.backToList');
    final chips = item == null ? const <Widget>[] : _chipsFor(i18n, item);
    final actions = item == null ? const <Widget>[] : _actionsFor(i18n, item);
    final owned = ref
        .watch(itemDepotProvider)
        .valueOrNull
        ?.where((entry) => entry.itemId == item?.itemId)
        .firstOrNull;
    final stepper = owned == null
        ? null
        : OwnedCountStepper(
            key: ValueKey('owned-${owned.itemId}'),
            item: owned.copyWith(ownedCount: _count ?? owned.ownedCount),
            savingItemIds: _savingItemIds,
            height: compact ? 44 : 40,
            fieldWidth: compact ? 96 : 72,
            onCommit: (value) => _updateOwnedCount(owned, value),
          );

    return Material(
      color: RdColors.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (compact)
            _CompactDetailBar(
              title: title,
              backTooltip: backTooltip,
              onBack: _backToList,
              item: item,
            )
          else
            _WideDetailHeader(
              title: title,
              backTooltip: backTooltip,
              onBack: _backToList,
              item: item,
              chips: chips,
              actions: actions,
              ownedLabel: i18n.t('rd.items.ownedLabel'),
              stepper: stepper,
            ),
          Expanded(
            child: ListView(
              // Another item, another page: from the top.
              key: ValueKey('item-page-$_itemId'),
              padding: compact
                  ? const EdgeInsets.fromLTRB(16, 16, 16, 24)
                  : const EdgeInsets.fromLTRB(32, 24, 32, 32),
              children: [
                if (compact && item != null) ...[
                  _CompactSummaryCard(
                    title: title,
                    chips: chips,
                    actions: actions,
                    ownedLabel: i18n.t('rd.items.ownedLabel'),
                    stepper: stepper,
                  ),
                  const SizedBox(height: 14),
                ],
                ...body,
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _chipsFor(NexusI18n i18n, ItemEntry item) {
    final kind = itemKindOf(item);
    final tier = itemShownTierOf(item, kind);
    final unreleased = item.unreleasedSource;
    return [
      if (tier > 0) _HeaderChip('T$tier'),
      _HeaderChip(itemKindLabel(i18n, kind)),
      if (unreleased != null)
        UnreleasedBadge(label: unreleasedLabel(i18n, unreleased)),
    ];
  }

  /// What the plan lacks and the way to the farming page.
  List<Widget> _actionsFor(NexusI18n i18n, ItemEntry item) {
    final shortage =
        ref.watch(planShortageProvider(PlanShortageMode.planned)).valueOrNull;
    final short = shortage?.shortOf(item.itemId) ?? 0;
    final need = shortage?.entries[item.itemId]?.need;
    final farmable = ref
            .watch(nexusToolsProvider)
            .any((tool) => tool.id == farmTool.id && tool.available) &&
        _isFarmMaterial(item);
    final count = formatWholeNumber(short);
    return [
      if (short > 0)
        _ShortButton(
          label: i18n.t('rd.items.short', {'count': count}),
          hint: i18n.t('rd.items.shortHint', {'count': count}),
          onPressed: () => unawaited(
            showFarmSourcesSheet(
              context,
              itemId: item.itemId,
              need: need?.ceil(),
              itemLink: false,
            ),
          ),
        ),
      if (farmable)
        RdButton(
          key: const Key('item-farm'),
          label: i18n.t('rd.items.farmThis'),
          icon: farmTool.icon,
          variant: RdButtonVariant.tonal,
          height: 36,
          onPressed: () => unawaited(context.push(farmItemPath(item.itemId))),
        ),
    ];
  }

  /// Whether the farming page lists [item].
  bool _isFarmMaterial(ItemEntry item) =>
      _isDepotItem(item) &&
      (ref
              .watch(farmDataProvider)
              .valueOrNull
              ?.table
              .materials
              .any((material) => material.item.itemId == item.itemId) ??
          false);

  List<Widget> _buildDetail(
    NexusI18n i18n,
    ItemCodex codex,
    ItemEntry item,
    bool compact,
  ) {
    final left = _aboutSections(i18n, codex, item);
    final right = _sourceSections(i18n, codex, item);
    final gap = compact ? 14.0 : 20.0;
    Widget stack(List<Widget> children) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, child) in children.indexed) ...[
              if (index > 0) SizedBox(height: gap),
              child,
            ],
          ],
        );
    return [
      // The item id is a development aid (`import.meta.env.DEV`).
      if (kDebugMode) ...[
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: item.itemId,
                style: RdText.mono(fontSize: 12, color: RdColors.text3),
              ),
              TextSpan(text: ' · ${i18n.t('rd.items.devOnly')}'),
            ],
          ),
          style: const TextStyle(fontSize: 12, color: RdColors.text3),
        ),
        const SizedBox(height: 12),
      ],
      LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 860;
          if (!wide || left.isEmpty || right.isEmpty) {
            return Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints:
                    BoxConstraints(maxWidth: wide ? 860 : double.infinity),
                child: stack([...left, ...right]),
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: stack(left)),
              SizedBox(width: gap),
              Expanded(child: stack(right)),
            ],
          );
        },
      ),
    ];
  }

  /// What the item is, holds, is made of and is for.
  List<Widget> _aboutSections(
    NexusI18n i18n,
    ItemCodex codex,
    ItemEntry item,
  ) {
    final itemId = item.itemId;
    final kind = itemKindOf(item);
    final ahead = codex.isAhead(itemId);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    bool shown(ItemEntry? other) =>
        includeUnreleased || other?.unreleasedSource == null;

    final extrasState = ref.watch(itemExtrasProvider);
    final extras = extrasState.valueOrNull;
    final contents = extras?.packs[itemId];
    final furniture = extras?.furniture[itemId];
    final choices = extras?.choicesOf(itemId) ?? const <String>[];
    final recipes = ref.watch(itemRecipesProvider);
    final making = recipes?.making(itemId) ?? const <ItemRecipe>[];
    final using = [
      for (final recipe in recipes?.using(itemId) ?? const <ItemRecipe>[])
        if (shown(codex.byId[recipe.itemId])) recipe,
    ];
    final versions = [
      for (final version in codex.otherVersionsOf(itemId))
        if (shown(version)) version.itemId,
    ];
    return [
      if (ahead)
        RdNotice(
          key: const Key('item-ahead'),
          text: i18n.t('rd.items.ahead.page'),
        ),
      if (!ItemDescriptionSection.isEmptyFor(item, extras))
        ItemDescriptionSection(codex: codex, item: item),
      if (contents != null &&
          (contents.items.isNotEmpty || contents.otherCount > 0))
        ItemRefsSection(
          key: const Key('item-contents'),
          title: i18n.t('rd.items.section.contents'),
          codex: codex,
          refs: [
            for (final entry in contents.items)
              ItemRef(
                entry.itemId,
                amount: '×${formatWholeNumber(entry.count)}',
              ),
          ],
          footer: contents.otherCount == 0
              ? null
              : itemOtherRewards(i18n, contents.otherCount),
        ),
      if (choices.isNotEmpty)
        ItemRefsSection(
          key: const Key('item-choices'),
          title: i18n.t('rd.items.section.choices'),
          codex: codex,
          refs: [for (final id in choices) ItemRef(id)],
        ),
      if (furniture != null && furniture.isNotEmpty)
        ItemFurnitureSection(pieces: furniture),
      if (!ahead &&
          extrasState.hasError &&
          !extrasState.isLoading &&
          _kindsWithContents.contains(kind))
        _extrasFailure(
          i18n,
          i18n.t('rd.items.section.contents'),
          extrasState.error!,
        ),
      if (!ahead && making.isNotEmpty)
        ItemRecipeSection(codex: codex, recipes: making),
      if (!ahead && _hasUses(codex, item, using))
        ItemUsesSection(codex: codex, item: item, recipes: using),
      if (versions.isNotEmpty)
        ItemRefsSection(
          key: const Key('item-versions'),
          title: i18n.t('rd.items.section.versions'),
          codex: codex,
          refs: itemRefs(
            versions,
            codex: codex,
            factsOf: _factsOf(i18n, codex, extras),
            versionOf: item,
          ),
        ),
    ];
  }

  ItemFacts _factsOf(NexusI18n i18n, ItemCodex codex, ItemExtras? extras) =>
      itemFactsOf(
        i18n: i18n,
        codex: codex,
        events: ref.watch(itemEventIndexProvider),
        extras: extras,
      );

  /// The card is there while the operators are counted, but only for the
  /// items they can need: a furniture set would flash an empty one.
  bool _hasUses(ItemCodex codex, ItemEntry item, List<ItemRecipe> using) {
    if (using.isNotEmpty) {
      return true;
    }
    if (!_isDepotItem(item) &&
        !const {ItemKind.currency, ItemKind.operatorToken, ItemKind.token}
            .contains(itemKindOf(item))) {
      return false;
    }
    final uses = ref.watch(itemUsesProvider);
    if (uses.valueOrNull == null) {
      return codex.operators.isNotEmpty;
    }
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    return uses.value!.of(item.itemId).any((use) {
      final operator = codex.operators[use.operatorId];
      return operator != null &&
          (includeUnreleased || operator.unreleasedSource == null);
    });
  }

  /// Where the item comes from.
  List<Widget> _sourceSections(
    NexusI18n i18n,
    ItemCodex codex,
    ItemEntry item,
  ) {
    final itemId = item.itemId;
    if (codex.isAhead(itemId)) {
      // The stages, shops and drop rates here are the region's own.
      return const [];
    }
    final kind = itemKindOf(item);
    final extrasState = ref.watch(itemExtrasProvider);
    final extras = extrasState.valueOrNull;
    final offers = extras?.shops[itemId] ?? const [];
    final vouchers = extras?.vouchers[itemId] ?? const [];
    final packs = extras?.packsWith(itemId) ?? const [];
    final eventsState = ref.watch(eventsDataProvider);
    final events = ref.watch(itemEventIndexProvider).eventsOf(itemId);
    final sources = codex.stageSourcesOf(item);
    final material = _isDepotItem(item);
    final factsOf = _factsOf(i18n, codex, extras);
    return [
      if (events.isNotEmpty)
        ItemEventsSection(events: events)
      else if (kind == ItemKind.event &&
          eventsState.hasError &&
          !eventsState.isLoading)
        ItemSectionCard(
          title: i18n.t('rd.items.section.events'),
          children: [
            ToolFailureView(
              i18n: i18n,
              error: eventsState.error!,
              layout: RdStateLayout.left,
              onRetry: () => ref.invalidate(eventsDataOfProvider),
            ),
          ],
        ),
      if (extras != null && offers.isNotEmpty)
        ItemShopsSection(extras: extras, offers: offers)
      else if (material && extrasState.hasError && !extrasState.isLoading)
        _extrasFailure(
          i18n,
          i18n.t('rd.items.section.shops'),
          extrasState.error!,
        ),
      if (material || _isMeasured(item, sources)) ItemPenguinSection(itemId),
      if (sources.isNotEmpty) ItemDropStagesSection(sources: sources),
      if (vouchers.isNotEmpty)
        ItemRefsSection(
          key: const Key('item-vouchers'),
          title: i18n.t('rd.items.section.vouchers'),
          codex: codex,
          refs: itemRefs(vouchers, codex: codex, factsOf: factsOf),
          initial: 4,
        ),
      if (packs.isNotEmpty)
        ItemRefsSection(
          key: const Key('item-packs'),
          title: i18n.t('rd.items.section.inPacks'),
          codex: codex,
          refs: itemRefs(packs, codex: codex, factsOf: factsOf),
          initial: 4,
        ),
    ];
  }

  /// Whether Penguin Statistics has numbers for an item that is no material:
  /// a few supply boxes and base goods. Asked only for what stages drop, so
  /// that other pages load no drop table.
  bool _isMeasured(ItemEntry item, List<ItemStageSource> sources) {
    if (sources.isEmpty && !_measuredTypes.contains(item.itemType)) {
      return false;
    }
    final table = ref.watch(farmDataProvider).valueOrNull?.table;
    if (table?.material(item.itemId)?.stages.isNotEmpty ?? false) {
      _measuredItemId = item.itemId;
    }
    return _measuredItemId == item.itemId;
  }

  Widget _extrasFailure(NexusI18n i18n, String title, Object error) =>
      ItemSectionCard(
        title: title,
        children: [
          ToolFailureView(
            i18n: i18n,
            error: error,
            layout: RdStateLayout.left,
            onRetry: () => ref.invalidate(itemExtrasOfProvider),
          ),
        ],
      );
}

/// The items `ItemService` lists for the depot.
bool _isDepotItem(ItemEntry item) =>
    item.itemType == 'GOLD' ||
    (item.classifyType == 'MATERIAL' &&
        !const {ItemKind.operatorToken, ItemKind.voucher}
            .contains(itemKindOf(item)));

/// Item types with measured drops outside the depot.
const _measuredTypes = {'MATERIAL', 'VOUCHER_MGACHA', 'AP_SUPPLY'};

/// Items whose main content is in the extras pack.
const _kindsWithContents = {
  ItemKind.pack,
  ItemKind.furniture,
  ItemKind.voucher,
};

/// Tier / kind chip of the detail header.
class _HeaderChip extends StatelessWidget {
  const _HeaderChip(this.label);

  final String label;

  static final _tierLabel = RegExp(r'^T\d+$');

  @override
  Widget build(BuildContext context) {
    return Container(
      // Grows with the text size and with a label on two lines.
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: _tierLabel.hasMatch(label)
                  ? RdText.mono(fontSize: 12, color: RdColors.text2)
                  : const TextStyle(fontSize: 12, color: RdColors.text2),
            ),
          ),
        ],
      ),
    );
  }
}

/// How many the plan lacks; opens where the item comes from.
class _ShortButton extends StatelessWidget {
  const _ShortButton({
    required this.label,
    required this.hint,
    required this.onPressed,
  });

  final String label;
  final String hint;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.control);
    return Tooltip(
      message: hint,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: hint,
        excludeSemantics: true,
        child: Material(
          key: const Key('item-short'),
          color: RdColors.warningFill,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onPressed,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.shopping_basket_outlined,
                    size: 16,
                    color: RdColors.warningText,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: RdColors.warningText,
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

/// PC header bar (`PcItemDetail`): back, icon, name with chips, and the
/// owned-count stepper.
class _WideDetailHeader extends StatelessWidget {
  const _WideDetailHeader({
    required this.title,
    required this.backTooltip,
    required this.onBack,
    required this.item,
    required this.chips,
    required this.actions,
    required this.ownedLabel,
    required this.stepper,
  });

  final String title;
  final String backTooltip;
  final VoidCallback onBack;
  final ItemEntry? item;
  final List<Widget> chips;
  final List<Widget> actions;
  final String ownedLabel;
  final Widget? stepper;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    final stepper = this.stepper;
    return Container(
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: Row(
        children: [
          RdIconButton(
            icon: Icons.chevron_left,
            tooltip: backTooltip,
            size: 40,
            onPressed: onBack,
          ),
          const SizedBox(width: 16),
          if (item != null) ...[
            ExcludeSemantics(
              child: ItemIcon(
                itemId: item.itemId,
                iconId: item.iconId,
                name: item.name,
                size: 56,
              ),
            ),
            const SizedBox(width: 16),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.pageTitle,
                  ),
                ),
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, children: chips),
                ],
              ],
            ),
          ),
          for (final action in actions) ...[
            const SizedBox(width: 10),
            action,
          ],
          if (stepper != null) ...[
            const SizedBox(width: 20),
            Text(
              ownedLabel,
              style: const TextStyle(fontSize: 13, color: RdColors.text3),
            ),
            const SizedBox(width: 12),
            stepper,
          ],
        ],
      ),
    );
  }
}

/// Phone app bar of the detail page: back, small icon and the name.
class _CompactDetailBar extends StatelessWidget {
  const _CompactDetailBar({
    required this.title,
    required this.backTooltip,
    required this.onBack,
    required this.item,
  });

  final String title;
  final String backTooltip;
  final VoidCallback onBack;
  final ItemEntry? item;

  @override
  Widget build(BuildContext context) {
    final item = this.item;
    return Container(
      decoration: const BoxDecoration(
        color: RdColors.surface1,
        border: Border(bottom: BorderSide(color: RdColors.hairline)),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.only(left: 6, right: 16),
            child: Row(
              children: [
                RdIconButton(
                  icon: Icons.chevron_left,
                  tooltip: backTooltip,
                  filled: false,
                  onPressed: onBack,
                ),
                const SizedBox(width: 6),
                if (item != null) ...[
                  ExcludeSemantics(
                    child: ItemIcon(
                      itemId: item.itemId,
                      iconId: item.iconId,
                      name: item.name,
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.mobileTitle,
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

/// Phone summary card: tier / kind chips, what the plan lacks, the way to
/// the farming page and the owned-count stepper.
class _CompactSummaryCard extends StatelessWidget {
  const _CompactSummaryCard({
    required this.title,
    required this.chips,
    required this.actions,
    required this.ownedLabel,
    required this.stepper,
  });

  /// The full name: the bar above cuts a long one.
  final String title;
  final List<Widget> chips;
  final List<Widget> actions;
  final String ownedLabel;
  final Widget? stepper;

  @override
  Widget build(BuildContext context) {
    final stepper = this.stepper;
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title.length > 16) ...[
            Text(title, style: RdText.sectionTitle),
            const SizedBox(height: 10),
          ],
          Wrap(spacing: 6, runSpacing: 6, children: chips),
          if (stepper != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    ownedLabel,
                    style: const TextStyle(fontSize: 13, color: RdColors.text3),
                  ),
                ),
                stepper,
              ],
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

/// Placeholder of the body until the item is resolved (local data, usually
/// a single frame).
class _DetailLoading extends StatelessWidget {
  const _DetailLoading();

  @override
  Widget build(BuildContext context) {
    return const RdPulse(
      child: RdCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RdSkeleton(height: 16, widthFactor: 0.3, color: RdColors.white8),
            SizedBox(height: 14),
            RdSkeleton(height: 12, widthFactor: 0.9, color: RdColors.white5),
            SizedBox(height: 8),
            RdSkeleton(height: 12, widthFactor: 0.7, color: RdColors.white5),
          ],
        ),
      ),
    );
  }
}
