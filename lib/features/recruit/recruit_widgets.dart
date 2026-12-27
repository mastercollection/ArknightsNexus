import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/account_profile.dart';
import '../../domain/recruit_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/recruit_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart';
import 'recruit_providers.dart';

/// A recruitment time as the game's timer shows it: `9:00`, `3:50`.
String recruitTime(int minutes) =>
    '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}';

/// A rarity as a number and a star, in the region's order (`5★`, `★5`).
String recruitStars(NexusI18n i18n, int rarity) =>
    i18n.t('recruit.stars', {'rarity': rarity});

/// `5★` when every candidate has the rarity, `4★+` when it is the least.
String recruitGuaranteeLabel(NexusI18n i18n, RecruitCombination combination) =>
    '${recruitStars(i18n, combination.guaranteedRarity)}'
    '${combination.singleRarity ? '' : '+'}';

/// The guarantee of a combination as a badge: gold from five stars, accent
/// for four, plain below.
class RecruitGuaranteeBadge extends StatelessWidget {
  const RecruitGuaranteeBadge({
    required this.combination,
    required this.i18n,
    super.key,
  });

  final RecruitCombination combination;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final rarity = combination.guaranteedRarity;
    final (Color fill, Color text) = rarity >= 5
        ? (RdColors.warningFill, RdColors.rarity)
        : rarity >= recruitHighRarity
            ? (RdColors.accentSoft, RdColors.accentText)
            : (RdColors.white8, RdColors.text2);
    return Semantics(
      label: i18n.t(
        combination.singleRarity
            ? 'recruit.guarantee.exact'
            : 'recruit.guarantee.atLeast',
        {'rarity': recruitStars(i18n, rarity)},
      ),
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(RdRadii.chip),
        ),
        child: Text(
          recruitGuaranteeLabel(i18n, combination),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: text,
          ),
        ),
      ),
    );
  }
}

/// The switch that counts the operators coming to the region's recruitment,
/// with what that means while it is on. Nothing where there are none.
class RecruitComingSwitch extends ConsumerWidget {
  const RecruitComingSwitch({
    required this.view,
    required this.i18n,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final RecruitView view;
  final NexusI18n i18n;

  /// Around the switch when there is one.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (view.coming.isEmpty) {
      return const SizedBox.shrink();
    }
    final on = view.before != null;
    final sources = {
      for (final coming in view.coming.values) coming.source.toUpperCase(),
    };
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          RdChip(
            key: const Key('recruit-coming'),
            label: i18n.t(
              'recruit.coming.switch',
              {'count': view.coming.length},
            ),
            selected: on,
            leading: Icon(
              on ? Icons.check_box_outlined : Icons.check_box_outline_blank,
              size: 16,
              color: on ? RdColors.accentText : RdColors.text3,
            ),
            onPressed: () =>
                ref.read(recruitSelectionProvider.notifier).setWithComing(!on),
          ),
          if (on) ...[
            const SizedBox(height: 6),
            Text(
              i18n.t('recruit.coming.note', {'source': sources.join(' · ')}),
              key: const Key('recruit-coming-note'),
              style: RdText.caption,
            ),
          ],
        ],
      ),
    );
  }
}

/// Says that recruitment does not return [operatorId] yet; nothing for an
/// operator it returns. Most are in the region already, only not in its
/// recruitment: one that is not gets the badge every other page gives it.
class RecruitComingBadge extends StatelessWidget {
  const RecruitComingBadge({
    required this.operatorId,
    required this.view,
    required this.i18n,
    super.key,
  });

  final String operatorId;
  final RecruitView view;
  final NexusI18n i18n;

  /// The badge's words; null for an operator recruitment returns.
  static String? labelOf(NexusI18n i18n, RecruitView view, String operatorId) {
    final source = view.coming[operatorId]?.source;
    if (source == null) {
      return null;
    }
    return switch (view.operators[operatorId]?.unreleasedSource) {
      final unreleased? => unreleasedLabel(i18n, unreleased),
      null => i18n.t('recruit.coming.badge', {'source': source.toUpperCase()}),
    };
  }

  @override
  Widget build(BuildContext context) =>
      switch (labelOf(i18n, view, operatorId)) {
        final label? => UnreleasedBadge(
            label: label,
            tooltip: i18n.t('recruit.coming.badge.description', {
              'source': view.coming[operatorId]!.source.toUpperCase(),
            }),
            small: true,
          ),
        null => const SizedBox.shrink(),
      };
}

/// The mark of a combination the coming operators change, with what its
/// tags return until then.
class RecruitChangeNote extends StatelessWidget {
  const RecruitChangeNote({
    required this.change,
    required this.i18n,
    super.key,
  });

  final RecruitChange change;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final before = change.before;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child:
              Icon(Icons.compare_arrows, size: 16, color: RdColors.unreleased),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            before == null
                ? i18n.t('recruit.coming.changed.new')
                : i18n.t('recruit.coming.changed', {
                    'guarantee': i18n.t(
                      before.singleRarity
                          ? 'recruit.guarantee.exact'
                          : 'recruit.guarantee.atLeast',
                      {'rarity': recruitStars(i18n, before.guaranteedRarity)},
                    ),
                    'count': before.candidates.length,
                  }),
            style: RdText.small.copyWith(color: RdColors.unreleased),
          ),
        ),
      ],
    );
  }
}

/// The tags of a combination, each in its own pill.
class RecruitTagPills extends StatelessWidget {
  const RecruitTagPills({
    required this.engine,
    required this.tagIds,
    super.key,
  });

  final RecruitEngine engine;
  final List<int> tagIds;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final tagId in tagIds)
          RdPill(
            label: engine.tag(tagId)?.name ?? '$tagId',
            color: RdColors.surface3,
            textColor: RdColors.text,
            fontSize: 13,
          ),
      ],
    );
  }
}

/// The recruitment times of [minMinutes] to [maxMinutes] as a label:
/// "3:50 or less" when [anyShorter] says every shorter time counts too,
/// else both ends ("4:00 – 7:30").
String recruitTimeRange(
  NexusI18n i18n, {
  required int minMinutes,
  required int maxMinutes,
  required bool anyShorter,
}) =>
    anyShorter
        ? i18n.t('recruit.time.atMost', {'time': recruitTime(maxMinutes)})
        : i18n.t('recruit.time.between', {
            'from': recruitTime(minMinutes),
            'to': recruitTime(maxMinutes),
          });

/// The timer a combination needs when it does not hold for the longest
/// recruitment: "3:50 or less", or the range when a shorter time returns
/// other operators.
String recruitCombinationTime(
  NexusI18n i18n,
  RecruitCombination combination,
) =>
    recruitTimeRange(
      i18n,
      minMinutes: combination.minMinutes,
      maxMinutes: combination.maxMinutes,
      anyShorter: combination.anyShorterTime,
    );

/// The times of a band the calculator is set to: "3:50 or less" for the
/// shortest one, else both ends.
String recruitBandTime(
  NexusI18n i18n,
  RecruitEngine engine,
  RecruitBand band,
) =>
    recruitTimeRange(
      i18n,
      minMinutes: band.minMinutes,
      maxMinutes: band.maxMinutes,
      anyShorter: identical(band, engine.bands.first),
    );

/// The timer to set, as [recruitCombinationTime] or [recruitBandTime]
/// words it. With [onRemove] the pill is a button that ends in a cross
/// ([removeLabel] says what the tap does).
class RecruitTimePill extends StatelessWidget {
  const RecruitTimePill({
    required this.label,
    this.onRemove,
    this.removeLabel,
    super.key,
  });

  /// The pill of a result that needs a shorter time.
  RecruitTimePill.of(
    RecruitCombination combination, {
    required NexusI18n i18n,
    Key? key,
  }) : this(label: recruitCombinationTime(i18n, combination), key: key);

  final String label;
  final VoidCallback? onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context) {
    final onRemove = this.onRemove;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.timer_outlined,
          size: onRemove == null ? 14 : 16,
          color: RdColors.warningText,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: onRemove == null ? 12 : 13,
              color: RdColors.warningText,
            ),
          ),
        ),
        if (onRemove != null) ...[
          const SizedBox(width: 6),
          const Icon(Icons.close, size: 16, color: RdColors.warningText),
        ],
      ],
    );
    if (onRemove == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: RdColors.warningFill,
          borderRadius: BorderRadius.circular(RdRadii.chip),
        ),
        child: content,
      );
    }
    return Semantics(
      button: true,
      label: label,
      hint: removeLabel,
      onTap: onRemove,
      excludeSemantics: true,
      child: Tooltip(
        message: removeLabel ?? '',
        child: Material(
          color: RdColors.warningFill,
          borderRadius: BorderRadius.circular(RdRadii.chip),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: onRemove,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// One operator a combination can return: portrait, name, rarity and, with
/// an imported account, whether it is owned. A tap opens the operator.
class RecruitCandidateChip extends StatelessWidget {
  const RecruitCandidateChip({
    required this.entry,
    required this.view,
    required this.i18n,
    this.account,
    this.favorite = false,
    this.highlighted = false,
    this.onTap,
    super.key,
  });

  final RecruitPoolEntry entry;
  final RecruitView view;
  final NexusI18n i18n;

  /// The imported account; without one nothing is said about ownership.
  final AccountProfile? account;
  final bool favorite;

  /// Outlined in the accent colour (the operator a lookup is about).
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final name = view.nameOf(entry.operatorId);
    final coming = RecruitComingBadge.labelOf(i18n, view, entry.operatorId);
    final account = this.account;
    final owned = account?.operator(entry.operatorId);
    final String? ownership = account == null
        ? null
        : owned == null
            ? i18n.t('account.notOwned')
            : i18n.t(
                'account.operator.potential',
                {'value': owned.potential + 1},
              );
    return Semantics(
      button: onTap != null,
      label: [
        name,
        recruitStars(i18n, entry.rarity),
        if (ownership != null) ownership,
        if (coming != null) coming,
        if (favorite) i18n.t('rd.operators.detail.favorite'),
      ].join(', '),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: highlighted
              ? const BorderSide(color: RdColors.accentLine)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 5, 10, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RdPortrait(
                  charId: entry.operatorId,
                  name: name,
                  size: 34,
                  radius: 7,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: RdColors.text,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: recruitStars(i18n, entry.rarity),
                                    style:
                                        const TextStyle(color: RdColors.rarity),
                                  ),
                                  if (ownership != null)
                                    TextSpan(
                                      text: ' · $ownership',
                                      style: TextStyle(
                                        color: owned == null
                                            ? RdColors.accentText
                                            : RdColors.text3,
                                      ),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                          if (coming != null) ...[
                            const SizedBox(width: 6),
                            RecruitComingBadge(
                              operatorId: entry.operatorId,
                              view: view,
                              i18n: i18n,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                if (favorite) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.star, size: 14, color: RdColors.gold),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One result of the calculator: the guarantee, the tags, the timer to set
/// when the result does not hold for the longest, and the candidates. Past [collapsedCount]
/// candidates the rest opens with a tap.
class RecruitCombinationCard extends StatefulWidget {
  const RecruitCombinationCard({
    required this.combination,
    required this.view,
    required this.i18n,
    required this.onOpenOperator,
    this.change,
    this.account,
    this.favorites = const {},
    this.collapsedCount = 12,
    super.key,
  });

  final RecruitCombination combination;
  final RecruitView view;
  final NexusI18n i18n;
  final ValueChanged<String> onOpenOperator;

  /// What the coming operators change; null for nothing.
  final RecruitChange? change;
  final AccountProfile? account;
  final Set<String> favorites;
  final int collapsedCount;

  @override
  State<RecruitCombinationCard> createState() => _RecruitCombinationCardState();
}

class _RecruitCombinationCardState extends State<RecruitCombinationCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final combination = widget.combination;
    final i18n = widget.i18n;
    final engine = widget.view.engine;
    final candidates = combination.candidates;
    // One more than the limit is shown rather than hidden behind a button.
    final collapsible = candidates.length > widget.collapsedCount + 1;
    final change = widget.change;
    // The coming operators are what is new, so none hides behind the button.
    final shown = collapsible && !_expanded
        ? [
            ...candidates.take(widget.collapsedCount),
            for (final entry in candidates.skip(widget.collapsedCount))
              if (change?.added.contains(entry) ?? false) entry,
          ]
        : candidates;
    final compact = context.rdLayout == RdLayout.compact;

    return RdCard.tile(
      padding: EdgeInsets.all(compact ? 12 : 14),
      borderColor: change == null ? RdColors.hairline : RdColors.unreleasedLine,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RecruitGuaranteeBadge(combination: combination, i18n: i18n),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    RecruitTagPills(
                      engine: engine,
                      tagIds: combination.tagIds,
                    ),
                    if (combination.shorterTime && engine.hasTimes)
                      RecruitTimePill.of(combination, i18n: i18n),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  i18n.t(
                    'recruit.candidates.count',
                    {'count': candidates.length},
                  ),
                  style: RdText.small,
                ),
              ),
            ],
          ),
          if (change != null) ...[
            const SizedBox(height: 8),
            RecruitChangeNote(change: change, i18n: i18n),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in shown)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: RecruitCandidateChip(
                    entry: entry,
                    view: widget.view,
                    i18n: i18n,
                    account: widget.account,
                    favorite: widget.favorites.contains(entry.operatorId),
                    onTap: () => widget.onOpenOperator(entry.operatorId),
                  ),
                ),
              if (collapsible)
                RdChip(
                  label: _expanded
                      ? i18n.t('recruit.candidates.less')
                      : i18n.t(
                          'recruit.candidates.more',
                          {'count': candidates.length - shown.length},
                        ),
                  height: 44,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
