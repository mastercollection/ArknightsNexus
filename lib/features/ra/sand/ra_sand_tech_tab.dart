import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'ra_sand_links.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_widgets.dart';

/// The tech tree, a page of it at a time on the game's own grid, with the
/// effects of its nodes below. A search lists the matches of every page.
class RaSandTechTab extends ConsumerWidget {
  const RaSandTechTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final catalogue = search.catalogue;
    final branch = ref.watch(raSandTechBranchProvider);
    final found = search.techs();
    void open(RaSandTech tech) => showRdSheet<void>(
          context: context,
          builder: (_) =>
              _TechSheet(catalogue: catalogue, tech: tech, i18n: i18n),
        );

    if (!search.isEmpty) {
      return RaSandList(
        name: 'techs-found',
        groups: [
          RaSandGroup(
            count: found.length,
            builder: (context, index) => _TechCard(
              tech: found[index],
              withBranch: true,
              i18n: i18n,
              onTap: () => open(found[index]),
            ),
          ),
        ],
      );
    }
    final techs = [
      for (final tech in catalogue.techs)
        if (tech.branch == branch) tech,
    ];
    return RaSandTabBody(
      filters: [
        RdScrollStrip(
          background: RdColors.bg,
          child: Row(
            children: [
              for (final entry in RaSandTechBranch.values) ...[
                if (entry != RaSandTechBranch.values.first)
                  const SizedBox(width: 6),
                RdChip(
                  key: ValueKey('ra-sand-branch-${entry.name}'),
                  label: i18n.t('ra_sand.branch.${entry.name}'),
                  selected: entry == branch,
                  onPressed: entry == branch
                      ? null
                      : () => ref
                          .read(raSandTechBranchProvider.notifier)
                          .state = entry,
                ),
              ],
            ],
          ),
        ),
      ],
      child: RaSandList(
        name: 'techs-${branch.name}',
        groups: [
          RaSandGroup.single(
            RdCard.tile(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RaSandHeader(
                    title: i18n.t('ra_sand.branch.${branch.name}'),
                    count: techs.length,
                    note: i18n.t('ra_sand.tech.note', {
                      'branch': techs.fold<int>(0, (sum, t) => sum + t.cost),
                      'total': catalogue.techPoints,
                    }),
                  ),
                  const SizedBox(height: 10),
                  _TechGrid(
                    techs: techs,
                    lines: [
                      for (final line in catalogue.techLines)
                        if (line.branch == branch) line,
                    ],
                    i18n: i18n,
                    onOpen: open,
                  ),
                ],
              ),
            ),
          ),
          RaSandGroup(
            count: techs.length,
            builder: (context, index) => _TechCard(
              tech: techs[index],
              i18n: i18n,
              onTap: () => open(techs[index]),
            ),
          ),
        ],
      ),
    );
  }
}

/// The nodes at their places, scrolling sideways where the page is wider
/// than the window.
class _TechGrid extends StatelessWidget {
  const _TechGrid({
    required this.techs,
    required this.lines,
    required this.i18n,
    required this.onOpen,
  });

  final List<RaSandTech> techs;
  final List<RaSandTechLine> lines;
  final NexusI18n i18n;
  final ValueChanged<RaSandTech> onOpen;

  static const _columnWidth = 74.0;
  static const _rowHeight = 88.0;
  static const _nodeSize = Size(130, 68);

  @override
  Widget build(BuildContext context) {
    if (techs.isEmpty) {
      return const SizedBox.shrink();
    }
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 2);
    // A page starts where its first node or line is.
    var left = 1 << 20;
    var right = 0;
    var top = 1 << 20;
    var bottom = 0;
    void reach(int x, int y) {
      left = x < left ? x : left;
      right = x > right ? x : right;
      top = y < top ? y : top;
      bottom = y > bottom ? y : bottom;
    }

    for (final tech in techs) {
      reach(tech.x, tech.y);
    }
    for (final line in lines) {
      reach(line.fromX, line.fromY);
      reach(line.toX, line.toY);
    }
    final column = _columnWidth * scale;
    final row = _rowHeight * scale;
    final node = _nodeSize * scale.toDouble();
    Offset center(int x, int y) => Offset(
          (x - left) * column + node.width / 2,
          (y - top) * row + node.height / 2,
        );
    final size = Size(
      (right - left) * column + node.width,
      (bottom - top) * row + node.height,
    );
    return RdScrollStrip(
      background: RdColors.card,
      scrollKey: const ValueKey('ra-sand-tech-grid'),
      child: SizedBox.fromSize(
        size: size,
        child: CustomPaint(
          painter: _LinePainter([
            for (final line in lines)
              (center(line.fromX, line.fromY), center(line.toX, line.toY)),
          ]),
          child: Stack(
            children: [
              for (final tech in techs)
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: center(tech.x, tech.y),
                    width: node.width,
                    height: node.height,
                  ),
                  child: _TechNode(
                    tech: tech,
                    i18n: i18n,
                    onTap: () => onOpen(tech),
                  ),
                ),
            ],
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
      ..color = RdColors.handle
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final (from, to) in lines) {
      canvas.drawLine(from, to, paint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) => oldDelegate.lines != lines;
}

class _TechNode extends StatelessWidget {
  const _TechNode({
    required this.tech,
    required this.i18n,
    required this.onTap,
  });

  final RaSandTech tech;
  final NexusI18n i18n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: RdColors.surface3,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.control),
            side: BorderSide(
              color:
                  tech.previous.isEmpty ? RdColors.accentLine : RdColors.border,
            ),
          ),
          child: InkWell(
            key: ValueKey('ra-sand-tech-${tech.id}'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      tech.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Icon(
                        Icons.toll_outlined,
                        size: 12,
                        color: RdColors.accentHover,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${tech.cost}',
                        style: RdText.mono(
                          fontSize: 11.5,
                          color: RdColors.accentText,
                        ),
                      ),
                      if (tech.baseLevel > 0) ...[
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.lock_outline,
                          size: 11,
                          color: RdColors.warningText,
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            'Lv.${tech.baseLevel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: RdColors.warningText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _TechCard extends StatelessWidget {
  const _TechCard({
    required this.tech,
    required this.i18n,
    required this.onTap,
    this.withBranch = false,
  });

  final RaSandTech tech;
  final NexusI18n i18n;
  final VoidCallback onTap;
  final bool withBranch;

  @override
  Widget build(BuildContext context) => RaSandCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tech.name, style: RdText.sectionTitle.copyWith(fontSize: 14)),
            const SizedBox(height: 2),
            Text(
              [
                if (withBranch) i18n.t('ra_sand.branch.${tech.branch.name}'),
                i18n.t('ra_sand.tech.cost', {'cost': tech.cost}),
                if (tech.baseLevel > 0)
                  i18n.t('ra_sand.tech.base', {'level': tech.baseLevel}),
              ].join(' · '),
              style: RdText.small,
            ),
            const SizedBox(height: 4),
            RaSandText(tech.effect),
          ],
        ),
      );
}

class _TechSheet extends StatelessWidget {
  const _TechSheet({
    required this.catalogue,
    required this.tech,
    required this.i18n,
  });

  final RaSandCatalogue catalogue;
  final RaSandTech tech;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final path = raSandTechPath(catalogue, tech);
    final baseLevel = path.fold(
      0,
      (level, step) => step.baseLevel > level ? step.baseLevel : level,
    );
    return RdSheetFrame(
      title: tech.name,
      closeLabel: i18n.t('kit.viewer.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RaSandText(
            tech.effect,
            style: RaSandText.body.copyWith(fontSize: 14, color: RdColors.text),
          ),
          const SizedBox(height: 12),
          RaSandFacts([
            (i18n.t('ra_sand.tech.costLabel'), '${tech.cost}'),
            if (path.length > 1)
              (
                i18n.t('ra_sand.tech.pathCost'),
                '${path.fold<int>(0, (sum, step) => sum + step.cost)}',
              ),
            if (baseLevel > 0)
              (i18n.t('ra_sand.tech.baseLabel'), 'Lv.$baseLevel'),
          ]),
          if (path.length > 1) ...[
            const SizedBox(height: 12),
            RaSandBlock(
              label: i18n.t('ra_sand.tech.path'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (index, step) in path.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '${index + 1}. ${step.name} (${step.cost})',
                        style: RaSandText.body.copyWith(
                          color: identical(step, tech)
                              ? RdColors.accentText
                              : RdColors.text2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
