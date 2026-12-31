import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'sim_controller.dart';

/// A stage as a page of the simulator finds it: [stage] once the list is
/// there, [battle] once the map is, and until then (or for good) what to
/// show [instead]. Exactly one of [battle] and [instead] is set.
typedef SimStageState = ({
  StageSummary? stage,
  SimStage? battle,
  Widget? instead,
});

/// Watches the stage [stageId] of the selected region, and the stored squad:
/// without it nothing can be shown on the map. [missing] is for a stage the
/// region does not have.
SimStageState watchSimStage(
  WidgetRef ref,
  NexusI18n i18n,
  String stageId, {
  required Widget missing,
}) {
  final stages = ref.watch(simStagesProvider);
  final squadRead = ref.watch(simControllerProvider.select((s) => s.loaded));
  final stage = stages.valueOrNull
      ?.where((stage) => stage.stageId == stageId)
      .firstOrNull;
  SimStageState instead(Widget widget) =>
      (stage: stage, battle: null, instead: widget);

  if (stages.hasError && !stages.isLoading) {
    return instead(
      _failed(
        i18n,
        title: i18n.t('stages.loadFailed'),
        error: stages.error!,
        onRetry: () => ref.invalidate(simStagesOfProvider),
      ),
    );
  }
  if (!stages.hasValue || !squadRead) {
    return instead(RdToolLoading(i18n: i18n));
  }
  if (stage == null) {
    return instead(missing);
  }
  if (stage.levelId == null) {
    return instead(RdNotice(text: i18n.t('stages.storyOnly')));
  }
  final battle = ref.watch(simStageProvider(stageId));
  if (battle.hasError && !battle.isLoading) {
    return instead(
      battle.error is MissingLevelFailure
          ? RdNotice(text: i18n.t('stages.noLevel'))
          : _failed(
              i18n,
              title: i18n.t('stages.levelFailed'),
              error: battle.error!,
              onRetry: () => ref.invalidate(simStageOfProvider),
            ),
    );
  }
  final value = battle.valueOrNull;
  return value == null
      ? instead(RdToolLoading(i18n: i18n))
      : (stage: stage, battle: value, instead: null);
}

Widget _failed(
  NexusI18n i18n, {
  required String title,
  required Object error,
  required VoidCallback onRetry,
}) =>
    RdStatePanel(
      kind: RdStateKind.error,
      layout: RdStateLayout.left,
      title: title,
      message: failureText(i18n, error),
      action: RdButton(label: i18n.t('stages.retry'), onPressed: onRetry),
    );
