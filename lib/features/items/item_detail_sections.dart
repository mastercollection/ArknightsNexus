import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/item.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/item_extras.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../events/events_providers.dart';
import '../events/events_tool.dart';
import '../events/events_widgets.dart';
import '../farm/farm_format.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/app_prefs.dart';
import '../tools/tool_registry.dart';
import 'item_codex.dart';
import 'item_detail_widgets.dart';
import 'item_format.dart';
import 'item_refs.dart';
import 'item_usage.dart';
import 'items_providers.dart';

/// The game's texts about an item, what it restores or gives, and the
/// operator it is for.
class ItemDescriptionSection extends ConsumerWidget {
  const ItemDescriptionSection({
    required this.codex,
    required this.item,
    super.key,
  });

  final ItemCodex codex;
  final ItemEntry item;

  /// Whether there is anything to say.
  static bool isEmptyFor(ItemEntry item, ItemExtras? extras) =>
      item.description.trim().isEmpty &&
      item.usage.trim().isEmpty &&
      item.obtainApproach.trim().isEmpty &&
      item.expValue <= 0 &&
      extras?.sanity[item.itemId] == null &&
      _operatorOf(item, extras) == null;

  static String? _operatorOf(ItemEntry item, ItemExtras? extras) =>
      operatorIdOfToken(item.itemId) ?? extras?.operators[item.itemId];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final extras = ref.watch(itemExtrasProvider).valueOrNull;
    final sanity = extras?.sanity[item.itemId];
    final validDays = extras?.validDays[item.itemId];
    final operatorId = _operatorOf(item, extras);
    final operator = codex.operators[operatorId];
    final description = item.description.trim();
    final usage = item.usage.trim();
    final obtain = item.obtainApproach.trim();

    Widget text(String value) => Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            height: 20 / 13,
            color: RdColors.text,
          ),
        );
    final rows = [
      if (usage.isNotEmpty)
        ItemFactRow(
          label: i18n.t('itemsDetail.sections.usage'),
          child: text(usage),
        ),
      if (obtain.isNotEmpty)
        ItemFactRow(
          label: i18n.t('itemsDetail.labels.obtainApproach'),
          child: text(obtain),
        ),
      if (item.expValue > 0)
        ItemFactRow(
          label: i18n.t('rd.items.label.exp'),
          child: text(formatFarmCount(item.expValue)),
        ),
      if (sanity != null)
        ItemFactRow(
          label: i18n.t('rd.items.label.sanity'),
          child: text(
            i18n.t(
              sanity.expires
                  ? 'rd.items.label.sanityExpires'
                  : 'rd.items.label.sanityValue',
              {'count': sanity.sanity},
            ),
          ),
        ),
      if (validDays != null)
        ItemFactRow(
          label: i18n.t('rd.items.label.valid'),
          child: text(
            i18n.t('rd.items.label.validDays', {'count': validDays}),
          ),
        ),
    ];
    return ItemSectionCard(
      title: i18n.t('itemsDetail.sections.description'),
      children: [
        if (description.isNotEmpty)
          Text(
            description,
            style: const TextStyle(
              fontSize: 14,
              height: 22 / 14,
              color: RdColors.text2,
            ),
          ),
        if (description.isNotEmpty && rows.isNotEmpty)
          const SizedBox(
            height: 1,
            child: ColoredBox(color: RdColors.hairline),
          ),
        if (rows.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, row) in rows.indexed) ...[
                if (index > 0) const SizedBox(height: 8),
                row,
              ],
            ],
          ),
        if (operator != null && operatorId != null)
          _OperatorRow(
            i18n: i18n,
            operatorId: operatorId,
            operator: operator,
            subtitle: i18n.t('rd.items.label.operator'),
          ),
      ],
    );
  }
}

class _OperatorRow extends StatelessWidget {
  const _OperatorRow({
    required this.i18n,
    required this.operatorId,
    required this.operator,
    required this.subtitle,
    this.trailing,
  });

  final NexusI18n i18n;
  final String operatorId;
  final ItemOperatorInfo operator;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final unreleased = operator.unreleasedSource;
    return ItemLinkRow(
      key: ValueKey('item-operator-$operatorId'),
      leading: RdPortrait(
        charId: operatorId,
        name: operator.name,
        size: 40,
        radius: RdRadii.chip,
      ),
      title: operator.name,
      badge: unreleased == null
          ? null
          : UnreleasedBadge(
              label: unreleasedLabel(i18n, unreleased),
              small: true,
            ),
      subtitle: subtitle,
      trailing: trailing,
      openLabel: i18n.t('rd.items.openOperator', {'name': operator.name}),
      onOpen: () => context.push(
        '/operators/${Uri.encodeComponent(operatorId)}',
      ),
    );
  }
}

/// The events an item is the currency of, with their dates.
class ItemEventsSection extends ConsumerWidget {
  const ItemEventsSection({required this.events, super.key});

  final List<EventEntry> events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final clock = ref.watch(eventsClockProvider);
    final linked = ref
        .watch(nexusToolsProvider)
        .any((tool) => tool.id == eventsTool.id && tool.available);
    return ItemSectionCard(
      title: i18n.t('rd.items.section.events'),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, event) in events.indexed) ...[
              if (index > 0) const SizedBox(height: 8),
              ItemLinkRow(
                key: ValueKey('item-event-${event.id}'),
                title: event.name,
                subtitle: formatEventDates(i18n, event),
                trailing: eventStatusChip(event, i18n, clock),
                onOpen: linked ? () => context.push(eventPath(event.id)) : null,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The certificate shops that sell an item. The certificates themselves are
/// items with the shop's name, but the tables do not link the two.
class ItemShopsSection extends ConsumerWidget {
  const ItemShopsSection({
    required this.extras,
    required this.offers,
    super.key,
  });

  final ItemExtras extras;
  final List<ItemShopOffer> offers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final now = EventService.epochSecondsOf(ref.watch(eventsClockProvider)());
    return ItemSectionCard(
      title: i18n.t('rd.items.section.shops'),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final offer in offers)
              RdPill(
                label: offer.isOpenAt(now)
                    ? extras.shopName(offer.shopId)
                    : '${extras.shopName(offer.shopId)} · ${i18n.t(
                        'rd.items.shopFrom',
                        {'date': formatEventDate(offer.startTime)},
                      )}',
                color: offer.isOpenAt(now)
                    ? RdColors.surface3
                    : RdColors.warningFill,
                textColor:
                    offer.isOpenAt(now) ? RdColors.text : RdColors.warningText,
                fontSize: 13,
              ),
          ],
        ),
      ],
    );
  }
}

/// Items by id under a title: what a voucher can become, the packs that hold
/// an item, its other versions.
class ItemRefsSection extends ConsumerWidget {
  const ItemRefsSection({
    required this.title,
    required this.codex,
    required this.refs,
    this.footer,
    this.initial = 6,
    super.key,
  });

  final String title;
  final ItemCodex codex;
  final List<ItemRef> refs;

  /// A line under the rows.
  final String? footer;
  final int initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final footer = this.footer;
    return ItemSectionCard(
      title: title,
      children: [
        if (refs.isNotEmpty)
          ItemMoreList(
            i18n: i18n,
            count: refs.length,
            initial: initial,
            minTileWidth: 260,
            builder: (context, index) {
              final ref = refs[index];
              return ItemLinkRow.item(
                i18n: i18n,
                itemId: ref.itemId,
                item: codex.byId[ref.itemId],
                subtitle: ref.note,
                amount: ref.count > 1
                    ? i18n.t('rd.items.sameItems', {'count': ref.count})
                    : ref.amount,
                onOpen: (itemId) => pushItem(context, itemId),
              );
            },
          ),
        if (footer != null)
          Text(
            footer,
            style: const TextStyle(fontSize: 13, color: RdColors.text2),
          ),
      ],
    );
  }
}

/// Opens the page of [itemId] over the current one.
void pushItem(BuildContext context, String itemId) =>
    context.push('/items/${Uri.encodeComponent(itemId)}');

/// The pieces of a furniture set. They are no items, so there is nothing to
/// open.
class ItemFurnitureSection extends ConsumerWidget {
  const ItemFurnitureSection({required this.pieces, super.key});

  final List<FurniturePiece> pieces;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return ItemSectionCard(
      title: i18n.t('rd.items.section.furniture', {'count': pieces.length}),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final piece in pieces)
              RdPill(
                label: piece.count > 1
                    ? '${piece.name} ×${piece.count}'
                    : piece.name,
                textColor: RdColors.text,
                fontSize: 13,
              ),
          ],
        ),
      ],
    );
  }
}

/// Every way to make an item in the base: the room and its level, what goes
/// in, what comes out, and the by-products of the workshop.
class ItemRecipeSection extends ConsumerWidget {
  const ItemRecipeSection({
    required this.codex,
    required this.recipes,
    super.key,
  });

  final ItemCodex codex;
  final List<ItemRecipe> recipes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return ItemSectionCard(
      title: i18n.t('itemsDetail.sections.buildingRecipes'),
      children: [
        for (final (index, recipe) in recipes.indexed) ...[
          if (index > 0)
            const SizedBox(
              height: 1,
              child: ColoredBox(color: RdColors.hairline),
            ),
          _RecipeBlock(i18n: i18n, codex: codex, recipe: recipe),
        ],
      ],
    );
  }
}

class _RecipeBlock extends StatelessWidget {
  const _RecipeBlock({
    required this.i18n,
    required this.codex,
    required this.recipe,
  });

  final NexusI18n i18n;
  final ItemCodex codex;
  final ItemRecipe recipe;

  @override
  Widget build(BuildContext context) {
    final room = itemRoomName(i18n, codex, recipe.roomId);
    final costs = [
      for (final cost in recipe.costs) (cost.id, cost.count),
      if (recipe.lmdCost > 0) (lmdItemId, recipe.lmdCost.toDouble()),
    ];
    return Column(
      key: ValueKey('item-recipe-${recipe.formulaId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RdPill(
              label: recipe.roomLevel > 0
                  ? i18n.t(
                      'rd.items.recipe.room',
                      {'room': room, 'level': recipe.roomLevel},
                    )
                  : room,
              color: RdColors.accentSoft,
              textColor: RdColors.accentHover,
            ),
            Text(
              i18n.t('rd.items.recipe.output', {'count': recipe.count}),
              style: const TextStyle(fontSize: 13, color: RdColors.text2),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (costs.isEmpty)
          Text(i18n.t('rd.items.recipe.free'), style: itemCaptionStyle),
        for (final (index, (itemId, count)) in costs.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          ItemLinkRow.item(
            i18n: i18n,
            itemId: itemId,
            item: codex.byId[itemId],
            amount: '×${_count(count)}',
            onOpen: (itemId) => pushItem(context, itemId),
          ),
        ],
        if (recipe.byproducts.isNotEmpty) ...[
          const SizedBox(height: 14),
          ItemSubheading(
            i18n.t(
              'rd.items.recipe.byproduct',
              {'rate': formatChance(recipe.byproductRate)},
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final byproduct in recipe.byproducts)
                _ByproductChip(
                  i18n: i18n,
                  item: codex.byId[byproduct.itemId],
                  byproduct: byproduct,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            i18n.t('rd.items.recipe.byproductNote'),
            style: itemCaptionStyle,
          ),
        ],
      ],
    );
  }
}

String _count(num value) =>
    value == value.roundToDouble() ? formatFarmCount(value) : '$value';

/// The game's name of a base room; the app's own while the region has none.
String itemRoomName(NexusI18n i18n, ItemCodex codex, String roomId) {
  final name = codex.roomNames[roomId];
  return name == null || name.isEmpty
      ? i18n.t('rd.items.room.${roomId.toLowerCase()}')
      : name;
}

class _ByproductChip extends StatelessWidget {
  const _ByproductChip({
    required this.i18n,
    required this.item,
    required this.byproduct,
  });

  final NexusI18n i18n;
  final ItemEntry? item;
  final ItemByproduct byproduct;

  @override
  Widget build(BuildContext context) {
    final name = item?.name ?? byproduct.itemId;
    final amount = byproduct.count > 1 ? ' ×${byproduct.count}' : '';
    return Semantics(
      link: item != null,
      label: i18n.t('rd.items.openItem', {'name': name}),
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.chip),
        onTap: item == null ? null : () => pushItem(context, byproduct.itemId),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
          decoration: BoxDecoration(
            color: RdColors.surface3,
            borderRadius: BorderRadius.circular(RdRadii.chip),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: ItemIcon(
                  itemId: byproduct.itemId,
                  iconId: item?.iconId,
                  name: name,
                  size: 28,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$name$amount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: RdColors.text),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                formatChance(byproduct.share),
                style: RdText.mono(fontSize: 12, color: RdColors.text3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The recipes and the operators that take an item. Null-sized while it is
/// known that nothing does.
class ItemUsesSection extends ConsumerWidget {
  const ItemUsesSection({
    required this.codex,
    required this.item,
    required this.recipes,
    super.key,
  });

  final ItemCodex codex;
  final ItemEntry item;

  /// The recipes that take the item.
  final List<ItemRecipe> recipes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final uses = ref.watch(itemUsesProvider);
    final operators = [
      for (final use
          in uses.valueOrNull?.of(item.itemId) ?? const <ItemOperatorUse>[])
        if (codex.operators[use.operatorId] case final info?)
          if (includeUnreleased || info.unreleasedSource == null) (use, info),
    ];
    return ItemSectionCard(
      title: i18n.t('rd.items.section.usedFor'),
      children: [
        if (recipes.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ItemSubheading(i18n.t('rd.items.uses.formulas')),
              const SizedBox(height: 8),
              ItemMoreList(
                i18n: i18n,
                count: recipes.length,
                minTileWidth: 260,
                initial: 4,
                builder: (context, index) {
                  final recipe = recipes[index];
                  return ItemLinkRow.item(
                    key: ValueKey('item-use-${recipe.formulaId}'),
                    i18n: i18n,
                    itemId: recipe.itemId,
                    item: codex.byId[recipe.itemId],
                    subtitle: '${itemRoomName(i18n, codex, recipe.roomId)} · '
                        '${i18n.t('rd.items.uses.perCraft', {
                          'output': recipe.count,
                          'count': _count(recipe.usesOf(item.itemId)),
                        })}',
                    onOpen: (itemId) => pushItem(context, itemId),
                  );
                },
              ),
            ],
          ),
        if (uses.isLoading && uses.valueOrNull == null)
          Semantics(
            label: i18n.t('rd.items.uses.counting'),
            child: const ItemSkeletonRows(),
          )
        else if (uses.hasError && uses.valueOrNull == null)
          ToolFailureView(
            i18n: i18n,
            error: uses.error!,
            layout: RdStateLayout.inline,
            onRetry: () => ref.invalidate(itemUsesOfProvider),
          )
        else if (operators.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ItemSubheading(
                i18n.t(
                  operators.length == 1
                      ? 'rd.items.uses.operatorsOne'
                      : 'rd.items.uses.operators',
                  {'count': operators.length},
                ),
              ),
              const SizedBox(height: 4),
              Text(i18n.t('rd.items.uses.note'), style: itemCaptionStyle),
              const SizedBox(height: 8),
              ItemMoreList(
                i18n: i18n,
                count: operators.length,
                // The parts of an LMD bill are too long for two columns.
                minTileWidth: item.itemId == lmdItemId ? 400 : 260,
                builder: (context, index) {
                  final (use, info) = operators[index];
                  return _OperatorRow(
                    i18n: i18n,
                    operatorId: use.operatorId,
                    operator: info,
                    subtitle: _breakdown(i18n, use),
                    trailing: Text(
                      '×${formatFarmCount(use.total)}',
                      style: RdText.mono(fontSize: 14),
                    ),
                  );
                },
              ),
            ],
          ),
      ],
    );
  }

  /// "Promotion 4 · Mastery 12".
  String _breakdown(NexusI18n i18n, ItemOperatorUse use) => [
        for (final (part, count) in [
          ('level', use.level),
          ('promotion', use.promotion),
          ('skill', use.skill),
          ('mastery', use.mastery),
          ('module', use.module),
        ])
          if (count > 0)
            i18n.t('rd.items.uses.$part', {'count': formatFarmCount(count)}),
      ].join(' · ');
}
