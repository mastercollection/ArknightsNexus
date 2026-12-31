import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/workspace_navigation.dart';
import 'crisis_tool.dart';

enum CrisisTab { matrix, history }

/// Switches between the tool's two lists: the Holographic Combat Matrix and
/// the seasons of the Contingency Contract.
class CrisisTabs extends ConsumerWidget {
  const CrisisTabs({required this.current, super.key});

  final CrisisTab current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final segments = RdSegmented<CrisisTab>(
      selected: current,
      semanticLabel: i18n.t('crisis.tabs'),
      // The lists take each other's place: back leads out of both.
      onChanged: (tab) => openInWorkspace(
        context,
        switch (tab) {
          CrisisTab.matrix => crisisTool.path,
          CrisisTab.history => crisisHistoryPath,
        },
        paneOpen: true,
      ),
      segments: [
        RdSegment(
          CrisisTab.matrix,
          i18n.t(crisisTool.titleKey),
          key: const Key('crisis-tab-matrix'),
        ),
        RdSegment(
          CrisisTab.history,
          i18n.t('crisis.history.title'),
          key: const Key('crisis-tab-history'),
        ),
      ],
    );
    return context.rdLayout == RdLayout.compact
        ? segments
        : Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: segments,
            ),
          );
  }
}
