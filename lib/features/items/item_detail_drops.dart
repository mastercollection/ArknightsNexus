import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/event_service.dart';
import '../../services/farming_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../events/events_providers.dart';
import '../farm/farm_providers.dart';
import '../farm/farm_widgets.dart';
import '../shared/app_prefs.dart';
import '../stages/stages_screen.dart';
import 'item_codex.dart';
import 'item_detail_widgets.dart';
import 'item_usage.dart';

enum PenguinSortKey { dropRate, sampleCount, sanity }

/// The measured drops of an item on the chosen server: the stages that drop
/// it now, by rate, by reported clears or by sanity per item.
class ItemPenguinSection extends ConsumerStatefulWidget {
  const ItemPenguinSection(this.itemId, {super.key});

  /// `penguinServerOptions` display order.
  static const servers = [
    PenguinServer.cn,
    PenguinServer.kr,
    PenguinServer.jp,
    PenguinServer.us,
  ];

  /// How many stages stand there at first.
  static const initialRows = 10;

  final String itemId;

  @override
  ConsumerState<ItemPenguinSection> createState() => _ItemPenguinSectionState();
}

class _ItemPenguinSectionState extends ConsumerState<ItemPenguinSection> {
  PenguinSortKey _sortKey = PenguinSortKey.dropRate;
  bool _all = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => refreshFarmDataIfStale(ref),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _setServer(PenguinServer server) {
    // The region's own server is no choice: it follows the region.
    final own = defaultPenguinServer(ref.read(regionProvider));
    ref
        .read(userPrefsProvider.notifier)
        .setPenguinServer(server == own ? null : server);
  }

  void _openStage(String stageId) =>
      context.push(StagesScreen.detailPath(stageId));

  List<FarmStageRow> _sorted(FarmMaterial material) {
    switch (_sortKey) {
      case PenguinSortKey.sanity:
        return material.ranked();
      case PenguinSortKey.dropRate:
        return material.ranked(sort: FarmSort.dropRate);
      case PenguinSortKey.sampleCount:
        final indexed =
            material.ranked(sort: FarmSort.dropRate).indexed.toList()
              ..sort((left, right) {
                final bySamples = right.$2.samples.compareTo(left.$2.samples);
                return bySamples != 0 ? bySamples : left.$1.compareTo(right.$1);
              });
        return [for (final (_, row) in indexed) row];
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = context.rdLayout == RdLayout.compact;
    final server = ref.watch(penguinServerProvider);
    final data = ref.watch(farmDataProvider);
    final value = data.valueOrNull;
    final material = value?.table.material(widget.itemId);
    final matrix = value?.table.matrix;
    // While another server's numbers load, the old ones are not its own; and
    // a retry after a failure shows that it runs.
    final loading =
        data.isLoading && (matrix == null || matrix.server != server);
    final rows = material == null || loading
        ? const <FarmStageRow>[]
        : _sorted(material);

    void retry() => ref.invalidate(farmDataOfProvider);
    final supply = material?.supply;
    final List<Widget> body;
    if (loading) {
      body = [
        Semantics(
          liveRegion: true,
          child: Text(
            i18n.t('rd.items.penguinLoading'),
            style: const TextStyle(fontSize: 13, color: RdColors.text3),
          ),
        ),
        const ItemSkeletonRows(count: 5),
      ];
    } else if (data.hasError || value?.matrixError != null) {
      body = [
        RdStatePanel(
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          surface: RdStateSurface.inner,
          title: i18n.t('itemsDetail.states.penguinError'),
          message: failureText(i18n, value?.matrixError ?? data.error!),
          action: RdButton(
            label: i18n.t('kit.retry'),
            variant: RdButtonVariant.tonal,
            onPressed: retry,
          ),
        ),
        if (supply != null)
          FarmSupplyBlock(i18n: i18n, supply: supply, onOpen: _openStage),
      ];
    } else if (rows.isEmpty) {
      body = [
        if (supply != null)
          FarmSupplyBlock(i18n: i18n, supply: supply, onOpen: _openStage)
        else
          Text(
            i18n.t('itemsDetail.states.noPenguinDrops'),
            style: const TextStyle(fontSize: 14, color: RdColors.text2),
          ),
      ];
    } else {
      body = [_buildRows(i18n, rows)];
    }

    return ItemSectionCard(
      title: i18n.t('itemsDetail.sections.penguinDrops'),
      trailing: [
        RdSelect<PenguinSortKey>(
          label: i18n.t('rd.items.sortLabel'),
          width: compact ? 104 : 128,
          height: compact ? 44 : 36,
          value: _sortKey,
          options: [
            for (final key in PenguinSortKey.values)
              RdSelectOption(
                key,
                key == PenguinSortKey.sanity
                    ? i18n.t('rd.items.sort.sanity')
                    : i18n.t('itemsDetail.sort.${key.name}'),
              ),
          ],
          onChanged: (key) => setState(() => _sortKey = key),
        ),
        RdSelect<PenguinServer>(
          label: i18n.t('rd.items.serverLabel'),
          width: compact ? 76 : 88,
          height: compact ? 44 : 36,
          value: server,
          options: [
            for (final server in ItemPenguinSection.servers)
              RdSelectOption(server, server.value),
          ],
          onChanged: _setServer,
        ),
      ],
      children: [
        ...body,
        if (matrix != null && !loading)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (rows.isNotEmpty)
                Text(i18n.t('farm.estimate'), style: itemCaptionStyle),
              FarmAttribution(i18n: i18n, matrix: matrix),
            ],
          ),
      ],
    );
  }

  /// The stages with enough reports first; a rate from a handful of clears
  /// would otherwise top the list.
  Widget _buildRows(NexusI18n i18n, List<FarmStageRow> rows) {
    final sort =
        _sortKey == PenguinSortKey.sanity ? FarmSort.sanity : FarmSort.dropRate;
    const minSamples = FarmFilters.defaultMinSamples;
    final measured = [
      for (final row in rows)
        if (row.samples >= minSamples) row,
    ];
    final rough = [
      for (final row in rows)
        if (row.samples < minSamples) row,
    ];
    final limit = _all || rows.length <= ItemPenguinSection.initialRows + 1
        ? rows.length
        : ItemPenguinSection.initialRows;
    final roughShown = limit - measured.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...farmStageTiles(
          i18n: i18n,
          rows: measured.take(limit),
          sort: sort,
          onOpen: _openStage,
        ),
        if (roughShown > 0) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(6, measured.isEmpty ? 0 : 10, 6, 4),
            child: Text(
              i18n.t('rd.items.fewSamples', {'count': minSamples}),
              style: itemCaptionStyle,
            ),
          ),
          for (final (index, row) in rough.take(roughShown).indexed)
            FarmStageTile(
              i18n: i18n,
              row: row,
              rank: measured.length + index + 1,
              sort: sort,
              onOpen: _openStage,
            ),
        ],
        if (limit < rows.length || _all)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdButton(
              label: _all
                  ? i18n.t('rd.items.showLess')
                  : i18n.t('rd.items.showAll', {'count': rows.length}),
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => setState(() => _all = !_all),
            ),
          ),
      ],
    );
  }
}

/// The stages the game itself names as sources, by part of the game and by
/// event, chapter or tower. Each opens the stage's page.
class ItemDropStagesSection extends ConsumerWidget {
  const ItemDropStagesSection({required this.sources, super.key});

  final List<ItemStageSource> sources;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final now = EventService.epochSecondsOf(ref.watch(eventsClockProvider)());
    final areas = groupDropStages(
      sources,
      events: ref.watch(eventsDataProvider).valueOrNull,
      now: now,
    );
    return ItemSectionCard(
      title: i18n.t('rd.items.section.drops'),
      children: [
        for (final MapEntry(key: area, value: zones) in areas.entries)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ItemSubheading(i18n.t('rd.items.drops.${area.name}')),
              const SizedBox(height: 8),
              ItemMoreList(
                key: ValueKey('item-drops-${area.name}'),
                i18n: i18n,
                count: zones.length,
                initial: 3,
                builder: (context, index) =>
                    _DropZone(i18n: i18n, zone: zones[index], now: now),
              ),
            ],
          ),
        Text(i18n.t('rd.items.drops.note'), style: itemCaptionStyle),
      ],
    );
  }
}

class _DropZone extends StatelessWidget {
  const _DropZone({required this.i18n, required this.zone, required this.now});

  final NexusI18n i18n;
  final ItemDropZone zone;
  final int now;

  @override
  Widget build(BuildContext context) {
    final event = zone.event;
    final closedTower = zone.closedTower;
    return RdInset(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: closedTower == null
                            ? zone.title
                            : i18n.t(
                                'rd.items.drops.closedTower',
                                {'n': closedTower},
                              ),
                      ),
                      if (event != null)
                        TextSpan(
                          text: '  ${formatEventDates(i18n, event)}',
                          style: itemCaptionStyle,
                        ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13, color: RdColors.text2),
                ),
              ),
              if (event != null && event.isOpenAt(now)) ...[
                const SizedBox(width: 8),
                RdPill(
                  label: i18n.t('rd.items.drops.running'),
                  color: RdColors.successFill,
                  textColor: RdColors.success,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final source in zone.stages)
                _StageChip(i18n: i18n, source: source),
            ],
          ),
        ],
      ),
    );
  }
}

/// The frequency words of the item table.
const _frequencies = {'ALWAYS', 'ALMOST', 'USUAL', 'OFTEN', 'SOMETIMES'};

class _StageChip extends StatelessWidget {
  const _StageChip({required this.i18n, required this.source});

  final NexusI18n i18n;
  final ItemStageSource source;

  @override
  Widget build(BuildContext context) {
    final stage = source.stage;
    // The code of an Annihilation map is the name of its country.
    final byName = stage.zoneType == 'CAMPAIGN' || stage.code.isEmpty;
    final label = byName ? stage.name : stage.code;
    final radius = BorderRadius.circular(RdRadii.chip);
    final notes = [
      if (stage.diffGroup == 'TOUGH') i18n.t('farm.badge.tough'),
      if (_frequencies.contains(source.frequency))
        i18n.t('farm.occ.${source.frequency}'),
    ].join(' · ');
    return Semantics(
      link: true,
      label: [
        i18n.t('farm.openStage', {'code': label}),
        if (notes.isNotEmpty) notes,
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: RdColors.surface2,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.border),
        ),
        child: InkWell(
          key: ValueKey('item-stage-${stage.stageId}'),
          borderRadius: radius,
          onTap: () => context.push(StagesScreen.detailPath(stage.stageId)),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  label,
                  style: byName
                      ? const TextStyle(fontSize: 13, color: RdColors.text)
                      : RdText.mono(fontSize: 13),
                ),
                if (notes.isNotEmpty) Text(notes, style: itemCaptionStyle),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
