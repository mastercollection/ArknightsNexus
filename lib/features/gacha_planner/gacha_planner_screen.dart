import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'gacha_planner_tool.dart';

/// `/tools/gacha-planner`: a placeholder that W3-GACHAPLAN replaces.
class GachaPlannerScreen extends ConsumerWidget {
  const GachaPlannerScreen({
    this.poolId,
    super.key,
  });

  static const routeName = 'gacha-planner';

  /// The banner a link named; null without one.
  final String? poolId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(gachaPlannerTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      child: RdToolLoading(i18n: i18n),
    );
  }
}
