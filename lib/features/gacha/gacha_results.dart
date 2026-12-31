import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'gacha_export_dialog.dart';
import 'gacha_providers.dart';
import 'gacha_widgets.dart';

/// The numbers so far and what the next pulls make certain.
class GachaStatusCard extends StatelessWidget {
  const GachaStatusCard({
    required this.view,
    required this.play,
    required this.i18n,
    super.key,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    // Before the first pull a session would say the same: ask one.
    final banner = GachaBanner.of(view.data, play.setup);
    final session =
        play.session ?? (banner.isUsable ? GachaSession(banner) : null);
    final five = session?.pullsToFiveStar;
    final sure = session?.pullsToGuarantee;
    final target = banner.guaranteeId;
    return RdCard.tile(
      key: const Key('gacha-status'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdAutoGrid(columns: 5, gap: 8, children: gachaStats(i18n, play)),
          if (five != null || (sure != null && target != null)) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (five != null)
                  RdPill(
                    key: const Key('gacha-until-five'),
                    label: i18n.t('gacha.until.five', {
                      'count': five,
                      'stars': gachaStars(i18n, 5),
                    }),
                  ),
                if (sure != null && target != null)
                  RdPill(
                    key: const Key('gacha-until-sure'),
                    label: i18n.t('gacha.until.guarantee', {
                      'count': sure,
                      'name': view.nameOf(target),
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The buttons that pull. The larger numbers get more of the row, so that a
/// narrow phone shows them whole.
class GachaPullBar extends ConsumerWidget {
  const GachaPullBar({
    required this.view,
    required this.play,
    required this.i18n,
    super.key,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(gachaPlayProvider.notifier);
    final usable = GachaBanner.of(view.data, play.setup).isUsable;
    return Row(
      children: [
        for (final (index, count) in gachaPullCounts.indexed) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            flex: 4 + '$count'.length,
            child: Semantics(
              label: i18n.t('gacha.pull.semantics', {'count': count}),
              child: RdButton(
                key: Key('gacha-pull-$count'),
                label: i18n.t('gacha.pull.count', {'count': count}),
                variant: count == 10
                    ? RdButtonVariant.primary
                    : RdButtonVariant.secondary,
                expand: true,
                onPressed:
                    usable ? () => notifier.pull(view.data, count) : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The latest pulls and everyone who came so far.
class GachaResults extends ConsumerWidget {
  const GachaResults({
    required this.view,
    required this.play,
    required this.i18n,
    required this.onOpenOperator,
    super.key,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;
  final ValueChanged<String> onOpenOperator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (play.batch.isEmpty) {
      return RdStatePanel(
        key: const Key('gacha-empty'),
        kind: RdStateKind.empty,
        title: i18n.t('gacha.empty.title'),
        message: i18n.t('gacha.empty.message'),
      );
    }
    // Ten fit the page; of a hundred only the ones worth a look do.
    final all = play.batch.length <= 10;
    final shown = [
      for (final pull in play.batch)
        if (all || pull.rarity >= 5) pull,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: RdHeading(
                i18n.t('gacha.batch.title', {'count': play.batch.length}),
              ),
            ),
            RdButton(
              key: const Key('gacha-export'),
              label: i18n.t('gacha.export.open'),
              icon: Icons.image_outlined,
              variant: RdButtonVariant.ghost,
              height: 40,
              onPressed: () => showGachaExportDialog(
                context,
                view: view,
                play: play,
              ),
            ),
            const SizedBox(width: 8),
            RdIconButton(
              key: const Key('gacha-reset'),
              icon: Icons.restart_alt,
              tooltip: i18n.t('gacha.reset'),
              size: 40,
              onPressed: ref.read(gachaPlayProvider.notifier).reset,
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (shown.isNotEmpty)
          RdAutoGrid(
            key: const Key('gacha-batch'),
            minTileWidth: GachaOperatorTile.minWidth,
            maxColumns: 10,
            gap: 8,
            children: [
              for (final pull in shown)
                GachaOperatorTile(
                  key: Key('gacha-pull-result-${pull.number}'),
                  view: view,
                  operatorId: pull.operatorId,
                  rarity: pull.rarity,
                  corner: '#${pull.number}',
                  caption: gachaPullCaption(i18n, pull),
                  captionColor: gachaPullCaptionColor(pull),
                  onTap: () => onOpenOperator(pull.operatorId),
                ),
            ],
          ),
        if (!all) ...[
          const SizedBox(height: 8),
          Text(
            gachaLowCounts(i18n, play.batch),
            key: const Key('gacha-batch-rest'),
            style: RdText.muted,
          ),
        ],
        const SizedBox(height: 22),
        _Collection(
          view: view,
          play: play,
          i18n: i18n,
          onOpenOperator: onOpenOperator,
        ),
      ],
    );
  }
}

/// `4★ ×50 · 3★ ×41`: the pulls that are only counted.
String gachaLowCounts(NexusI18n i18n, List<GachaPull> pulls) => [
      for (final rarity in const [4, 3])
        '${gachaStars(i18n, rarity)} '
            '×${pulls.where((pull) => pull.rarity == rarity).length}',
    ].join(' · ');

/// Everyone pulled so far with the copies, by rarity. Four and three stars
/// are folded: after some hundred pulls everybody is there.
class _Collection extends StatefulWidget {
  const _Collection({
    required this.view,
    required this.play,
    required this.i18n,
    required this.onOpenOperator,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;
  final ValueChanged<String> onOpenOperator;

  @override
  State<_Collection> createState() => _CollectionState();
}

class _CollectionState extends State<_Collection> {
  final _open = {6, 5};

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final groups = {
      for (final rarity in const [6, 5, 4, 3])
        rarity: widget.play.collected(rarity),
    };
    final operators =
        groups.values.fold<int>(0, (sum, group) => sum + group.length);
    return Column(
      key: const Key('gacha-collection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdHeading(i18n.t('gacha.collection.title', {'count': operators})),
        for (final MapEntry(key: rarity, value: group) in groups.entries)
          if (group.isNotEmpty) ...[
            const SizedBox(height: 6),
            InkWell(
              key: Key('gacha-group-$rarity'),
              borderRadius: BorderRadius.circular(RdRadii.chip),
              onTap: () => setState(() {
                if (!_open.remove(rarity)) {
                  _open.add(rarity);
                }
              }),
              child: Semantics(
                button: true,
                expanded: _open.contains(rarity),
                child: SizedBox(
                  height: 40,
                  child: Row(
                    children: [
                      Text(
                        gachaStars(i18n, rarity),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: gachaRarityColor(rarity),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          i18n.t('gacha.collection.group', {
                            'operators': group.length,
                            'copies':
                                group.values.fold<int>(0, (a, b) => a + b),
                          }),
                          style: RdText.muted,
                        ),
                      ),
                      Icon(
                        _open.contains(rarity)
                            ? Icons.expand_less
                            : Icons.expand_more,
                        size: 20,
                        color: RdColors.text3,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_open.contains(rarity))
              RdAutoGrid(
                minTileWidth: GachaOperatorTile.minWidth,
                maxColumns: 10,
                gap: 8,
                children: [
                  for (final MapEntry(key: id, value: copies)
                      in gachaByCopies(group))
                    GachaOperatorTile(
                      key: Key('gacha-copies-$id'),
                      view: widget.view,
                      operatorId: id,
                      rarity: rarity,
                      corner: '×$copies',
                      onTap: () => widget.onOpenOperator(id),
                    ),
                ],
              ),
          ],
      ],
    );
  }
}

/// Most copies first; who came first leads among equals.
List<MapEntry<String, int>> gachaByCopies(Map<String, int> group) {
  final entries = group.entries.indexed.toList()
    ..sort((a, b) {
      final byCopies = b.$2.value.compareTo(a.$2.value);
      return byCopies != 0 ? byCopies : a.$1.compareTo(b.$1);
    });
  return [for (final entry in entries) entry.$2];
}
