import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'operator_outfits.dart';
import 'skins_providers.dart';
import 'skins_tool.dart';

/// `/tools/skins?operator=`: every art of one operator.
class SkinsOperatorScreen extends ConsumerWidget {
  const SkinsOperatorScreen({required this.operatorId, super.key});

  final String operatorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final operators = ref.watch(skinOperatorsProvider);
    final operator = operators.valueOrNull?[operatorId];
    // The id only stands in for a name that is not going to come.
    final name = operator?.name ??
        (operators.isLoading ? i18n.t('skins.tool.title') : operatorId);
    return RdToolPage(
      title: name,
      subtitle: i18n.t('skins.tool.title'),
      backTooltip: i18n.t('kit.back'),
      backFallback: skinsTool.path,
      actions: [
        if (operator != null)
          RdButton(
            label: i18n.t('skins.openOperator'),
            icon: Icons.person_outline,
            height: 40,
            onPressed: () => context.push('/operators/$operatorId'),
          ),
      ],
      child: OperatorOutfits(operatorId: operatorId, operatorName: name),
    );
  }
}
