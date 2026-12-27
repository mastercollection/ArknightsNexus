import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/crisis.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/hologram_rules.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_widgets.dart';
import '../shared/region_async.dart';
import 'crisis_controller.dart';
import 'crisis_providers.dart';
import 'crisis_tabs.dart';
import 'crisis_tool.dart';
import 'crisis_widgets.dart';

/// `/tools/crisis`: the seasons of the Holographic Combat Matrix with their
/// stages and medals, newest first.
class CrisisScreen extends ConsumerStatefulWidget {
  const CrisisScreen({this.seasonId, super.key});

  static const routeName = 'crisis';

  /// The season the list opens at; one it does not show changes nothing.
  final String? seasonId;

  @override
  ConsumerState<CrisisScreen> createState() => _CrisisScreenState();
}

class _CrisisScreenState extends ConsumerState<CrisisScreen> {
  final _target = GlobalKey();

  /// The season that was scrolled to: the reader scrolls on from there.
  String? _shown;

  @override
  void didUpdateWidget(CrisisScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seasonId != widget.seasonId) {
      _shown = null;
    }
  }

  void _showSeason() {
    final id = widget.seasonId;
    if (id == null || _shown == id) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _target.currentContext;
      if (context != null && _shown != id) {
        _shown = id;
        unawaited(Scrollable.ensureVisible(context));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(crisisDataProvider).orLoading;
    final seasons = ref.watch(crisisSeasonsProvider);
    _showSeason();
    return RdToolPage(
      title: i18n.t(crisisTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      headerBottom: const CrisisTabs(current: CrisisTab.matrix),
      actions: [CrisisHelpButton(i18n: i18n)],
      child: !data.hasValue
          ? CrisisDataState(data: data)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, season) in seasons.indexed) ...[
                  if (index > 0) const SizedBox(height: 14),
                  _Season(
                    key: season.id == widget.seasonId ? _target : null,
                    season: season,
                  ),
                ],
              ],
            ),
    );
  }
}

class _Season extends ConsumerWidget {
  const _Season({required this.season, super.key});

  final HologramSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final source = season.source;
    final main = [
      for (final medal in season.medals)
        if (medal.stageId == null) medal,
    ];
    return EventSection(
      title: i18n.t('crisis.season', {'number': season.number}),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (source != null) CrisisSeasonLabel(season: season, i18n: i18n),
              if (season.start > 0)
                Text(
                  i18n.t(
                    'crisis.season.start',
                    {'date': crisisSeasonDate(season.start, season.source)},
                  ),
                  style: RdText.muted,
                ),
            ],
          ),
          if (source != null) ...[
            const SizedBox(height: 8),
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
          const SizedBox(height: 14),
          RdAutoGrid(
            minTileWidth: 260,
            maxColumns: 4,
            equalHeight: true,
            children: [
              for (final stage in season.stages) _StageTile(stage: stage),
            ],
          ),
          if (season.medals.isNotEmpty) ...[
            const SizedBox(height: 18),
            RdHeading(i18n.t('crisis.medals'), fontSize: 14),
            const SizedBox(height: 10),
            for (final medal in main) ...[
              _MedalBox(
                name: medal.name,
                conditions: [_seasonMedalCondition(i18n, medal)],
                description: medal.description,
              ),
              const SizedBox(height: 10),
            ],
            RdAutoGrid(
              minTileWidth: 260,
              maxColumns: 4,
              equalHeight: true,
              gap: 10,
              children: [
                for (final stage in season.stages)
                  if (season.medalsOf(stage.id) case [final first, ...]) ...[
                    _MedalBox(
                      name: first.name,
                      conditions: [
                        for (final medal in season.medalsOf(stage.id))
                          medal.obtain,
                      ],
                      description: first.description,
                    ),
                  ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The game shows this medal without a word on how to get it; its table
  /// lists the medals that have to be there first.
  String _seasonMedalCondition(NexusI18n i18n, HologramMedal medal) {
    final scores = {
      for (final other in season.medals)
        if (medal.needs.contains(other.id)) other.score,
    };
    return scores.length == 1 && scores.single != null
        ? i18n.t('crisis.medal.season', {
            'count': medal.needs.length,
            'score': scores.single,
          })
        : '';
  }
}

class _StageTile extends ConsumerWidget {
  const _StageTile({required this.stage});

  final HologramStage stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final score = hologramScore(
      ref.watch(crisisControllerProvider).active(stage),
    );
    return Material(
      color: RdColors.surface3,
      borderRadius: BorderRadius.circular(RdRadii.inner),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('crisis-stage-${stage.id}'),
        onTap: () => context.push(crisisStagePath(stage.id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(stage.title, style: RdText.sectionTitle),
                    const SizedBox(height: 4),
                    CrisisSourceStage(stage: stage),
                    if (score > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        i18n.t('crisis.chosenScore', {'score': score}),
                        style: RdText.small.copyWith(
                          color: RdColors.accentHover,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.chevron_right, size: 20, color: RdColors.text3),
            ],
          ),
        ),
      ),
    );
  }
}

/// `7-18 애국자의 죽음`: the stage a matrix stage is modelled on, by the
/// region's own name; the code alone when its stage list lacks it.
class CrisisSourceStage extends ConsumerWidget {
  const CrisisSourceStage({required this.stage, super.key});

  final HologramStage stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(crisisLookupProvider).stages[stage.code]?.name;
    return Text(
      name == null ? stage.code : '${stage.code} $name',
      style: RdText.muted,
    );
  }
}

class _MedalBox extends StatelessWidget {
  const _MedalBox({
    required this.name,
    required this.conditions,
    required this.description,
  });

  final String name;
  final List<String> conditions;
  final String description;

  @override
  Widget build(BuildContext context) => RdInset(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.military_tech_outlined,
                    size: 18,
                    color: RdColors.rarity,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    name,
                    style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            for (final condition in conditions)
              if (condition.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  condition,
                  style: const TextStyle(fontSize: 13, color: RdColors.text2),
                ),
              ],
            if (description.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(description, style: RdText.small.copyWith(height: 1.5)),
            ],
          ],
        ),
      );
}
