import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/operator_archive_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'sections/operator_files_section.dart';

/// Opens the story of [module] over the page: a sheet on phones, a dialog on
/// wide windows. The text is loaded when the sheet opens.
Future<void> showOperatorModuleStory(
  BuildContext context, {
  required OperatorModule module,
  required NexusI18n i18n,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 680,
    dialogMaxHeight: MediaQuery.sizeOf(context).height * 0.8,
    builder: (context) => RdSheetFrame(
      title: module.uniEquipName,
      closeLabel: i18n.t('common.close'),
      closeKey: const ValueKey('module-story-close'),
      child: _ModuleStory(module: module, i18n: i18n),
    ),
  );
}

class _ModuleStory extends ConsumerWidget {
  const _ModuleStory({required this.module, required this.i18n});

  final OperatorModule module;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = operatorModuleStoryProvider(
      (charId: module.charId, moduleId: module.uniEquipId),
    );
    return ref.watch(provider).when(
          skipLoadingOnRefresh: false,
          loading: () => RdToolLoading(i18n: i18n),
          error: (error, _) => ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(provider),
          ),
          data: (story) => story == null
              ? RdStatePanel(
                  kind: RdStateKind.empty,
                  title: i18n.t('rd.operators.detail2.story.empty'),
                )
              : Column(
                  key: const ValueKey('module-story'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    if (story.unreleasedSource case final source?)
                      OperatorTextSourceNote(i18n: i18n, source: source),
                    OperatorGameText(
                      story.text,
                      source: story.unreleasedSource,
                    ),
                  ],
                ),
        );
  }
}
