import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/crisis.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../stages/stages_screen.dart';
import 'crisis_contracts.dart';
import 'crisis_controller.dart';
import 'crisis_providers.dart';
import 'crisis_results.dart';
import 'crisis_tool.dart';
import 'crisis_widgets.dart';

/// `/tools/crisis/:stageId`: the contracts of a stage, and what the chosen
/// ones do. A link opens the stage of an unreleased season whatever the
/// preference on such content says; the list keeps to it.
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
    final data = ref.watch(crisisDataProvider).orLoading;
    final found = data.valueOrNull?.find(stageId);
    if (found == null) {
      return RdToolPage(
        title: i18n.t(crisisTool.titleKey),
        backTooltip: i18n.t('kit.back'),
        backFallback: crisisTool.path,
        child: CrisisDataState(data: data),
      );
    }
    final (season, stage) = found;
    return RdToolPage(
      title: stage.title,
      subtitle: i18n.t('crisis.season', {'number': season.number}),
      backTooltip: i18n.t('kit.back'),
      backFallback: crisisTool.path,
      scrollable: false,
      actions: [
        RdIconButton(
          key: const Key('crisis-map'),
          icon: Icons.map_outlined,
          tooltip: i18n.t('crisis.map'),
          onPressed: () => context.push(crisisMapPath(stage.id)),
        ),
        CrisisHelpButton(i18n: i18n),
      ],
      child: _StageView(
        key: ValueKey(stage.id),
        season: season,
        stage: stage,
      ),
    );
  }
}

enum _Tab { contracts, results }

class _StageView extends ConsumerStatefulWidget {
  const _StageView({required this.season, required this.stage, super.key});

  final HologramSeason season;
  final HologramStage stage;

  @override
  ConsumerState<_StageView> createState() => _StageViewState();
}

class _StageViewState extends ConsumerState<_StageView> {
  late final CrisisController _controller;
  var _tab = _Tab.contracts;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(crisisControllerProvider.notifier);
  }

  @override
  void dispose() {
    _controller.flush();
    super.dispose();
  }

  static const _gap = SizedBox(height: 14);
  static const _end = EdgeInsets.only(bottom: 24);

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final stage = widget.stage;
    final active = ref.watch(crisisControllerProvider).active(stage);
    // Only the results show it, and on a phone they go while the contracts
    // are open. Watched here, it stays loaded, and they come back where they
    // were scrolled to.
    ref.watch(crisisBattleProvider(stage.id));
    final contracts = [
      _Overview(season: widget.season, stage: stage),
      _gap,
      CrisisContracts(
        stage: stage,
        active: active,
        onToggle: (id) => _controller.toggle(stage, id),
      ),
    ];
    final results = CrisisResults(stage: stage, active: active);
    final score = CrisisScoreCard(
      season: widget.season,
      stage: stage,
      active: active,
      onReset: () => _controller.reset(stage),
    );

    if (context.rdLayout == RdLayout.expanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ListView(
              key: const PageStorageKey('crisis-contracts'),
              padding: _end,
              children: contracts,
            ),
          ),
          const SizedBox(width: 14),
          SizedBox(
            width: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                score,
                _gap,
                Expanded(
                  child: ListView(
                    key: const PageStorageKey('crisis-results'),
                    padding: _end,
                    children: [results],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdSegmented<_Tab>(
          semanticLabel: stage.title,
          segments: [
            RdSegment(
              _Tab.contracts,
              i18n.t('crisis.tab.contracts'),
              key: const Key('crisis-tab-contracts'),
            ),
            RdSegment(
              _Tab.results,
              i18n.t('crisis.tab.results'),
              key: const Key('crisis-tab-results'),
            ),
          ],
          selected: _tab,
          onChanged: (tab) => setState(() => _tab = tab),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: _tab == _Tab.contracts
              ? ListView(
                  key: const PageStorageKey('crisis-contracts'),
                  padding: _end,
                  children: contracts,
                )
              : ListView(
                  key: const PageStorageKey('crisis-results'),
                  padding: _end,
                  children: [results],
                ),
        ),
        score,
        const SizedBox(height: 10),
      ],
    );
  }
}

/// What the stage is: the one it is modelled on, whose texts these are, and
/// the game's description.
class _Overview extends ConsumerWidget {
  const _Overview({required this.season, required this.stage});

  final HologramSeason season;
  final HologramStage stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final source = season.source;
    final original = ref.watch(crisisLookupProvider).stages[stage.code];
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The page header cuts a long name on phones.
          if (context.rdLayout == RdLayout.compact) ...[
            RdHeading(stage.title, fontSize: 17),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source != null) CrisisSeasonLabel(season: season, i18n: i18n),
              Text(i18n.t('crisis.basedOn'), style: RdText.muted),
              if (original == null)
                Text(
                  [
                    stage.code,
                    if (stage.sourceZone.isNotEmpty) stage.sourceZone,
                  ].join(' · '),
                  style: RdText.body,
                )
              else
                RdChip(
                  key: const Key('crisis-original'),
                  label: '${stage.code} ${original.name}',
                  trailing: const Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: RdColors.text3,
                  ),
                  onPressed: () =>
                      context.push(StagesScreen.detailPath(original.stageId)),
                ),
            ],
          ),
          if (stage.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            CrisisText(stage.description),
          ],
          if (source != null) ...[
            const SizedBox(height: 10),
            Text(
              i18n.t(
                season.unreleased
                    ? 'crisis.unreleased.note'
                    : 'crisis.source.note',
                {'source': source.toUpperCase()},
              ),
              style: RdText.caption,
            ),
          ],
        ],
      ),
    );
  }
}
