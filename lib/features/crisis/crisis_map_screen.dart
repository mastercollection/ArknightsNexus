import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../stages/stage_detail_body.dart';
import 'crisis_providers.dart';
import 'crisis_tool.dart';
import 'crisis_widgets.dart';

/// `/tools/crisis/:stageId/map`: the level in the shared stage view. That
/// view adds up the enemies of every hidden group, whatever contract switches
/// it, which the notice says.
class CrisisMapScreen extends ConsumerWidget {
  const CrisisMapScreen({required this.stageId, super.key});

  static const routeName = 'crisis-map';

  final String stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(crisisDataProvider).orLoading;
    final fallback = crisisStagePath(stageId);
    if (data.valueOrNull?.find(stageId) case (final season, final stage)) {
      return Scaffold(
        backgroundColor: RdColors.bg,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: RdNotice(text: i18n.t('crisis.map.note')),
              ),
            ),
            Expanded(
              // The notice already keeps clear of the status bar.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: StageDetailBody(
                  source: LevelSource(crisisLevelRef(season, stage)),
                  onBack: () => toolBack(context, fallback: fallback),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return RdToolPage(
      title: i18n.t(crisisTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: fallback,
      child: CrisisDataState(data: data),
    );
  }
}
