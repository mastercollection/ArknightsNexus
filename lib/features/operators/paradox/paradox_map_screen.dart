import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_async.dart';
import '../../stages/stage_detail_body.dart';
import '../sections/operator_files_section.dart' show OperatorTextSourceNote;
import 'operator_extras_providers.dart';
import 'paradox_squad_card.dart';

/// `/operators/:operatorId/paradox`: the operator's Paradox Simulation in
/// the shared stage view, with the operators the level gives above it. The
/// level is in no stage table, so there are no rewards and no sanity cost;
/// those are on the operator's page.
class ParadoxMapScreen extends ConsumerWidget {
  const ParadoxMapScreen({required this.operatorId, super.key});

  static const routeName = 'operator-paradox';

  final String operatorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final view = ref.watch(operatorExtrasProvider(operatorId));
    final fallback = '/operators/${Uri.encodeComponent(operatorId)}';
    if (view.valueOrNull case (:final owner, extras: final extras?)) {
      if (extras.paradox case final paradox?) {
        // One failure and one retry for the page: the squad and the map
        // are read from the same file. That there is no such file is the
        // stage view's to say.
        final squad = ref.watch(paradoxSquadProvider(owner.id)).orLoading;
        if (squad.valueOrNull == null &&
            squad.hasError &&
            squad.error is! MissingLevelFailure) {
          return RdToolPage(
            title: paradox.name,
            backTooltip: i18n.t('kit.back'),
            backFallback: fallback,
            child: ToolFailureView(
              i18n: i18n,
              error: squad.error!,
              onRetry: () => ref.invalidate(paradoxSquadOfProvider),
            ),
          );
        }
        return ToolBackScope(
          fallback: fallback,
          child: Scaffold(
            backgroundColor: RdColors.bg,
            body: StageDetailBody(
              source: LevelSource(paradoxLevelRef(paradox)),
              onBack: () => toolBack(context, fallback: fallback),
              lead: switch (paradox.unreleasedSource) {
                null => ParadoxSquadCard(operatorId: owner.id),
                final source => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      OperatorTextSourceNote(i18n: i18n, source: source),
                      ParadoxSquadCard(operatorId: owner.id),
                    ],
                  ),
              },
            ),
          ),
        );
      }
    }
    return RdToolPage(
      title: i18n.t('rd.operators.detail2.sections.paradox'),
      backTooltip: i18n.t('kit.back'),
      backFallback: fallback,
      child: view.when(
        skipLoadingOnReload: true,
        loading: () => RdToolLoading(i18n: i18n),
        error: (error, _) => ToolFailureView(
          i18n: i18n,
          error: error,
          onRetry: () => retryOperatorExtras(ref),
        ),
        data: (view) => ToolMissingView(
          title: i18n.t(
            view.extras == null
                ? 'rd.operators.detail2.extras.noData'
                : 'rd.operators.detail2.paradox.empty',
          ),
          label: i18n.t('rd.operators.detail2.paradox.toOperator'),
          path: fallback,
        ),
      ),
    );
  }
}

/// The map of an operator's Paradox Simulation.
String paradoxMapPath(String operatorId) =>
    '/operators/${Uri.encodeComponent(operatorId)}/paradox';
