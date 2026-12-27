import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/nexus_ui.dart'
    show ItemIcon, NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../shared/png_capture.dart';
import 'farm_format.dart';
import 'farm_providers.dart';
import 'farm_widgets.dart';

/// Shows the farming table as the picture it would be saved as: exactly
/// [materials], the ones the page lists under [filters].
Future<void> showFarmExportSheet(
  BuildContext context, {
  required FarmingTable table,
  required List<FarmMaterial> materials,
  required FarmFilters filters,
  PlanShortage? shortage,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 760,
    dialogMaxHeight: 820,
    builder: (_) => FarmExportSheet(
      table: table,
      materials: materials,
      filters: filters,
      shortage: shortage,
    ),
  );
}

class FarmExportSheet extends ConsumerStatefulWidget {
  const FarmExportSheet({
    required this.table,
    required this.materials,
    required this.filters,
    this.shortage,
    super.key,
  });

  /// Has a matrix: there is no picture without the ranks.
  final FarmingTable table;
  final List<FarmMaterial> materials;
  final FarmFilters filters;
  final PlanShortage? shortage;

  @override
  ConsumerState<FarmExportSheet> createState() => _FarmExportSheetState();
}

class _FarmExportSheetState extends ConsumerState<FarmExportSheet> {
  final _picture = GlobalKey();
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  /// Decodes the icons first: one that is still loading would be a blank in
  /// the picture. A missing one stays the first letters of the name.
  Future<void> _load() async {
    final service = ref.read(imageCacheServiceProvider);
    await Future.wait([
      for (final material in widget.materials)
        () async {
          try {
            final image = await service.resolve(
              ImageRequest(
                kind: CachedImageKind.itemIcon,
                id: _iconOf(material.item),
              ),
            );
            final provider = resolvedImageProvider(image);
            if (provider != null && mounted) {
              await precacheImage(provider, context, onError: (_, __) {});
            }
          } catch (_) {
            // Shown as its letters.
          }
        }(),
    ]);
    if (mounted) {
      setState(() => _loaded = true);
    }
  }

  static String _iconOf(ItemEntry item) {
    final icon = item.iconId.trim();
    return icon.isEmpty ? item.itemId : icon;
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    // The sheet can be closed while the picture is written.
    final exporter = ref.read(imageExportServiceProvider);
    final logger = ref.read(appLoggerProvider);
    final fileName = farmExportFileName(
      widget.table.region.value,
      ref.read(farmClockProvider)(),
    );
    // The button turns busy after the picture is taken, which waits for the
    // frames the spinner would keep asking for.
    _saving = true;
    var saved = false;
    Object? failure;
    try {
      final png = await capturePng(_picture);
      if (mounted) {
        setState(() {});
      }
      saved = await exporter.savePng(png, fileName: fileName);
    } catch (error, stackTrace) {
      logger.warning('farming table picture failed', error, stackTrace);
      failure = error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (failure != null) {
      showNexusMessage(
        context,
        i18n.t('farm.export.failed'),
        type: NexusMessageType.error,
      );
    } else if (saved) {
      showNexusMessage(
        context,
        i18n.t('farm.export.saved'),
        type: NexusMessageType.success,
      );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return RdSheetFrame(
      title: i18n.t('farm.export.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: FittedBox(
                fit: BoxFit.fitWidth,
                child: RepaintBoundary(
                  key: _picture,
                  // The same picture whatever text size the device asks for.
                  child: MediaQuery.withNoTextScaling(
                    child: FarmTablePicture(
                      i18n: i18n,
                      table: widget.table,
                      materials: widget.materials,
                      filters: widget.filters,
                      shortage: widget.shortage,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          RdButton(
            key: const Key('farm-export-save'),
            label: i18n.t(_loaded ? 'farm.export.save' : 'farm.export.wait'),
            icon: Icons.download_outlined,
            variant: RdButtonVariant.primary,
            expand: true,
            busy: _saving,
            onPressed: _loaded && !_saving ? _save : null,
          ),
        ],
      ),
    );
  }
}

/// `farming-kr-20261227.png`.
String farmExportFileName(String region, DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return 'farming-$region-${now.year}${two(now.month)}${two(now.day)}.png';
}

/// The picture: a row per material with its best stages, under the filters
/// that chose them and above the source of the numbers.
class FarmTablePicture extends StatelessWidget {
  const FarmTablePicture({
    required this.i18n,
    required this.table,
    required this.materials,
    required this.filters,
    this.shortage,
    super.key,
  });

  static const width = 900.0;

  /// How many stages a row has room for.
  static const stageLimit = 3;
  static const _materialWidth = 290.0;
  static const _gap = 12.0;

  final NexusI18n i18n;
  final FarmingTable table;
  final List<FarmMaterial> materials;
  final FarmFilters filters;
  final PlanShortage? shortage;

  @override
  Widget build(BuildContext context) {
    final shown = {
      for (final material in materials)
        material: filters.stagesOf(material).take(stageLimit).toList(),
    };
    final eventCost = shown.values.any(
      (rows) => rows.any((row) => row.eventCost),
    );
    const caption = TextStyle(fontSize: 12, height: 1.4, color: RdColors.text3);
    return Container(
      width: width,
      color: RdColors.bg,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${i18n.t('farm.tool.title')} · '
            '${regionLabels[table.region] ?? table.region.value.toUpperCase()}',
            style: const TextStyle(
              fontSize: 21,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: RdColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            farmExportCriteria(i18n, filters, materials.length),
            style: const TextStyle(
              fontSize: 13,
              height: 1.4,
              color: RdColors.text2,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: _materialWidth,
                child: Text(i18n.t('farm.export.material'), style: caption),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Text(i18n.t('farm.export.best'), style: caption),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final MapEntry(key: material, value: rows) in shown.entries)
            _row(material, rows),
          const _Line(),
          const SizedBox(height: 12),
          Text(i18n.t('farm.export.unit'), style: caption),
          if (eventCost) Text(i18n.t('farm.export.eventCost'), style: caption),
          if (table.matrix case final matrix?)
            FarmAttribution(i18n: i18n, matrix: matrix),
        ],
      ),
    );
  }

  Widget _row(FarmMaterial material, List<FarmStageRow> rows) {
    final item = material.item;
    final short = farmShortOf(shortage, item.itemId);
    final shortExp = farmShortExp(shortage, material);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Line(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: _materialWidth,
                child: Row(
                  children: [
                    ItemIcon(
                      itemId: item.itemId,
                      iconId: item.iconId,
                      name: item.name,
                      size: 40,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: RdColors.text,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (farmShowsTier(item))
                                FarmTierPill(tier: material.tier),
                              if (short > 0)
                                FarmShortPill(i18n: i18n, count: short)
                              else if (shortExp > 0)
                                FarmShortPill(
                                  i18n: i18n,
                                  count: shortExp,
                                  exp: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: _gap),
              if (rows.isEmpty)
                Expanded(
                  child: Text(
                    farmOtherSource(i18n, table, material),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small,
                  ),
                )
              else
                for (var i = 0; i < stageLimit; i++)
                  Expanded(
                    child: i < rows.length ? _stage(rows[i]) : const SizedBox(),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stage(FarmStageRow row) {
    final sanity = row.sanityPerItem;
    final figures = [
      if (sanity != null)
        '${formatSanityPerItem(sanity)}${row.eventCost ? '*' : ''}',
      formatDropRate(row.dropRate),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                row.stage.code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: RdColors.text,
                ),
              ),
            ),
            if (row.tough) ...[
              const SizedBox(width: 6),
              RdPill(
                label: i18n.t('farm.badge.tough'),
                color: RdColors.dangerFill,
                textColor: RdColors.dangerText,
                fontSize: 10,
              ),
            ],
            if (!row.permanent) ...[
              const SizedBox(width: 6),
              RdPill(
                label: i18n.t('farm.badge.limited'),
                color: RdColors.warningFill,
                textColor: RdColors.warningText,
                fontSize: 10,
              ),
            ],
          ],
        ),
        const SizedBox(height: 3),
        Text(figures, maxLines: 1, style: RdText.small),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) =>
      const SizedBox(height: 1, child: ColoredBox(color: RdColors.hairline));
}

/// What the rows were chosen by, in the words of the filter panel.
String farmExportCriteria(NexusI18n i18n, FarmFilters filters, int count) {
  final query = filters.query.trim();
  final tiers = filters.tiers.toList()..sort();
  return [
    i18n.t('farm.count', {'count': count}),
    if (filters.neededOnly) i18n.t('farm.needed.only'),
    if (query.isNotEmpty) i18n.t('farm.export.search', {'query': query}),
    for (final kind in FarmMaterialKind.values)
      if (filters.kinds.contains(kind)) farmKindLabel(i18n, kind),
    if (tiers.isNotEmpty) [for (final tier in tiers) 'T$tier'].join(', '),
    if (filters.permanentOnly) i18n.t('farm.filter.permanentOnly'),
    if (filters.minSamples > 0)
      i18n.t('farm.filter.samplesValue', {'count': filters.minSamples}),
    '${i18n.t('farm.sort.label')}: '
        '${i18n.t('farm.sort.${filters.sort.name}')}',
  ].join(' · ');
}

/// What the picture says about a material no listed stage drops: the order
/// of the page's card, in one line.
String farmOtherSource(
  NexusI18n i18n,
  FarmingTable table,
  FarmMaterial material,
) {
  if (material.item.unreleasedSource != null) {
    return i18n.t('farm.none.unreleased');
  }
  if (material.stages.isNotEmpty) {
    return i18n.t('farm.none.filtered', {'count': material.stages.length});
  }
  final recipe = material.recipe;
  final parts = [
    if (material.supply case final supply?)
      '${i18n.t('farm.supply.title')} ${supply.stage.code}'
    else if (material.listed.isNotEmpty)
      '${i18n.t('farm.listed.title')}: '
          '${material.listed.take(3).map((entry) => entry.stage.code).join(', ')}',
    if (material.towerStageCount > 0)
      i18n.t('farm.listed.tower', {'count': material.towerStageCount}),
    if (recipe != null)
      i18n.t('farm.recipe.title', {'room': table.roomName(recipe.roomId)}),
  ];
  return parts.isEmpty ? i18n.t('farm.none.title') : parts.join(' · ');
}
