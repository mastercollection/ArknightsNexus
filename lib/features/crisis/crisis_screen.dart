import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'crisis_tool.dart';

/// `/tools/crisis`: a placeholder that W3-CRISIS replaces.
class CrisisScreen extends ConsumerWidget {
  const CrisisScreen({super.key});

  static const routeName = 'crisis';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(crisisTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      child: RdToolLoading(i18n: i18n),
    );
  }
}
