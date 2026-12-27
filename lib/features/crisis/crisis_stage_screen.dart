import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'crisis_tool.dart';

/// `/tools/crisis/:stageId`: a placeholder that W3-CRISIS replaces.
class CrisisStageScreen extends ConsumerWidget {
  const CrisisStageScreen({
    required this.stageId,
    super.key,
  });

  static const routeName = 'crisis-stage';

  final String stageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(crisisTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: crisisTool.path,
      child: RdToolLoading(i18n: i18n),
    );
  }
}
