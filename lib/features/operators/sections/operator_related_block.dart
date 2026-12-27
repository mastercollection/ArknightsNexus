import 'package:flutter/material.dart';

import '../../../domain/operator.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../operators_common.dart';

/// The other operators of [operator]'s branch, by the branch's id: highest
/// rarity first, then the newer release first. Empty when the operator's
/// data names no branch. Operators the region has not released are left out
/// unless [includeUnreleased].
List<OperatorSummary> relatedOperators(
  OperatorDetail operator,
  List<OperatorSummary> all, {
  bool includeUnreleased = true,
}) {
  final branchId = operator.facets.subProfessionId;
  if (branchId.isEmpty) {
    return const [];
  }
  final related = [
    for (final other in all)
      if (other.id != operator.id &&
          other.facets.subProfessionId == branchId &&
          (includeUnreleased || !other.isUnreleased))
        other,
  ];
  related.sort((a, b) {
    final rarity = b.rarity - a.rarity;
    if (rarity != 0) {
      return rarity;
    }
    final release = b.releaseOrder - a.releaseOrder;
    return release != 0 ? release : a.id.compareTo(b.id);
  });
  return related;
}

/// "Same branch" block under the operator page's tabs: one link per
/// operator of the branch.
class OperatorRelatedBlock extends StatelessWidget {
  const OperatorRelatedBlock({
    required this.branch,
    required this.operators,
    required this.i18n,
    required this.onSelect,
    super.key,
  });

  /// The branch's name.
  final String branch;
  final List<OperatorSummary> operators;
  final NexusI18n i18n;
  final ValueChanged<OperatorSummary> onSelect;

  @override
  Widget build(BuildContext context) {
    return RdInset.section(
      key: const ValueKey('operator-related'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RdHeading(
                i18n.t('rd.operators.detail2.related.title'),
                color: RdColors.heading,
              ),
              OpChip.text(branch, kind: OpChipKind.branch),
              Text(
                i18n.t('rd.operators.count', {'count': operators.length}),
                style: const TextStyle(fontSize: 12, color: RdColors.text3),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final operator in operators)
                OperatorLinkCard(
                  operator: operator,
                  i18n: i18n,
                  onTap: () => onSelect(operator),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A link to the page of [operator]: portrait, name and rarity.
class OperatorLinkCard extends StatelessWidget {
  const OperatorLinkCard({
    required this.operator,
    required this.i18n,
    required this.onTap,
    this.showClass = false,
    super.key,
  });

  final OperatorSummary operator;
  final NexusI18n i18n;
  final VoidCallback onTap;

  /// Adds the class, and the badge of one the region has not released.
  final bool showClass;

  @override
  Widget build(BuildContext context) {
    final source = operator.unreleasedSource;
    final stars = '★${operator.rarity}';
    final profession = i18n.profession(operator.profession);
    final link = Semantics(
      button: true,
      label: [
        operator.name,
        stars,
        if (showClass) profession,
        if (source != null) unreleasedLabel(i18n, source),
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        color: RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.control),
          side: BorderSide(
            color: source == null ? RdColors.border : RdColors.unreleasedLine,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('operator-related-${operator.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                RdPortrait(
                  charId: operator.id,
                  name: operator.name,
                  size: 32,
                  radius: 6,
                ),
                Flexible(
                  child: Text(
                    operator.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color:
                          source == null ? RdColors.text : RdColors.unreleased,
                    ),
                  ),
                ),
                Text(
                  stars,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1,
                    color: RdColors.rarity,
                  ),
                ),
                if (showClass)
                  Text(
                    profession,
                    style: const TextStyle(fontSize: 12, color: RdColors.text2),
                  ),
                if (showClass && source != null)
                  UnreleasedBadge(label: source.toUpperCase(), small: true),
              ],
            ),
          ),
        ),
      ),
    );
    return source == null
        ? link
        : Tooltip(message: unreleasedLabel(i18n, source), child: link);
  }
}
