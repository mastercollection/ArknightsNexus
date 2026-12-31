import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_anchor.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_anchor_index.dart';
import 'ra_anchor_paths.dart';
import 'ra_anchor_providers.dart';
import 'ra_anchor_widgets.dart';

const raAnchorMeritKindFilter = 'merit';

/// The tech tree on the game's own grid, and the achievements.
class RaAnchorPlansTab extends ConsumerWidget {
  const RaAnchorPlansTab({required this.index, super.key});

  final RaAnchorIndex index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final query = ref.watch(raAnchorQueryProvider);
    final guide = index.guide;
    final plans = index.search(guide.plans, query);
    final merits = index.search(guide.merits, query);
    final kind = ref.watch(raAnchorFilterProvider(raAnchorMeritKindFilter));
    final shown = [
      for (final merit in merits)
        if (kind == null || merit.kind == kind) merit,
    ];
    final branches = {for (final plan in guide.plans) plan.branch};
    final notice = [
      if (raAnchorSourceNotice(i18n, guide) case final notice?) notice,
    ];
    final total = guide.plans.fold(0, (sum, plan) => sum + plan.cost);
    return RaAnchorSections(
      tab: RaAnchorTab.plans,
      sections: [
        RaAnchorSectionView(
          id: 'tree',
          title: i18n.t('ra_anchor.plans.tree'),
          count: plans.length,
          builder: () => RaAnchorList(
            name: 'plans',
            i18n: i18n,
            leading: [
              ...notice,
              if (query.trim().isEmpty)
                Text(
                  i18n.t('ra_anchor.plans.total', {'count': total}),
                  style: RdText.caption,
                ),
            ],
            groups: [
              for (final branch in branches)
                // A search breaks the tree up: it lists what it found.
                if (query.trim().isEmpty)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'branch', branch),
                    count: 1,
                    total: guide.plans
                        .where((plan) => plan.branch == branch)
                        .length,
                    minTileWidth: double.infinity,
                    builder: (_) =>
                        _Tree(index: index, branch: branch, i18n: i18n),
                  )
                else if ([
                  for (final plan in plans)
                    if (plan.branch == branch) plan,
                ]
                    case final found)
                  RaAnchorGroup(
                    title: raAnchorLabel(i18n, 'branch', branch),
                    count: found.length,
                    builder: (place) => SizedBox(
                      height: _nodeHeight,
                      child: _PlanNode(
                        plan: found[place],
                        index: index,
                        i18n: i18n,
                      ),
                    ),
                  ),
            ],
          ),
        ),
        RaAnchorSectionView(
          id: 'merits',
          title: i18n.t('ra_anchor.plans.merits'),
          count: merits.length,
          builder: () => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RaAnchorFilterBar(
                filters: [
                  RaAnchorFilter(
                    name: raAnchorMeritKindFilter,
                    options: [
                      for (final kind in {
                        for (final merit in guide.merits) merit.kind,
                      })
                        (
                          value: kind,
                          label: raAnchorLabel(i18n, 'merit', kind),
                          count: merits
                              .where((merit) => merit.kind == kind)
                              .length,
                        ),
                    ],
                  ),
                ],
              ),
              Expanded(
                child: RaAnchorList(
                  name: 'merits-$kind',
                  i18n: i18n,
                  leading: notice,
                  groups: [
                    RaAnchorGroup(
                      count: shown.length,
                      minTileWidth: 360,
                      builder: (place) => _MeritCard(shown[place], i18n),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

const _nodeWidth = 172.0;
const _nodeHeight = 96.0;
const _columnGap = 34.0;
const _rowStep = _nodeHeight / 2 + 8;

/// One branch: a board that scrolls sideways. Columns and rows are the
/// table's; whether the game draws row 1 at the top or at the bottom is not
/// in it.
class _Tree extends StatelessWidget {
  const _Tree({required this.index, required this.branch, required this.i18n});

  final RaAnchorIndex index;
  final String branch;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final plans = [
      for (final plan in index.guide.plans)
        if (plan.branch == branch) plan,
    ];
    final lines = [
      for (final line in index.guide.planLines)
        if (line.branch == branch) line,
    ];
    final columns =
        plans.fold(1, (most, e) => e.column > most ? e.column : most);
    final rows = [for (final plan in plans) plan.row]..sort();
    final top = rows.first;
    // A column where lines only branch needs no room for a node.
    final widths = [
      for (var column = 1; column <= columns; column++)
        plans.any((plan) => plan.column == column) ? _nodeWidth : 0.0,
    ];
    double left(int column) => widths
        .take(column - 1)
        .fold(0, (sum, width) => sum + width + _columnGap);
    double width(int column) => widths.elementAtOrNull(column - 1) ?? 0;
    Offset at(int column, int row) =>
        Offset(left(column), (row - top) * _rowStep);
    Offset middle(int column, int row) =>
        at(column, row) + Offset(width(column) / 2, _nodeHeight / 2);
    final size = Size(
      left(columns) + _nodeWidth,
      (rows.last - top) * _rowStep + _nodeHeight,
    );
    return RdCard(
      padding: const EdgeInsets.all(12),
      child: RdScrollStrip(
        background: RdColors.card,
        child: SizedBox.fromSize(
          size: size,
          child: CustomPaint(
            painter: _LinePainter([
              for (final line in lines)
                (
                  middle(line.fromColumn, line.fromRow),
                  middle(line.toColumn, line.toRow),
                ),
            ]),
            child: Stack(
              children: [
                for (final plan in plans)
                  Positioned(
                    left: at(plan.column, plan.row).dx,
                    top: at(plan.column, plan.row).dy,
                    width: _nodeWidth,
                    height: _nodeHeight,
                    child: _PlanNode(plan: plan, index: index, i18n: i18n),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.lines);

  final List<(Offset, Offset)> lines;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = RdColors.accentLine
      ..strokeWidth = 2;
    for (final (from, to) in lines) {
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) => oldDelegate.lines != lines;
}

/// A node with its name, its price and the start of its effect; a tap shows
/// the rest.
class _PlanNode extends StatelessWidget {
  const _PlanNode({
    required this.plan,
    required this.index,
    required this.i18n,
  });

  final RaAnchorPlan plan;
  final RaAnchorIndex index;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        key: ValueKey('ra-anchor-plan-${plan.id}'),
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: const BorderSide(color: RdColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: () => _showPlan(context, plan, index, i18n),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        plan.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: RdColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(
                      Icons.lightbulb_outline,
                      size: 13,
                      color: RdColors.accentText,
                    ),
                    Text(
                      '${plan.cost}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: RdColors.accentText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Text(
                    plan.text.replaceAll('\n', ' '),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.small.copyWith(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showPlan(
  BuildContext context,
  RaAnchorPlan plan,
  RaAnchorIndex index,
  NexusI18n i18n,
) {
  final previous =
      index.guide.plans.where((e) => e.id == plan.previousId).firstOrNull;
  return showRdSheet<void>(
    context: context,
    builder: (_) => RdSheetFrame(
      title: plan.name,
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RaAnchorText(
            plan.text,
            style: const TextStyle(
              fontSize: 14,
              height: 1.6,
              color: RdColors.text,
            ),
          ),
          const SizedBox(height: 14),
          RaAnchorFacts(
            facts: [
              (i18n.t('ra_anchor.plans.cost'), '${plan.cost}'),
              if (plan.baseLevel > 0)
                (i18n.t('ra_anchor.baseLevel'), 'Lv.${plan.baseLevel}'),
              if (previous != null)
                (i18n.t('ra_anchor.plans.previous'), previous.name),
            ],
          ),
        ],
      ),
    ),
  );
}

class _MeritCard extends StatelessWidget {
  const _MeritCard(this.merit, this.i18n);

  final RaAnchorMerit merit;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 20,
              color: switch (merit.grade) {
                1 => RdColors.gold,
                2 => RdColors.accentHover,
                _ => RdColors.text3,
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    merit.name,
                    style: RdText.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 3),
                  RaAnchorText(merit.text),
                ],
              ),
            ),
          ],
        ),
      );
}
