import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data_sources/image_source.dart';
import '../../data_sources/region_code.dart';
import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/nexus_ui.dart'
    show ItemIcon, NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/resolved_image_provider.dart';
import '../farm/farm_providers.dart' show farmClockProvider;
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/png_capture.dart';
import 'plan_ahead.dart';
import 'plan_labels.dart';
import 'plan_totals.dart';
import 'plan_widgets.dart';

/// So many operators a picture holds before a second one starts. Our own
/// number, not the game's: with more, the text gets too small to read where
/// a picture is posted. The sheet says so.
const planPictureOperators = 30;

/// Shows the plan as the pictures it would be saved as. [failedCount]
/// planned operators are not in [totals], because their data could not be
/// loaded; the pictures say so.
Future<void> showPlanPictureSheet(
  BuildContext context, {
  required RegionCode region,
  required PlanTotals<PlanAggregateBreakdown> totals,
  required Map<String, ItemEntry> itemsById,
  int failedCount = 0,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 760,
    dialogMaxHeight: 820,
    builder: (_) => PlanPictureSheet(
      region: region,
      totals: totals,
      itemsById: itemsById,
      failedCount: failedCount,
    ),
  );
}

class PlanPictureSheet extends ConsumerStatefulWidget {
  const PlanPictureSheet({
    required this.region,
    required this.totals,
    required this.itemsById,
    this.failedCount = 0,
    super.key,
  });

  final RegionCode region;
  final PlanTotals<PlanAggregateBreakdown> totals;
  final Map<String, ItemEntry> itemsById;
  final int failedCount;

  @override
  ConsumerState<PlanPictureSheet> createState() => _PlanPictureSheetState();
}

class _PlanPictureSheetState extends ConsumerState<PlanPictureSheet> {
  final _picture = GlobalKey();
  final _loadedPages = <int>{};
  int _page = 0;
  bool _saving = false;

  int get _pageCount =>
      math.max(1, (widget.totals.entries.length / planPictureOperators).ceil());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_load()));
  }

  /// Decodes what the page shows first: an image that is still loading would
  /// be a blank in the picture. A missing one stays the first letters of the
  /// name.
  Future<void> _load() async {
    final page = _page;
    if (_loadedPages.contains(page)) {
      return;
    }
    final service = ref.read(imageCacheServiceProvider);
    Future<void> load(CachedImageKind kind, String id) async {
      try {
        final image = await service.resolve(ImageRequest(kind: kind, id: id));
        final provider = resolvedImageProvider(image);
        if (provider != null && mounted) {
          await precacheImage(provider, context, onError: (_, __) {});
        }
      } catch (_) {
        // Shown as its letters.
      }
    }

    await Future.wait([
      for (final entry in PlanPicture.entriesOf(widget.totals, page))
        load(CachedImageKind.portrait, planPortraitId(entry.detail)),
      if (page == 0)
        for (final row in PlanPicture.rowsOf(widget.totals, widget.itemsById))
          load(CachedImageKind.itemIcon, row.iconId),
    ]);
    if (mounted) {
      setState(() => _loadedPages.add(page));
    }
  }

  void _show(int page) {
    setState(() => _page = page);
    unawaited(_load());
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    // The sheet can be closed while the picture is written.
    final exporter = ref.read(imageExportServiceProvider);
    final logger = ref.read(appLoggerProvider);
    final fileName = planPictureFileName(
      widget.region.value,
      ref.read(farmClockProvider)(),
      _pageCount > 1 ? _page + 1 : null,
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
      logger.warning('plan picture failed', error, stackTrace);
      failure = error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (failure != null) {
      showNexusMessage(
        context,
        i18n.t('rd.plan.picture.failed'),
        type: NexusMessageType.error,
      );
    } else if (saved) {
      showNexusMessage(
        context,
        i18n.t('rd.plan.picture.saved'),
        type: NexusMessageType.success,
      );
      // With another picture to save the sheet stays.
      if (_pageCount == 1) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final loaded = _loadedPages.contains(_page);
    return RdSheetFrame(
      title: i18n.t('rd.plan.picture.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      closeKey: const Key('plan-picture-close'),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              // Another page starts at its top.
              key: ValueKey(_page),
              child: FittedBox(
                fit: BoxFit.fitWidth,
                child: RepaintBoundary(
                  key: _picture,
                  // The same picture whatever text size the device asks for.
                  child: MediaQuery.withNoTextScaling(
                    child: PlanPicture(
                      i18n: i18n,
                      costService: ref.watch(planCostServiceProvider),
                      region: widget.region,
                      totals: widget.totals,
                      itemsById: widget.itemsById,
                      failedCount: widget.failedCount,
                      page: _page,
                      pageCount: _pageCount,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_pageCount > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                RdIconButton(
                  key: const Key('plan-picture-previous'),
                  icon: Icons.chevron_left,
                  tooltip: i18n.t('rd.plan.picture.previous'),
                  size: 44,
                  onPressed:
                      _page > 0 && !_saving ? () => _show(_page - 1) : null,
                ),
                const SizedBox(width: 12),
                Text(
                  i18n.t('rd.plan.picture.page', {
                    'page': _page + 1,
                    'count': _pageCount,
                  }),
                  style: RdText.muted,
                ),
                const SizedBox(width: 12),
                RdIconButton(
                  key: const Key('plan-picture-next'),
                  icon: Icons.chevron_right,
                  tooltip: i18n.t('rd.plan.picture.next'),
                  size: 44,
                  onPressed: _page < _pageCount - 1 && !_saving
                      ? () => _show(_page + 1)
                      : null,
                ),
              ],
            ),
          Text(
            i18n.t('rd.plan.picture.pages', {'count': planPictureOperators}),
            style: RdText.caption,
          ),
          const SizedBox(height: 12),
          RdButton(
            key: const Key('plan-picture-save'),
            label: i18n.t(
              loaded ? 'rd.plan.picture.save' : 'rd.plan.picture.wait',
            ),
            icon: Icons.download_outlined,
            variant: RdButtonVariant.primary,
            expand: true,
            busy: _saving,
            onPressed: loaded && !_saving ? _save : null,
          ),
        ],
      ),
    );
  }
}

/// `plan-kr-20261227.png`, `plan-kr-20261227-2.png` for the second [picture]
/// of several.
String planPictureFileName(String region, DateTime now, int? picture) {
  String two(int value) => value.toString().padLeft(2, '0');
  return 'plan-$region-${now.year}${two(now.month)}${two(now.day)}'
      '${picture == null ? '' : '-$picture'}.png';
}

/// An item of a plan as its picture lists it.
class PlanPictureRow {
  const PlanPictureRow({
    required this.itemId,
    required this.iconId,
    required this.name,
    required this.rarity,
    required this.need,
    required this.owned,
  });

  final String itemId;
  final String iconId;
  final String name;
  final String? rarity;
  final double need;
  final num owned;

  double get short => math.max(0, need - owned);
}

/// One picture of a plan: its operators with where they stand and where they
/// go, and on the first one what all of them need. Nothing in it tells whose
/// plan it is.
class PlanPicture extends StatelessWidget {
  const PlanPicture({
    required this.i18n,
    required this.costService,
    required this.region,
    required this.totals,
    required this.itemsById,
    this.failedCount = 0,
    this.page = 0,
    this.pageCount = 1,
    super.key,
  });

  static const width = 900.0;
  static const _padding = 24.0;
  static const _gap = 10.0;

  final NexusI18n i18n;
  final PlanCostService costService;
  final RegionCode region;
  final PlanTotals<PlanAggregateBreakdown> totals;
  final Map<String, ItemEntry> itemsById;

  /// Planned operators that are missing here, as nothing is known of them.
  final int failedCount;

  /// From 0.
  final int page;
  final int pageCount;

  /// The operators of picture [page].
  static List<PlanCostEntry> entriesOf(
    PlanTotals<PlanAggregateBreakdown> totals,
    int page,
  ) =>
      totals.entries
          .skip(page * planPictureOperators)
          .take(planPictureOperators)
          .toList();

  /// EXP, LMD and the materials, dearest first as on the plan page.
  static List<PlanPictureRow> rowsOf(
    PlanTotals<PlanAggregateBreakdown> totals,
    Map<String, ItemEntry> itemsById,
  ) {
    String iconOf(String id, String? iconId) {
      final icon = (iconId ?? itemsById[id]?.iconId ?? '').trim();
      return icon.isEmpty ? id : icon;
    }

    final exp = itemsById[expItemId];
    final materials = totals.breakdown.materials;
    final rest = [
      for (final material in materials)
        if (material.id != lmdItemId) material,
    ];
    final order = {
      for (final (index, material) in rest.indexed) material.id: index,
    };
    rest.sort((a, b) {
      final tier = planTierOf(b.rarity) - planTierOf(a.rarity);
      return tier != 0 ? tier : order[a.id]! - order[b.id]!;
    });
    return [
      if (totals.showExp)
        PlanPictureRow(
          itemId: expItemId,
          iconId: iconOf(expItemId, null),
          name: exp?.name ?? 'EXP',
          rarity: exp?.rarity,
          need: totals.farming.exp,
          owned: totals.expRecords.ownedExp,
        ),
      for (final material in [
        ...materials.where((material) => material.id == lmdItemId),
        ...rest,
      ])
        PlanPictureRow(
          itemId: material.id,
          iconId: iconOf(material.id, material.iconId),
          name: material.name,
          rarity: material.rarity,
          need: material.count,
          owned: itemsById[material.id]?.ownedCount ?? 0,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final entries = entriesOf(totals, page);
    final rows =
        page == 0 ? rowsOf(totals, itemsById) : const <PlanPictureRow>[];
    final ahead = totals.breakdown.ahead;
    final sources = planAheadSources(totals.entries);
    final notes = [
      if (ahead.modules > 0)
        '${i18n.t('rd.plan.ahead.included', {'count': ahead.modules})} '
            '${i18n.t('rd.plan.ahead.basis', {
              'source':
                  sources.map((source) => source.toUpperCase()).join(' · '),
            })}',
      if (ahead.missing > 0)
        i18n.t('rd.plan.ahead.missing', {'count': ahead.missing}),
      ...planIssueMessages(i18n, totals.breakdown.issues),
    ];
    return Container(
      width: width,
      color: RdColors.bg,
      padding: const EdgeInsets.all(_padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${i18n.t('shell.nav.plan')} · '
            '${regionLabels[region] ?? region.value.toUpperCase()}',
            style: const TextStyle(
              fontSize: 21,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: RdColors.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              i18n.t('rd.plan.totals.operators', {
                'count': totals.entries.length,
              }),
              if (pageCount > 1)
                i18n.t('rd.plan.picture.page', {
                  'page': page + 1,
                  'count': pageCount,
                }),
            ].join(' · '),
            style: RdText.muted,
          ),
          // On each picture: they are passed on one by one.
          if (failedCount > 0) ...[
            const SizedBox(height: 4),
            Text(
              i18n.t('rd.plan.picture.missing', {'count': failedCount}),
              key: const Key('plan-picture-missing'),
              style: RdText.muted.copyWith(color: RdColors.warningText),
            ),
          ],
          const SizedBox(height: 14),
          _grid(2, [for (final entry in entries) _operator(entry)]),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  i18n.t('rd.plan.picture.materials'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  i18n.t('rd.plan.picture.materialsHint'),
                  style: RdText.caption,
                ),
              ],
            ),
            const SizedBox(height: 10),
            _grid(4, [for (final row in rows) _material(row)]),
            for (final note in notes) ...[
              const SizedBox(height: 8),
              Text(note, style: RdText.caption),
            ],
          ],
        ],
      ),
    );
  }

  /// [cells] in [columns], row by row.
  Widget _grid(int columns, List<Widget> cells) => Column(
        children: [
          for (var start = 0; start < cells.length; start += columns) ...[
            if (start > 0) const SizedBox(height: _gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) const SizedBox(width: _gap),
                    Expanded(
                      child: cells.elementAtOrNull(start + column) ??
                          const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );

  Widget _operator(PlanCostEntry entry) {
    final PlanCostEntry(:detail, :plan) = entry;
    final moduleSources = planAheadSources([entry]);
    Widget state(String label, String text, Color color) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 50, child: Text(label, style: RdText.caption)),
            Expanded(
              child: Text(text, style: TextStyle(fontSize: 13, color: color)),
            ),
          ],
        );
    return RdInset(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          RdPortrait(
            charId: planPortraitId(detail),
            name: detail.name,
            size: 60,
            radius: RdRadii.control,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      planOperatorName(i18n, detail),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                    if (detail.unreleasedSource case final source?)
                      UnreleasedBadge(
                        label: unreleasedLabel(i18n, source),
                        small: true,
                      ),
                    for (final source in moduleSources)
                      UnreleasedBadge(
                        label: i18n.t(
                          'rd.plan.ahead.module',
                          {'label': unreleasedLabel(i18n, source)},
                        ),
                        small: true,
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                state(
                  i18n.t('rd.plan.current'),
                  planStateSummary(
                    i18n,
                    costService,
                    detail,
                    plan.current,
                    target: false,
                  ),
                  RdColors.text2,
                ),
                const SizedBox(height: 2),
                state(
                  i18n.t('rd.plan.target'),
                  planStateSummary(
                    i18n,
                    costService,
                    detail,
                    plan.target,
                    target: true,
                  ),
                  RdColors.accentText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _material(PlanPictureRow row) {
    final short = row.short;
    return RdInset(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: RdColors.portrait,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: PlanColors.tierTint(planTierOf(row.rarity)),
              ),
            ),
            child: ItemIcon(
              itemId: row.itemId,
              iconId: row.iconId,
              name: row.name,
              size: 44,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  // The table's name of the item is not what a plan calls it.
                  row.itemId == expItemId ? i18n.t('rd.plan.exp') : row.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
                Text(
                  '${formatPlanNumber(row.owned)}'
                  '/${formatPlanNumber(row.need)}',
                  style: RdText.mono(fontSize: 12, color: RdColors.text2),
                ),
                Text(
                  short > 0
                      ? i18n.t('rd.plan.picture.short', {
                          'count': formatPlanNumber(short),
                        })
                      : i18n.t('rd.plan.picture.covered'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: short > 0 ? PlanColors.shortage : RdColors.success,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
