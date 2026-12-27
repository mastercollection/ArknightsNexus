import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/item.dart';
import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../stages/stage_providers.dart';
import 'farm_format.dart';
import 'farm_providers.dart';

/// Opens the stage page of a stage.
typedef FarmStageOpener = void Function(String stageId);

/// Opens the sources of another item (an ingredient of a recipe).
typedef FarmItemOpener = void Function(String itemId);

const _captionStyle = TextStyle(fontSize: 12, color: RdColors.text3);

/// The game's frequency words the strings know (`farm.occ.<word>`).
const farmFrequencies = {
  'ALWAYS',
  'ALMOST',
  'USUAL',
  'OFTEN',
  'SOMETIMES',
};

/// [rows] as tiles numbered from 1, with the week of a weekly zone under the
/// first of its stages: a weekly stage further down says "open today" too,
/// and its days belong next to it.
List<Widget> farmStageTiles({
  required NexusI18n i18n,
  required Iterable<FarmStageRow> rows,
  required FarmSort sort,
  required FarmStageOpener onOpen,
}) {
  final shownZones = <String>{};
  final tiles = <Widget>[];
  for (final (index, row) in rows.indexed) {
    tiles.add(
      FarmStageTile(
        i18n: i18n,
        row: row,
        rank: index + 1,
        sort: sort,
        onOpen: onOpen,
      ),
    );
    final schedule = row.schedule;
    if (schedule != null && shownZones.add(row.stage.zoneId)) {
      tiles.add(
        Padding(
          key: ValueKey('farm-week-${row.stage.zoneId}'),
          padding: const EdgeInsets.fromLTRB(28, 2, 6, 6),
          child: FarmScheduleStrip(i18n: i18n, schedule: schedule),
        ),
      );
    }
  }
  return tiles;
}

/// One ranked stage. The first line has the rank, the code (the whole row
/// opens the stage), the badges and the number the list is ordered by; the
/// second the stage's cost and zone and the other measured numbers, which
/// move to a third line where the row is too narrow for them.
class FarmStageTile extends ConsumerWidget {
  const FarmStageTile({
    required this.i18n,
    required this.row,
    required this.rank,
    required this.sort,
    required this.onOpen,
    super.key,
  });

  final NexusI18n i18n;
  final FarmStageRow row;

  /// Position in the list, from 1.
  final int rank;

  /// Decides which number is the large one.
  final FarmSort sort;
  final FarmStageOpener onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = row.stage;
    final schedule = row.schedule;
    final sanity = row.sanityPerItem;
    final sanityText = sanity == null ? '—' : formatSanityPerItem(sanity);
    final rateText = formatDropRate(row.dropRate);
    final samples = i18n.t(
      'farm.row.samples',
      {'count': formatFarmCount(row.samples)},
    );
    final bySanity = sort == FarmSort.sanity;
    final String secondary;
    if (bySanity) {
      secondary = '${i18n.t('farm.row.dropRate', {'rate': rateText})} · '
          '$samples';
    } else if (sanity == null) {
      secondary = samples;
    } else {
      secondary = '${i18n.t('farm.row.sanityValue', {'value': sanityText})} · '
          '$samples';
    }
    // The clears of a permanent copy were paid with the copy's cost. While
    // that is not known the event stage's cost is named as such, and a
    // ticket stage's "no cost" would be wrong for the copy.
    final String cost;
    if (row.costUnknown) {
      cost = i18n.t('farm.row.unknownSanity');
    } else if (row.sanityCost <= 0) {
      cost = i18n.t('farm.row.noSanity');
    } else {
      cost = i18n.t(
        row.eventCost ? 'farm.row.apEvent' : 'farm.row.ap',
        {'ap': row.sanityCost},
      );
    }
    final zone = ref.watch(stageZoneNamesProvider).headingOf(stage);
    final where = [
      cost,
      if (zone != null) zone,
    ].join(' · ');

    return Semantics(
      button: true,
      label: i18n.t('farm.openStage', {'code': stage.code}),
      child: InkWell(
        key: ValueKey('farm-stage-${row.penguinStageId}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => onOpen(stage.stageId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '$rank',
                    style: RdText.mono(fontSize: 12, color: RdColors.text3),
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  FarmStageCode(stage.code),
                                  if (row.tough)
                                    RdPill(
                                      label: i18n.t('farm.badge.tough'),
                                      color: RdColors.dangerFill,
                                      textColor: RdColors.dangerText,
                                      fontSize: 11,
                                    ),
                                  if (!row.permanent)
                                    RdPill(
                                      label: i18n.t('farm.badge.limited'),
                                      color: RdColors.warningFill,
                                      textColor: RdColors.warningText,
                                      fontSize: 11,
                                    ),
                                  if (schedule != null)
                                    FarmOpenTodayPill(
                                      i18n: i18n,
                                      schedule: schedule,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            // The number shrinks before it would push the
                            // code out of the row.
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: width / 2),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: bySanity ? sanityText : rateText,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: RdColors.text,
                                        ),
                                      ),
                                      TextSpan(
                                        text: ' ${i18n.t(
                                          bySanity
                                              ? 'farm.row.sanityPerItem'
                                              : 'farm.row.rateUnit',
                                        )}',
                                        style: _captionStyle,
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        // Nothing is cut: the measured numbers stand beside
                        // the cost while both fit, and below it otherwise.
                        // The zone, which the code names already, is left
                        // out where it would not fit whole.
                        if (_captionWidth(context, secondary) +
                                _captionGap +
                                _captionWidth(context, cost) <=
                            width)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _captionWidth(context, where) +
                                              _captionGap +
                                              _captionWidth(
                                                context,
                                                secondary,
                                              ) <=
                                          width
                                      ? where
                                      : cost,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: _captionStyle,
                                ),
                              ),
                              const SizedBox(width: _captionGap),
                              Text(
                                secondary,
                                maxLines: 1,
                                softWrap: false,
                                style: _captionStyle,
                              ),
                            ],
                          )
                        else ...[
                          Text(
                            where,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: _captionStyle,
                          ),
                          const SizedBox(height: 2),
                          Text(secondary, style: _captionStyle),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Space between the cost and zone of a stage and its measured numbers.
const _captionGap = 12.0;

/// The width [text] takes on one line in the caption style, rounded up.
double _captionWidth(BuildContext context, String text) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(_captionStyle),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  // A little air for what a `Text` adds on some devices (bold text).
  return width.ceilToDouble() + 2;
}

/// A stage code drawn as a link.
class FarmStageCode extends StatelessWidget {
  const FarmStageCode(this.code, {super.key});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            code,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: RdColors.accentHover,
            ),
          ),
        ),
        const Icon(Icons.chevron_right, size: 16, color: RdColors.accentHover),
      ],
    );
  }
}

/// "Open today" / "Closed today" of a weekly zone, on the server's game day.
class FarmOpenTodayPill extends StatelessWidget {
  const FarmOpenTodayPill({
    required this.i18n,
    required this.schedule,
    super.key,
  });

  final NexusI18n i18n;
  final FarmSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final open = schedule.openToday;
    return RdPill(
      label: i18n.t(open ? 'farm.badge.openToday' : 'farm.badge.closedToday'),
      color: open ? RdColors.successFill : RdColors.white8,
      textColor: open ? RdColors.success : RdColors.text2,
      fontSize: 11,
    );
  }
}

/// The week of a weekly zone: its open days lit, and a line for a running
/// period in which every day is open.
class FarmScheduleStrip extends StatelessWidget {
  const FarmScheduleStrip({
    required this.i18n,
    required this.schedule,
    super.key,
  });

  final NexusI18n i18n;
  final FarmSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final allDaysUntil = schedule.allDaysUntil;
    final openDays = [
      for (var day = 1; day <= 7; day++)
        if (schedule.days.contains(day)) farmDayLabel(i18n, day),
    ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: i18n.t('farm.schedule.days', {'days': openDays}),
          excludeSemantics: true,
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (var day = 1; day <= 7; day++)
                _DayBox(
                  label: farmDayLabel(i18n, day),
                  open: schedule.days.contains(day),
                ),
            ],
          ),
        ),
        if (allDaysUntil != null) ...[
          const SizedBox(height: 6),
          Text(
            i18n.t(
              'farm.schedule.allDays',
              {'time': formatFarmTime(allDaysUntil)},
            ),
            style: const TextStyle(fontSize: 12, color: RdColors.success),
          ),
        ],
      ],
    );
  }
}

class _DayBox extends StatelessWidget {
  const _DayBox({required this.label, required this.open});

  final String label;
  final bool open;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 30, minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: open ? RdColors.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(
          color: open ? RdColors.accentLine : RdColors.border,
        ),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: open ? FontWeight.w600 : FontWeight.w400,
            color: open ? RdColors.accentText : RdColors.text3,
          ),
        ),
      ),
    );
  }
}

/// The weekly stage the game lists for a material that has no measured
/// rows, with its week.
class FarmSupplyBlock extends ConsumerWidget {
  const FarmSupplyBlock({
    required this.i18n,
    required this.supply,
    required this.onOpen,
    super.key,
  });

  final NexusI18n i18n;
  final FarmSupply supply;
  final FarmStageOpener onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = supply.stage;
    final schedule = supply.schedule;
    final zone = ref.watch(stageZoneNamesProvider).headingOf(stage);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(i18n.t('farm.supply.title'), style: _captionStyle),
        const SizedBox(height: 2),
        Semantics(
          button: true,
          label: i18n.t('farm.openStage', {'code': stage.code}),
          child: InkWell(
            key: ValueKey('farm-supply-${stage.stageId}'),
            borderRadius: BorderRadius.circular(RdRadii.inner),
            onTap: () => onOpen(stage.stageId),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FarmStageCode(stage.code),
                  Text(
                    [
                      if (zone != null) zone,
                      i18n.t('farm.row.ap', {'ap': stage.apCost}),
                    ].join(' · '),
                    style: _captionStyle,
                  ),
                  if (schedule != null)
                    FarmOpenTodayPill(i18n: i18n, schedule: schedule),
                ],
              ),
            ),
          ),
        ),
        if (schedule != null) ...[
          const SizedBox(height: 4),
          FarmScheduleStrip(i18n: i18n, schedule: schedule),
        ],
        const SizedBox(height: 8),
        Text(i18n.t('farm.supply.note'), style: _captionStyle),
      ],
    );
  }
}

/// The stages the game's item table lists for a material that has no
/// measured rows: the first [limit] of them with the table's frequency word,
/// and how many more there are.
class FarmListedBlock extends ConsumerWidget {
  const FarmListedBlock({
    required this.i18n,
    required this.listed,
    required this.onOpen,
    this.limit = 3,
    super.key,
  });

  final NexusI18n i18n;
  final List<FarmListedStage> listed;
  final FarmStageOpener onOpen;
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shown = listed.take(limit).toList();
    final more = listed.length - shown.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(i18n.t('farm.listed.title'), style: _captionStyle),
        const SizedBox(height: 2),
        for (final entry in shown) _row(ref, entry),
        if (more > 0) ...[
          const SizedBox(height: 2),
          Text(
            i18n.t('farm.listed.more', {'count': more}),
            style: _captionStyle,
          ),
        ],
        const SizedBox(height: 6),
        Text(i18n.t('farm.listed.note'), style: _captionStyle),
      ],
    );
  }

  Widget _row(WidgetRef ref, FarmListedStage entry) {
    final stage = entry.stage;
    final names = ref.watch(stageZoneNamesProvider);
    final zone = names.headingOf(stage);
    final cost = names.costOf(stage);
    return Semantics(
      button: true,
      label: i18n.t('farm.openStage', {'code': stage.code}),
      child: InkWell(
        key: ValueKey('farm-listed-${stage.stageId}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: () => onOpen(stage.stageId),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FarmStageCode(stage.code),
              if (farmFrequencies.contains(entry.frequency))
                RdPill(
                  label: i18n.t('farm.occ.${entry.frequency}'),
                  fontSize: 11,
                ),
              Text(
                [
                  if (cost != null) i18n.t('farm.row.ap', {'ap': cost}),
                  if (zone != null) zone,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _captionStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A base recipe: room, what goes in, what comes out and the by-product
/// chance. With [onOpenItem] an ingredient opens its own sources.
class FarmRecipeBlock extends StatelessWidget {
  const FarmRecipeBlock({
    required this.i18n,
    required this.table,
    required this.recipe,
    this.onOpenItem,
    super.key,
  });

  final NexusI18n i18n;
  final FarmingTable table;
  final FarmRecipe recipe;
  final FarmItemOpener? onOpenItem;

  @override
  Widget build(BuildContext context) {
    final lmd = table.item(lmdItemId);
    final room = table.roomName(recipe.roomId);
    final title = recipe.roomLevel > 0
        ? i18n.t(
            'farm.recipe.titleLevel',
            {'room': room, 'level': recipe.roomLevel},
          )
        : i18n.t('farm.recipe.title', {'room': room});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: _captionStyle),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final cost in recipe.costs)
              _CostChip(
                itemId: cost.itemId,
                iconId: cost.item?.iconId,
                name: cost.item?.name ??
                    i18n.t('farm.unknownItem', {'id': cost.itemId}),
                count: cost.count,
                semanticLabel: cost.item == null
                    ? null
                    : i18n.t('farm.sources.open', {'name': cost.item!.name}),
                // An id the region lacks has nothing to open.
                onTap: cost.item == null || onOpenItem == null
                    ? null
                    : () => onOpenItem!(cost.itemId),
              ),
            if (recipe.lmdCost > 0)
              _CostChip(
                itemId: lmdItemId,
                iconId: lmd?.iconId,
                name: lmd?.name ?? 'LMD',
                count: recipe.lmdCost,
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.arrow_forward,
                  size: 14,
                  color: RdColors.text3,
                ),
                const SizedBox(width: 6),
                Text(
                  i18n.t('farm.recipe.yield', {'count': recipe.count}),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
              ],
            ),
          ],
        ),
        if (recipe.byproductRate > 0) ...[
          const SizedBox(height: 8),
          Text(
            i18n.t(
              'farm.recipe.byproduct',
              {'rate': formatChance(recipe.byproductRate)},
            ),
            style: _captionStyle,
          ),
        ],
      ],
    );
  }
}

class _CostChip extends StatelessWidget {
  const _CostChip({
    required this.itemId,
    required this.iconId,
    required this.name,
    required this.count,
    this.semanticLabel,
    this.onTap,
  });

  final String itemId;
  final String? iconId;
  final String name;
  final int count;
  final String? semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final onTap = this.onTap;
    // A white veil, so the chip shows on a card and on an inset alike.
    final chip = Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      decoration: BoxDecoration(
        color: RdColors.white5,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        border: Border.all(color: RdColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: ItemIcon(
              itemId: itemId,
              iconId: iconId,
              name: name,
              size: 28,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$name ×${formatFarmCount(count)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: RdColors.text),
            ),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right, size: 14, color: RdColors.text3),
          ],
        ],
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        key: ValueKey('farm-ingredient-$itemId'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: onTap,
        child: chip,
      ),
    );
  }
}

/// A plain line with a small glyph: why a material shows no stage.
class FarmNote extends StatelessWidget {
  const FarmNote({
    required this.text,
    this.icon = Icons.info_outline,
    this.detail,
    super.key,
  });

  final String text;
  final IconData icon;

  /// A second, dimmer line.
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: RdColors.text3),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                text,
                style: const TextStyle(fontSize: 13, color: RdColors.text2),
              ),
              if (detail != null && detail!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(detail!, style: _captionStyle),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Where the drop numbers come from, on every page that shows them.
class FarmAttribution extends StatelessWidget {
  const FarmAttribution({required this.i18n, required this.matrix, super.key});

  final NexusI18n i18n;
  final PenguinMatrix matrix;

  @override
  Widget build(BuildContext context) {
    return Text(
      i18n.t(
        'farm.attribution',
        {
          'server': matrix.server.value,
          'time': formatFarmTime(matrix.fetchedAt),
        },
      ),
      style: _captionStyle,
    );
  }
}

/// Tier chip of a material (`T3`); nothing for an item without a tier.
class FarmTierPill extends StatelessWidget {
  const FarmTierPill({required this.tier, super.key});

  final int tier;

  @override
  Widget build(BuildContext context) {
    if (tier <= 0) {
      return const SizedBox.shrink();
    }
    return RdPill(label: 'T$tier', fontSize: 11);
  }
}

/// The name a material's kind has in the filters and on its card.
String farmKindLabel(NexusI18n i18n, FarmMaterialKind kind) =>
    i18n.t('farm.kind.${kind.name}');

/// Whether a tier says something about [item]: LMD's rarity does not.
bool farmShowsTier(ItemEntry item) => item.itemId != lmdItemId;

/// "Short by 12": what the plan lacks of a material.
class FarmShortPill extends StatelessWidget {
  const FarmShortPill({
    required this.i18n,
    required this.count,
    this.exp = false,
    super.key,
  });

  final NexusI18n i18n;
  final int count;

  /// [count] is EXP, on a battle record.
  final bool exp;

  @override
  Widget build(BuildContext context) => RdPill(
        label: i18n.t(
          exp ? 'farm.short.exp' : 'farm.short',
          {'count': formatFarmCount(count)},
        ),
        color: RdColors.warningFill,
        textColor: RdColors.warningText,
        fontSize: 11,
      );
}

/// Turns [FarmFilters.neededOnly] on and off, above either list.
class FarmNeededSwitch extends ConsumerWidget {
  const FarmNeededSwitch({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(
      farmFiltersProvider.select((filters) => filters.neededOnly),
    );
    return Tooltip(
      message: i18n.t('farm.needed.hint'),
      child: RdChip(
        key: const Key('farm-needed-only'),
        label: i18n.t('farm.needed.only'),
        leading: Icon(
          on ? Icons.check_box_outlined : Icons.check_box_outline_blank,
          size: 16,
          color: on ? RdColors.accentText : RdColors.text3,
        ),
        height: context.rdLayout == RdLayout.compact ? 40 : 36,
        selected: on,
        onPressed: () => ref
            .read(farmFiltersProvider.notifier)
            .update((filters) => filters.copyWith(neededOnly: !on)),
      ),
    );
  }
}

/// A quiet link under the rows of a card.
class FarmFooterLink extends StatelessWidget {
  const FarmFooterLink({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: RdColors.link),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: RdColors.link,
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
