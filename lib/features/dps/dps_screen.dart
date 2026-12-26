import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/dps/dps_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'dps_chart.dart';
import 'dps_controller.dart';
import 'dps_enemy_panel.dart';
import 'dps_format.dart';
import 'dps_loadouts.dart';
import 'dps_results.dart';
import 'dps_tool.dart';

/// The DPS calculator: the enemy and the operators on one side, what each of
/// their skills does to it on the other.
///
/// With [operatorId] (the link of an operator's page) that operator is
/// added, unless it is there already, and its settings are open.
class DpsScreen extends ConsumerStatefulWidget {
  const DpsScreen({this.operatorId, super.key});

  static const routeName = 'dps';

  final String? operatorId;

  @override
  ConsumerState<DpsScreen> createState() => _DpsScreenState();
}

class _DpsScreenState extends ConsumerState<DpsScreen> {
  /// The operator whose link this page already followed.
  String? _linked;

  /// The name of a linked operator without numbers.
  String? _refused;

  /// Which half a narrow window shows.
  bool _showResults = false;

  void _followLink() {
    final operatorId = widget.operatorId?.trim() ?? '';
    if (operatorId.isEmpty || _linked == operatorId) {
      return;
    }
    _linked = operatorId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_openLinked(operatorId));
      }
    });
  }

  Future<void> _openLinked(String operatorId) async {
    final controller = ref.read(dpsControllerProvider);
    final present = controller.loadouts
        .where((loadout) => loadout.operatorId == operatorId)
        .firstOrNull;
    if (present != null) {
      controller.setOpen(present.id);
      return;
    }
    final refused = await controller.addOperators([operatorId], openLast: true);
    if (!mounted) {
      return;
    }
    if (refused.isEmpty) {
      setState(() => _refused = null);
      return;
    }
    final detail = await ref
        .read(operatorServiceProvider)
        .getOperatorDetail(ref.read(regionProvider), operatorId);
    if (mounted) {
      setState(() => _refused = detail?.name ?? operatorId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final loaded = ref.watch(dpsControllerProvider.select((c) => c.isLoaded));
    if (loaded) {
      _followLink();
    }
    final expanded = context.rdLayout == RdLayout.expanded;

    final refused = _refused;
    final setup = [
      if (refused != null) ...[
        RdNotice(
          text: i18n.t('dps.list.refused', {'names': refused}),
          tone: RdNoticeTone.warn,
        ),
        const SizedBox(height: 12),
      ],
      const DpsEnemyPanel(),
      const SizedBox(height: 20),
      const DpsLoadoutList(),
    ];

    final Widget body;
    if (!loaded) {
      body = Align(
        alignment: Alignment.topCenter,
        child: RdToolLoading(i18n: i18n),
      );
    } else if (expanded) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 400,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: setup,
              ),
            ),
          ),
          const SizedBox(width: 20),
          const Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(bottom: 24),
              child: _Results(showEnemy: false),
            ),
          ),
        ],
      );
    } else {
      body = IndexedStack(
        index: _showResults ? 1 : 0,
        sizing: StackFit.expand,
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: setup,
            ),
          ),
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 24),
            child: _Results(
              onEditEnemy: () => setState(() => _showResults = false),
            ),
          ),
        ],
      );
    }

    return RdToolPage(
      title: i18n.t(dpsTool.titleKey),
      subtitle: i18n.t(dpsTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      scrollable: false,
      actions: [
        RdPill(
          label: i18n.t('dps.estimate'),
          color: RdColors.warningFill,
          textColor: RdColors.warningText,
        ),
      ],
      headerBottom: expanded
          ? null
          : RdSegmented<bool>(
              selected: _showResults,
              onChanged: (results) => setState(() => _showResults = results),
              segments: [
                RdSegment(
                  false,
                  i18n.t('dps.tab.setup'),
                  key: const Key('dps-tab-setup'),
                ),
                RdSegment(
                  true,
                  i18n.t('dps.tab.results'),
                  key: const Key('dps-tab-results'),
                ),
              ],
            ),
      child: body,
    );
  }
}

/// The estimate note, the rows, the chart and what the numbers count.
class _Results extends ConsumerStatefulWidget {
  const _Results({this.showEnemy = true, this.onEditEnemy});

  /// Repeats the enemy where its panel is not in view.
  final bool showEnemy;
  final VoidCallback? onEditEnemy;

  @override
  ConsumerState<_Results> createState() => _ResultsState();
}

class _ResultsState extends ConsumerState<_Results> {
  final _scope = GlobalKey();

  void _showScope() {
    final target = _scope.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final enemy = ref.watch(dpsControllerProvider.select((c) => c.enemy));
    final hasRows = ref.watch(
      dpsEntriesProvider
          .select((entries) => entries.any((entry) => entry.rows.isNotEmpty)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdInset(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 18, color: RdColors.text2),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  i18n.t('dps.estimate.note'),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: RdColors.text2,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              RdButton(
                key: const Key('dps-scope-link'),
                label: i18n.t('dps.estimate.more'),
                height: 40,
                variant: RdButtonVariant.ghost,
                onPressed: _showScope,
              ),
            ],
          ),
        ),
        if (widget.showEnemy) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  i18n.t(
                    'dps.results.against',
                    {
                      'def': '${i18n.t('stages.col.def')} '
                          '${formatWholeNumber(enemy.defense)}',
                      'res': '${i18n.t('stages.col.res')} '
                          '${enemy.resistance}',
                      'hp': '${i18n.t('stages.col.hp')} '
                          '${formatWholeNumber(enemy.hp)}',
                      'count': '${i18n.t('dps.enemy.count')} ${enemy.count}',
                    },
                  ),
                  style: RdText.muted,
                ),
              ),
              const SizedBox(width: 8),
              RdIconButton(
                key: const Key('dps-edit-enemy'),
                icon: Icons.tune,
                tooltip: i18n.t('dps.results.editEnemy'),
                onPressed: widget.onEditEnemy,
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        const DpsResults(),
        if (hasRows) ...[
          const SizedBox(height: 16),
          const DpsChart(),
        ],
        const SizedBox(height: 16),
        KeyedSubtree(key: _scope, child: DpsScopeNote(i18n: i18n)),
      ],
    );
  }
}

/// What each number is, what it counts and what it leaves out.
class DpsScopeNote extends StatelessWidget {
  const DpsScopeNote({required this.i18n, super.key});

  final NexusI18n i18n;

  static const _points = [
    'counted',
    'leftOut',
    'partial',
    'enemies',
    'timing',
    'damage',
    'buildUp',
    'trust',
  ];

  @override
  Widget build(BuildContext context) {
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('dps.scope.title')),
          for (final text in [
            for (final metric in DpsMetric.values)
              '${dpsMetricLabel(i18n, metric)}: '
                  '${i18n.t('dps.metric.${metric.name}.hint')}',
            for (final point in _points) i18n.t('dps.scope.$point'),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '· ',
                    style: TextStyle(fontSize: 13, color: RdColors.text3),
                  ),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: RdColors.text2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
