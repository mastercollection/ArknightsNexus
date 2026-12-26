import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stages_screen.dart';
import 'farm_format.dart';
import 'farm_providers.dart';
import 'farm_widgets.dart';

/// Opens the sources of one material over the current page: what is needed,
/// owned and short, the recipe, and every stage that drops it now, ranked.
///
/// For any page that names a material (the farming page, a plan's cost
/// list). [need] is the amount the caller's context asks for; without it the
/// sheet shows the owned count alone. A tap on a stage closes the sheet and
/// opens the stage page. [itemLink] false leaves out the link to the item's
/// own page, for a caller that already is that page.
Future<void> showFarmSourcesSheet(
  BuildContext context, {
  required String itemId,
  int? need,
  bool itemLink = true,
}) {
  final router = GoRouter.of(context);
  return showRdSheet<void>(
    context: context,
    maxWidth: 620,
    builder: (sheetContext) => FarmSourcesSheet(
      itemId: itemId,
      need: need,
      onOpenStage: (stageId) {
        Navigator.of(sheetContext).pop();
        router.push(StagesScreen.detailPath(stageId));
      },
      onOpenItemPage: itemLink
          ? (itemId) {
              Navigator.of(sheetContext).pop();
              router.push('/items/${Uri.encodeComponent(itemId)}');
            }
          : null,
    ),
  );
}

/// The content of [showFarmSourcesSheet].
///
/// An ingredient of the recipe opens its own sources in the same sheet; the
/// back button of the header returns to the material before it.
class FarmSourcesSheet extends ConsumerStatefulWidget {
  const FarmSourcesSheet({
    required this.itemId,
    required this.onOpenStage,
    this.onOpenItemPage,
    this.need,
    super.key,
  });

  final String itemId;

  /// The amount asked of [itemId]; says nothing about its ingredients.
  final int? need;
  final FarmStageOpener onOpenStage;

  /// Opens the item page of the shown material; no link without it.
  final FarmItemOpener? onOpenItemPage;

  @override
  ConsumerState<FarmSourcesSheet> createState() => _FarmSourcesSheetState();
}

class _FarmSourcesSheetState extends ConsumerState<FarmSourcesSheet> {
  /// The ingredients opened one after another, the shown one last.
  final _trail = <String>[];

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final itemId = _trail.isEmpty ? widget.itemId : _trail.last;
    final data = ref.watch(farmDataProvider);
    final owned = ref.watch(farmOwnedCountsProvider).valueOrNull?[itemId] ?? 0;
    final filters = ref.watch(farmFiltersProvider);
    final loaded = data.valueOrNull;
    final material = loaded?.table.material(itemId);

    final Widget body;
    if (data.isLoading && loaded == null) {
      body = RdToolLoading(i18n: i18n, layout: RdStateLayout.left);
    } else if (data.hasError && loaded == null) {
      body = ToolFailureView(
        i18n: i18n,
        error: data.error!,
        layout: RdStateLayout.left,
        onRetry: () => ref.invalidate(regionSnapshotProvider),
      );
    } else if (loaded == null || material == null) {
      body = RdStatePanel(
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        title: i18n.t('farm.unknownItem', {'id': itemId}),
      );
    } else {
      body = _SourcesBody(
        // A new material starts at its top.
        key: ValueKey(itemId),
        i18n: i18n,
        data: loaded,
        material: material,
        filters: filters,
        owned: owned,
        need: _trail.isEmpty ? widget.need : null,
        onOpenStage: widget.onOpenStage,
        onOpenItem: (ingredientId) => setState(() => _trail.add(ingredientId)),
        onOpenItemPage: widget.onOpenItemPage,
      );
    }

    final title = material == null
        ? Text(i18n.t('farm.sources.title'), style: RdText.sectionTitle)
        : _SheetTitle(i18n: i18n, material: material);
    return RdSheetFrame(
      semanticLabel: i18n.t(
        'farm.sources.open',
        {'name': material?.item.name ?? itemId},
      ),
      closeLabel: i18n.t('kit.viewer.close'),
      header: _trail.isEmpty
          ? title
          : Row(
              children: [
                RdIconButton(
                  key: const Key('farm-sources-back'),
                  icon: Icons.arrow_back,
                  tooltip: i18n.t('kit.back'),
                  size: 40,
                  filled: false,
                  onPressed: () => setState(_trail.removeLast),
                ),
                const SizedBox(width: 4),
                Expanded(child: title),
              ],
            ),
      child: body,
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle({required this.i18n, required this.material});

  final NexusI18n i18n;
  final FarmMaterial material;

  @override
  Widget build(BuildContext context) {
    final item = material.item;
    return Row(
      children: [
        ExcludeSemantics(
          child: ItemIcon(
            itemId: item.itemId,
            iconId: item.iconId,
            name: item.name,
            size: 40,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RdText.sectionTitle,
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  if (farmShowsTier(item) && material.tier > 0) ...[
                    FarmTierPill(tier: material.tier),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      farmKindLabel(i18n, material.kind),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.small,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SourcesBody extends StatelessWidget {
  const _SourcesBody({
    required this.i18n,
    required this.data,
    required this.material,
    required this.filters,
    required this.owned,
    required this.need,
    required this.onOpenStage,
    required this.onOpenItem,
    required this.onOpenItemPage,
    super.key,
  });

  /// How many listed stages the sheet names before it counts the rest.
  static const _listedLimit = 8;

  final NexusI18n i18n;
  final FarmData data;
  final FarmMaterial material;
  final FarmFilters filters;
  final int owned;
  final int? need;
  final FarmStageOpener onOpenStage;
  final FarmItemOpener onOpenItem;
  final FarmItemOpener? onOpenItemPage;

  @override
  Widget build(BuildContext context) {
    final table = data.table;
    final matrix = table.matrix;
    final rows = filters.stagesOf(material);
    final recipe = material.recipe;
    final supply = material.supply;
    final need = this.need;
    final obtain = material.item.obtainApproach.trim();

    final sections = <Widget>[
      _Counts(i18n: i18n, need: need, owned: owned),
    ];

    if (recipe != null) {
      sections.add(
        RdInset(
          child: FarmRecipeBlock(
            i18n: i18n,
            table: table,
            recipe: recipe,
            onOpenItem: onOpenItem,
          ),
        ),
      );
    }
    final listsStages = material.stages.isEmpty &&
        (supply != null ||
            material.listed.isNotEmpty ||
            material.towerStageCount > 0);
    if (material.stages.isEmpty) {
      // What the game's own tables say, in place of measured rows.
      if (supply != null) {
        sections.add(
          RdInset(
            child: FarmSupplyBlock(
              i18n: i18n,
              supply: supply,
              onOpen: onOpenStage,
            ),
          ),
        );
      } else if (material.listed.isNotEmpty) {
        sections.add(
          RdInset(
            child: FarmListedBlock(
              i18n: i18n,
              listed: material.listed,
              limit: _listedLimit,
              onOpen: onOpenStage,
            ),
          ),
        );
      }
      if (material.towerStageCount > 0) {
        sections.add(
          FarmNote(
            icon: Icons.apartment_outlined,
            text: i18n.t(
              'farm.listed.tower',
              {'count': material.towerStageCount},
            ),
          ),
        );
      }
    }

    if (rows.isNotEmpty) {
      final schedule = rows.first.schedule;
      sections.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            RdHeading(
              i18n.t('farm.sources.stages', {'count': rows.length}),
              fontSize: 14,
              description: _criteria(),
              descriptionStyle: RdText.small,
            ),
            const SizedBox(height: 6),
            for (final (index, row) in rows.indexed)
              FarmStageTile(
                i18n: i18n,
                row: row,
                rank: index + 1,
                sort: filters.sort,
                onOpen: onOpenStage,
              ),
            if (schedule != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: FarmScheduleStrip(i18n: i18n, schedule: schedule),
              ),
            ],
          ],
        ),
      );
    } else if (material.item.unreleasedSource != null) {
      sections.add(FarmNote(text: i18n.t('farm.none.unreleased')));
    } else if (material.stages.isNotEmpty) {
      sections.add(
        FarmNote(
          icon: Icons.filter_alt_outlined,
          text: i18n.t(
            'farm.none.filtered',
            {'count': material.stages.length},
          ),
          detail: _criteria(),
        ),
      );
    } else if (matrix == null) {
      sections.add(
        FarmNote(
          icon: Icons.cloud_off_outlined,
          text: i18n.t('farm.none.noMatrix'),
        ),
      );
    } else if (!listsStages) {
      // Also next to a recipe: crafting is then the only way.
      sections.add(
        FarmNote(
          icon: Icons.block,
          text: i18n.t('farm.none.title'),
          detail: obtain.isEmpty
              ? null
              : i18n.t('farm.none.obtain', {'text': obtain}),
        ),
      );
    }

    if (matrix != null) {
      sections.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rows.isNotEmpty) ...[
              Text(i18n.t('farm.estimate'), style: RdText.small),
              const SizedBox(height: 4),
            ],
            FarmAttribution(i18n: i18n, matrix: matrix),
          ],
        ),
      );
    }

    final onOpenItemPage = this.onOpenItemPage;
    if (onOpenItemPage != null) {
      sections.add(
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: RdButton(
            key: const Key('farm-sources-item-page'),
            label: i18n.t('farm.sources.itemPage'),
            icon: Icons.inventory_2_outlined,
            variant: RdButtonVariant.ghost,
            height: 40,
            onPressed: () => onOpenItemPage(material.item.itemId),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          sections[i],
        ],
      ],
    );
  }

  /// The order and filters the list was made with, in words.
  String _criteria() {
    return [
      i18n.t('farm.sort.${filters.sort.name}'),
      if (filters.minSamples > 0)
        i18n.t(
          'farm.filter.samplesValue',
          {'count': formatFarmCount(filters.minSamples)},
        ),
      if (filters.permanentOnly) i18n.t('farm.filter.permanentOnly'),
    ].join(' · ');
  }
}

/// Need, owned and short as three figures; the owned count alone when the
/// caller gave no need.
class _Counts extends StatelessWidget {
  const _Counts({required this.i18n, required this.need, required this.owned});

  final NexusI18n i18n;
  final int? need;
  final int owned;

  @override
  Widget build(BuildContext context) {
    final need = this.need;
    final short = need == null ? 0 : math.max(0, need - owned);
    return Row(
      children: [
        if (need != null) ...[
          Expanded(
            child: _Figure(
              label: i18n.t('farm.sources.need'),
              value: formatFarmCount(need),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: _Figure(
            label: i18n.t('farm.sources.owned'),
            value: formatFarmCount(owned),
          ),
        ),
        if (need != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: _Figure(
              label: i18n.t('farm.sources.short'),
              value: short == 0
                  ? i18n.t('farm.sources.enough')
                  : formatFarmCount(short),
              color: short == 0 ? RdColors.success : RdColors.warningText,
            ),
          ),
        ],
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.color = RdColors.text,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: RdText.small),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
