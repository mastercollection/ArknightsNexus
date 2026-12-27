import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/operator.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/share_code.dart';
import '../../services/sim/sim_board.dart';
import '../../services/sim/sim_layout.dart';
import '../../services/sim/sim_loadout.dart';
import '../../services/sim/sim_saved_layouts.dart';
import '../../services/sim/sim_squad.dart';
import '../../ui/nexus_overlays.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../settings/settings_dialogs.dart';
import '../shared/region_snapshot_providers.dart';
import '../stages/stage_format.dart';
import '../stages/stage_map_geometry.dart';
import '../stages/stage_player.dart';
import '../stages/stage_providers.dart';
import 'sim_controller.dart';
import 'sim_dialogs.dart';
import 'sim_layouts.dart';
import 'sim_layouts_sheet.dart';
import 'sim_overlay.dart';
import 'sim_stage_state.dart';
import 'sim_tool.dart';

/// The layout of a link or a saved one, shown before anything of the user's
/// own board changes. Opening it completes the page with the stage's id.
class SimSharedScreen extends ConsumerStatefulWidget {
  const SimSharedScreen({required this.code, super.key});

  final String code;

  @override
  ConsumerState<SimSharedScreen> createState() => _SimSharedScreenState();
}

class _SimSharedScreenState extends ConsumerState<SimSharedScreen> {
  SimLayout? _layout;
  ShareCodeError? _error;

  /// What [_fit] was made of.
  (SimBoard, List<OperatorDetail>)? _source;
  SimLayoutFit? _fit;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(SimSharedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) {
      _decode();
    }
  }

  void _decode() {
    _layout = null;
    _error = null;
    _source = null;
    try {
      _layout = SimLayout.decode(widget.code);
    } on ShareCodeException catch (exception) {
      _error = exception.error;
    }
  }

  SimLayoutFit _fitted(SimBoard board, List<OperatorDetail> operators) {
    if (_source != (board, operators)) {
      _source = (board, operators);
      _fit = _layout!.fittedTo(
        board,
        {for (final operator in operators) operator.id: operator},
      );
    }
    return _fit!;
  }

  /// Whether opening [fit] would lose something of the user's.
  bool _replaces(SimLayoutFit fit) {
    final layout = fit.layout;
    final state = ref.read(simControllerProvider);
    final key = simBoardKey(ref.read(regionProvider).value, layout.stageId);
    final placements = state.boards[key] ?? const [];
    final drawings = state.drawings[key] ?? const [];
    final own = SimLayout.of(
      stageId: layout.stageId,
      squad: state.squad,
      units: ref.read(simUnitsProvider),
      placements: placements,
      drawings: drawings,
    );
    return !own.sameAs(layout) &&
        (state.squad.all.isNotEmpty ||
            placements.isNotEmpty ||
            drawings.isNotEmpty);
  }

  Future<void> _open(NexusI18n i18n, SimLayoutFit fit) async {
    if (_replaces(fit)) {
      final confirmed = await showSettingsConfirm(
        context: context,
        title: i18n.t('sim.shared.replace.title'),
        message: i18n.t('sim.shared.replace'),
        confirmText: i18n.t('sim.shared.open'),
        cancelText: i18n.t('sim.cancel'),
      );
      if (!confirmed || !mounted) {
        return;
      }
    }
    ref.read(simControllerProvider.notifier)
      ..openLayout(fit)
      ..flush();
    final stageId = fit.layout.stageId;
    if (context.canPop()) {
      context.pop(stageId);
    } else {
      context.go(simPath(stageId));
    }
  }

  void _save(NexusI18n i18n, StageSummary stage) {
    unawaited(
      showSimTextDialog(
        context,
        i18n: i18n,
        title: i18n.t('sim.shared.save'),
        hint: i18n.t('sim.layouts.name'),
        confirm: i18n.t('sim.layouts.save'),
        maxLength: simMaxLayoutName,
        initial: freeSimLayoutName(stage, ref.read(simLayoutsProvider)),
        onSubmit: (name) async {
          if (ref.read(simLayoutsProvider).has(name)) {
            return i18n.t('sim.layouts.nameTaken');
          }
          // The layout as it came: another region may have what this one
          // leaves out.
          final result = await ref
              .read(simLayoutsProvider.notifier)
              .save(name, widget.code);
          final problem = simLayoutsProblem(i18n, result);
          if (problem == null && mounted) {
            showNexusMessage(
              context,
              i18n.t('sim.layouts.saved', {'name': name}),
              type: NexusMessageType.success,
            );
          }
          return problem;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // Read in time for the name a save begins with.
    ref.watch(simLayoutsProvider);
    final layout = _layout;
    if (layout == null) {
      return _page(
        i18n,
        child: RdStatePanel(
          kind: RdStateKind.error,
          layout: RdStateLayout.left,
          title: i18n.t('sim.shared.unreadable'),
          message: simShareErrorText(i18n, _error!),
          action: RdButton(
            label: i18n.t('sim.pick'),
            onPressed: () => context.go(simTool.path),
          ),
        ),
      );
    }
    final found = watchSimStage(
      ref,
      i18n,
      layout.stageId,
      missing: RdStatePanel(
        kind: RdStateKind.empty,
        layout: RdStateLayout.left,
        title: i18n.t('sim.shared.noStage'),
        message: i18n.t('sim.shared.noStage.hint', {'stage': layout.stageId}),
        action: RdButton(
          label: i18n.t('sim.pick'),
          onPressed: () => context.go(simTool.path),
        ),
      ),
    );
    final snapshot = ref.watch(regionSnapshotProvider).valueOrNull;
    final battle = found.battle;
    final stage = found.stage;
    return _page(
      i18n,
      stage: stage,
      child: found.instead ??
          (battle == null || stage == null || snapshot == null
              ? RdToolLoading(i18n: i18n)
              : _preview(
                  i18n,
                  stage,
                  battle.detail,
                  _fitted(battle.board, snapshot.operators),
                )),
    );
  }

  Widget _page(
    NexusI18n i18n, {
    required Widget child,
    StageSummary? stage,
  }) =>
      RdToolPage(
        title: stage == null
            ? i18n.t('sim.shared.title')
            : '${stage.code} ${stage.name}',
        subtitle: [
          i18n.t('sim.shared.title'),
          if (stage != null)
            if (ref.watch(stageZoneNamesProvider).headingOf(stage)
                case final zone?)
              zone,
        ].join(' · '),
        backTooltip: i18n.t('kit.back'),
        backFallback: simTool.path,
        child: child,
      );

  Widget _preview(
    NexusI18n i18n,
    StageSummary stage,
    StageDetail detail,
    SimLayoutFit fit,
  ) {
    final buttons = Row(
      spacing: 8,
      children: [
        Expanded(
          child: RdButton(
            key: const Key('sim-shared-open'),
            label: i18n.t('sim.shared.open'),
            icon: Icons.grid_on_outlined,
            variant: RdButtonVariant.primary,
            expand: true,
            onPressed: () => unawaited(_open(i18n, fit)),
          ),
        ),
        Expanded(
          child: RdButton(
            key: const Key('sim-shared-save'),
            label: i18n.t('sim.layouts.save'),
            icon: Icons.save_outlined,
            variant: RdButtonVariant.tonal,
            expand: true,
            onPressed: () => _save(i18n, stage),
          ),
        ),
      ],
    );
    final notices = [
      if (fit.leftOut > 0)
        RdNotice(
          key: const Key('sim-shared-left-out'),
          text: i18n.t('sim.shared.leftOut', {'count': fit.leftOut}),
          tone: RdNoticeTone.warn,
        ),
      if (fit.retrained > 0)
        RdNotice(
          key: const Key('sim-shared-retrained'),
          text: i18n.t('sim.shared.retrained', {'count': fit.retrained}),
          tone: RdNoticeTone.warn,
        ),
    ];
    final layout = fit.layout;
    final map = Semantics(
      image: true,
      label: [
        '${stage.code} ${stage.name}',
        i18n.t('sim.layouts.units', {'count': layout.placements.length}),
        i18n.t('sim.layouts.drawings', {'count': layout.drawings.length}),
      ].join(', '),
      child: SimLayoutPicture(detail: detail, fit: fit),
    );
    final squad = _SharedSquad(i18n: i18n, fit: fit);
    const gap = SizedBox(height: 14);
    final hint = Text(i18n.t('sim.shared.hint'), style: RdText.small);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buttons,
              const SizedBox(height: 8),
              hint,
              gap,
              for (final notice in notices) ...[notice, gap],
              map,
              const SizedBox(height: 18),
              squad,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: map),
            const SizedBox(width: 24),
            SizedBox(
              width: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  buttons,
                  const SizedBox(height: 8),
                  hint,
                  gap,
                  for (final notice in notices) ...[notice, gap],
                  RdCard(padding: const EdgeInsets.all(14), child: squad),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A layout on its map, without enemies and without a way to change it.
class SimLayoutPicture extends StatelessWidget {
  const SimLayoutPicture({
    required this.detail,
    required this.fit,
    super.key,
  });

  final StageDetail detail;
  final SimLayoutFit fit;

  @override
  Widget build(BuildContext context) {
    final map = detail.map;
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = StageMapGeometry(
          rows: map.height,
          cols: map.width,
          cell: map.width == 0
              ? 0
              : math.min(56, (constraints.maxWidth - 4) / map.width),
        );
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox.fromSize(
            size: geometry.size,
            child: CustomPaint(
              painter: StageMapPainter(
                detail: detail,
                enemies: const [],
                lane: null,
                laneNumbers: {
                  for (final (rank, lane) in laneOrder(detail.lanes).indexed)
                    lane: rank + 1,
                },
                overlays: [
                  SimOverlay(
                    units: [
                      for (final placement in fit.layout.placements)
                        SimMapUnit(
                          operatorId: placement.operatorId,
                          name: fit.units[placement.operatorId]!.operator.name,
                          tile: placement.tile,
                          facing: placement.facing,
                        ),
                    ],
                    drawings: fit.layout.drawings,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The squad of a layout with its training.
class _SharedSquad extends StatelessWidget {
  const _SharedSquad({required this.i18n, required this.fit});

  final NexusI18n i18n;
  final SimLayoutFit fit;

  @override
  Widget build(BuildContext context) {
    final squad = fit.layout.squad;
    final placed = {
      for (final placement in fit.layout.placements) placement.operatorId,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdHeading(
          i18n.t('sim.shared.squad', {'count': squad.all.length}),
        ),
        const SizedBox(height: 10),
        if (squad.all.isEmpty)
          Text(i18n.t('sim.shared.noSquad'), style: RdText.muted),
        for (final member in squad.all)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _row(
              member,
              support: identical(member, squad.support),
              placed: placed.contains(member.operatorId),
            ),
          ),
      ],
    );
  }

  Widget _row(SimMember member, {required bool support, required bool placed}) {
    final unit = fit.units[member.operatorId]!;
    return Row(
      children: [
        RdPortrait(
          charId: unit.id,
          name: unit.operator.name,
          size: 40,
          radius: RdRadii.chip,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    unit.operator.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (unit.operator.unreleasedSource case final source?)
                    UnreleasedBadge(label: unreleasedLabel(i18n, source)),
                ],
              ),
              const SizedBox(height: 1),
              Text(
                simTrainingText(i18n, unit.operator, unit.loadout),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RdText.small,
              ),
            ],
          ),
        ),
        if (support) ...[
          const SizedBox(width: 6),
          RdPill(
            label: i18n.t('sim.support.short'),
            color: RdColors.accentSoft,
            textColor: RdColors.accentText,
          ),
        ],
        if (placed) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: i18n.t('sim.onMap'),
            child: const Icon(
              Icons.place,
              size: 18,
              color: RdColors.success,
            ),
          ),
        ],
      ],
    );
  }
}

/// `Elite 2 · Skill 3, Mastery 3 · Module X 3`.
String simTrainingText(
  NexusI18n i18n,
  OperatorDetail operator,
  SimLoadout loadout,
) {
  final level = loadout.skillLevel;
  final module = operator.modules
      .where((module) => module.uniEquipId == loadout.moduleId)
      .firstOrNull;
  return [
    '${i18n.t('sim.elite')} ${loadout.elite}',
    if (loadout.skill case final skill?)
      '${i18n.t('sim.skill')} ${skill + 1} '
          '(${level <= 7 ? 'Lv.$level' : i18n.t('sim.mastery', {
                  'level': level - 7,
                })})',
    if (module != null)
      '${i18n.t('sim.module')} ${module.typeName2} ${loadout.moduleStage}',
  ].join(' · ');
}
