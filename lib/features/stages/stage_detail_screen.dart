import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'stage_detail_body.dart';
import 'stages_screen.dart';

/// One stage: its briefing and rewards, the map with the enemies' routes and
/// a playback of the spawn schedule, and the enemies' stats. The page is
/// [StageDetailBody]; this route adds where its buttons lead.
class StageDetailScreen extends StatelessWidget {
  const StageDetailScreen({required this.stageId, super.key});

  static const routeName = 'stage-detail';

  final String stageId;

  @override
  Widget build(BuildContext context) {
    return StageDetailBody(
      source: StageSource(stageId),
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/stages');
        }
      },
      onVariant: (stageId) => context.replace(StagesScreen.detailPath(stageId)),
    );
  }
}
