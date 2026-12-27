import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'skin_planner_tool.dart';

/// `/tools/skin-planner`: a placeholder that W3-SKINPLAN replaces.
class SkinPlannerScreen extends ConsumerWidget {
  const SkinPlannerScreen({super.key});

  static const routeName = 'skin-planner';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(skinPlannerTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      child: RdToolLoading(i18n: i18n),
    );
  }
}
