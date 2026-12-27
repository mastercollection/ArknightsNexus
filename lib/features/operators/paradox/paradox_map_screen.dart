import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';

/// `/operators/:operatorId/paradox`: the map of the operator's Paradox
/// Simulation.
///
/// A stub, which says that there is no page and leads to the operator.
/// Nothing links to it yet.
class ParadoxMapScreen extends ConsumerWidget {
  const ParadoxMapScreen({required this.operatorId, super.key});

  static const routeName = 'operator-paradox';

  final String operatorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final path = '/operators/${Uri.encodeComponent(operatorId)}';
    return RdToolPage(
      title: i18n.t('shell.missing.title'),
      backTooltip: i18n.t('kit.back'),
      backFallback: path,
      child: ToolMissingView(
        title: i18n.t('shell.missing.message'),
        message: i18n.t('shell.missing.hint'),
        label: i18n.t(
          'shell.missing.open',
          {'page': i18n.t('shell.nav.operators')},
        ),
        path: path,
      ),
    );
  }
}

/// The map of an operator's Paradox Simulation.
String paradoxMapPath(String operatorId) =>
    '/operators/${Uri.encodeComponent(operatorId)}/paradox';
