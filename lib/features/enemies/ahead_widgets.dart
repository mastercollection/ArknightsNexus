import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import '../shared/number_format.dart';

/// The heading over the content of the regions ahead at the end of a list:
/// what it is, how many, the regions it comes from, and that it is counted
/// apart.
class AheadHeading extends StatelessWidget {
  const AheadHeading({
    required this.i18n,
    required this.title,
    required this.count,
    required this.sources,
    super.key,
  });

  final NexusI18n i18n;
  final String title;
  final int count;

  /// The region codes, in their order.
  final Iterable<String> sources;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: RdText.sectionTitle),
            ),
            Text(
              formatWholeNumber(count),
              style: RdText.mono(fontSize: 12, color: RdColors.text3),
            ),
            for (final source in sources)
              UnreleasedBadge(label: unreleasedLabel(i18n, source)),
          ],
        ),
        const SizedBox(height: 4),
        Text(i18n.t('enemies.ahead.note'), style: RdText.caption),
      ],
    );
  }
}

/// The switch of a filter panel that leaves only the content of the regions
/// ahead.
class AheadFilterChip extends StatelessWidget {
  const AheadFilterChip({
    required this.i18n,
    required this.label,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final NexusI18n i18n;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          i18n.t('rd.operators.filter.unreleased'),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: RdColors.text3,
          ),
        ),
        const SizedBox(height: 6),
        RdChip(
          label: label,
          height: 32,
          selected: selected,
          onPressed: onPressed,
        ),
      ],
    );
  }
}

/// Stands in for a list that has nothing of the region's own while the
/// content of the regions ahead still loads: what is looked for may be there.
class AheadLoading extends StatelessWidget {
  const AheadLoading({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdToolLoading(
        i18n: i18n,
        label: i18n.t('enemies.ahead.loading'),
      );
}

/// Says at the end of a list that the content of the regions ahead could not
/// be loaded; the region's own is complete without it.
class AheadFailure extends StatelessWidget {
  const AheadFailure({required this.i18n, required this.onRetry, super.key});

  final NexusI18n i18n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(i18n.t('enemies.ahead.failed'), style: RdText.caption),
        RdButton(
          key: const Key('ahead-retry'),
          label: i18n.t('kit.retry'),
          variant: RdButtonVariant.ghost,
          height: 40,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
