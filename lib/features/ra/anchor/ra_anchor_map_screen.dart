import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/level_ref.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../stages/stage_detail_body.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

/// `/tools/ra/anchor/map/:mapId?stage=`: one map in the shared stage view.
class RaAnchorMapScreen extends ConsumerWidget {
  const RaAnchorMapScreen({required this.mapId, this.stageId, super.key});

  static const routeName = 'ra-anchor-map';

  final String mapId;
  final String? stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final index = ref.watch(raAnchorIndexProvider).valueOrNull;
    final levelId = index?.guide.maps[mapId];
    if (index == null || levelId == null) {
      return RaAnchorPage(
        title: (_) => i18n.t('ra_anchor.stage.maps'),
        backTab: RaAnchorTab.stages,
        builder: (_, __) => null,
      );
    }
    final stage = index.stage(stageId ?? '') ?? index.stageOfMap(mapId);
    final fallback = stage == null
        ? raAnchorTabPath(RaAnchorTab.stages)
        : raAnchorStagePath(stage.id);
    return ToolBackScope(
      fallback: fallback,
      child: Scaffold(
        backgroundColor: RdColors.bg,
        body: StageDetailBody(
          source: LevelSource(
            LevelRef(
              levelId: levelId,
              code: stage?.code,
              title: raAnchorMapName(i18n, index, mapId, stage?.id),
            ),
          ),
          onBack: () => toolBack(context, fallback: fallback),
        ),
      ),
    );
  }
}

/// `Map 3`: maps have no names, so a stage's are numbered in its order.
String raAnchorMapName(
  NexusI18n i18n,
  RaAnchorIndex index,
  String mapId,
  String? stageId,
) {
  final stage = index.stage(stageId ?? '');
  final place = stage == null ? -1 : index.mapsOf(stage).indexOf(mapId);
  return place < 0
      ? mapId
      : i18n.t('ra_anchor.stage.map', {'number': place + 1});
}
