import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../domain/region_reference.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../operators/operators_common.dart';
import '../../shared/app_prefs.dart';
import '../../shared/preview_content.dart';
import '../../shared/region_async.dart';
import '../../shared/region_snapshot_providers.dart';
import '../../stages/stage_legend.dart';
import '../../stages/stage_map_geometry.dart';
import '../../stages/stage_player.dart';
import 'autochess_season_view.dart';
import 'battle_providers.dart';
import 'map_crop.dart';

/// The maps of a season, one at a time: tiles and devices. Their files name
/// no real enemy, so nothing is said about enemies, and the season has no
/// preview pictures.
class AutochessMapsPage extends StatelessWidget {
  const AutochessMapsPage({required this.seasonId, this.stageId, super.key});

  final String seasonId;

  /// The map to begin with; the first one for null and an id the season does
  /// not have.
  final String? stageId;

  @override
  Widget build(BuildContext context) => AutochessSeasonView(
        seasonId: seasonId,
        builder: (_, season) => _Maps(season: season, stageId: stageId),
      );
}

class _Maps extends ConsumerStatefulWidget {
  const _Maps({required this.season, required this.stageId});

  final AutochessSeason season;
  final String? stageId;

  @override
  ConsumerState<_Maps> createState() => _MapsState();
}

class _MapsState extends ConsumerState<_Maps> {
  /// One season has 26 simulations.
  static const _maxModeNames = 4;

  late int _index = math.max(
    0,
    widget.season.stages.indexWhere((stage) => stage.id == widget.stageId),
  );

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final season = widget.season;
    if (season.stages.isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: RdStatePanel(
          kind: RdStateKind.empty,
          title: i18n.t('autochess_deck.maps.none'),
        ),
      );
    }
    final index = math.min(_index, season.stages.length - 1);
    final stage = season.stages[index];
    final modes = [
      for (final mode in season.modes)
        if (stage.modeIds.contains(mode.id)) mode,
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: autochessPageEnd(context)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (i, stage) in season.stages.indexed)
                RdChip(
                  key: ValueKey('autochess-map-${stage.id}'),
                  label: i18n.t('autochess_deck.map', {'number': i + 1}),
                  selected: i == index,
                  onPressed: () => setState(() => _index = i),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (modes.isNotEmpty)
            Text(
              modes.length == season.modes.length
                  ? i18n.t('autochess_deck.maps.allModes')
                  : modes.length > _maxModeNames
                      ? i18n.t('autochess_deck.maps.modeCount', {
                          'count': modes.length,
                          'all': season.modes.length,
                        })
                      : i18n.t('autochess_deck.maps.modes', {
                          'modes': [
                            for (final mode in modes)
                              autochessModeLabel(i18n, mode),
                          ].join(', '),
                        }),
              style: RdText.small,
            ),
          const SizedBox(height: 12),
          _Level(
            key: ValueKey(stage.id),
            i18n: i18n,
            levelKey: autochessLevelKey(season, stage.levelId),
          ),
        ],
      ),
    );
  }
}

class _Level extends ConsumerWidget {
  const _Level({required this.i18n, required this.levelKey, super.key});

  final NexusI18n i18n;
  final AutochessLevelKey levelKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(autochessLevelProvider(levelKey)).orLoading.when(
            skipLoadingOnReload: true,
            loading: () => RdToolLoading(i18n: i18n),
            error: (error, _) => ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(autochessLevelOfProvider),
            ),
            data: (detail) => AutochessMapView(i18n: i18n, detail: detail),
          );
}

/// The map of a level with what is special on it. A tap on an entry marks
/// its places and shows the game's text for it.
class AutochessMapView extends ConsumerStatefulWidget {
  const AutochessMapView({required this.i18n, required this.detail, super.key});

  final NexusI18n i18n;
  final StageDetail detail;

  @override
  ConsumerState<AutochessMapView> createState() => _AutochessMapViewState();
}

class _AutochessMapViewState extends ConsumerState<AutochessMapView> {
  /// The narrowest tile that can still be told apart. A map of several
  /// fields has over fifty columns: it scrolls sideways on a phone.
  static const _minCell = 14.0;
  static const _maxCell = 40.0;

  late StageDetail _map;
  late List<GridPosition> _gaps;
  final _scroll = ScrollController();

  /// Whether a map wider than the page is made to fit into it.
  bool _whole = false;
  String? _picked;

  @override
  void initState() {
    super.initState();
    _crop();
  }

  @override
  void didUpdateWidget(AutochessMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.detail, widget.detail)) {
      _crop();
    }
  }

  void _crop() {
    _map = autochessMapOf(widget.detail);
    _gaps = autochessGapsOf(_map.map);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final legend = [
      for (final entry in stageLegend(
        _map,
        ref.watch(regionReferenceProvider).valueOrNull ??
            const RegionReference(),
        ahead: ref.watch(includeUnreleasedProvider)
            ? ref.watch(previewDevicesProvider).valueOrNull
            : null,
      ))
        if (entry.listed) entry,
    ];
    final picked = legend.where((entry) => entry.key == _picked).firstOrNull;
    final map = _map.map;
    return LayoutBuilder(
      builder: (context, constraints) {
        final fitting = map.width == 0
            ? 0.0
            : math.min(_maxCell, (constraints.maxWidth - 4) / map.width);
        final tooWide = fitting < _minCell;
        final geometry = StageMapGeometry(
          rows: map.height,
          cols: map.width,
          cell: tooWide && !_whole ? _minCell : fitting,
        );
        Widget picture = SizedBox.fromSize(
          size: geometry.size,
          child: CustomPaint(
            painter: StageMapPainter(
              detail: _map,
              enemies: const [],
              lane: null,
              laneNumbers: const {},
              overlays: [
                if (_gaps.isNotEmpty) AutochessGapOverlay(_gaps),
                StageLegendOverlay(
                  tiles: [
                    for (final entry in legend)
                      if (!entry.isDevice) ...entry.positions,
                  ],
                  picked: picked?.positions ?? const [],
                ),
              ],
            ),
          ),
        );
        if (tooWide && !_whole) {
          picture = Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 12),
              child: picture,
            ),
          );
        }
        final info = _legend(i18n, legend, picked);
        final wide =
            !tooWide && constraints.maxWidth - geometry.size.width > 300;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            if (tooWide)
              RdButton(
                key: const ValueKey('autochess-map-zoom'),
                label: i18n.t(
                  _whole
                      ? 'autochess_deck.maps.zoomIn'
                      : 'autochess_deck.maps.zoomOut',
                ),
                icon: _whole ? Icons.zoom_in : Icons.zoom_out_map,
                height: 40,
                onPressed: () => setState(() => _whole = !_whole),
              ),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 20,
                children: [picture, Expanded(child: info)],
              )
            else ...[
              Semantics(
                label: i18n.t('autochess.page.maps'),
                image: true,
                child: picture,
              ),
              info,
            ],
          ],
        );
      },
    );
  }

  Widget _legend(
    NexusI18n i18n,
    List<StageLegendEntry> entries,
    StageLegendEntry? picked,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              for (final (name, color, border) in const [
                ('ground', StageMapPainter.ground, null),
                ('highland', StageMapPainter.highland, null),
                ('blocked', StageMapPainter.forbidden, null),
                ('gate', StageMapPainter.gateFill, RdColors.danger),
                ('goal', StageMapPainter.goalFill, RdColors.accent),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: border ?? RdColors.border),
                      ),
                    ),
                    Text(i18n.t('stages.legend.$name'), style: RdText.small),
                  ],
                ),
            ],
          ),
          if (entries.isNotEmpty) ...[
            Text(i18n.t('stages.legend.special'), style: RdText.sectionTitle),
            Text(i18n.t('stages.legend.hint'), style: RdText.small),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in entries)
                  RdChip(
                    key: ValueKey('autochess-tile-${entry.key}'),
                    label: '${entry.name} ×${entry.positions.length}',
                    leading: StageLegendSwatch(isDevice: entry.isDevice),
                    selected: entry.key == picked?.key,
                    onPressed: () => setState(
                      () =>
                          _picked = entry.key == picked?.key ? null : entry.key,
                    ),
                  ),
              ],
            ),
          ],
          if (picked != null)
            RdInset(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(picked.name, style: RdText.sectionTitle),
                      if (picked.source case final source?)
                        UnreleasedBadge(
                          label: unreleasedLabel(i18n, source),
                          small: true,
                        ),
                    ],
                  ),
                  Text.rich(
                    picked.description.isEmpty
                        ? TextSpan(
                            text: i18n.t('autochess_deck.maps.noText'),
                            style: RdText.muted,
                          )
                        : stageTextSpan(
                            picked.description,
                            style: RdText.secondary
                                .copyWith(fontSize: 13, height: 1.5),
                          ),
                  ),
                ],
              ),
            ),
        ],
      );
}
