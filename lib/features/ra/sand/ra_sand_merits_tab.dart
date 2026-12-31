import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/ra_sand.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_browse.dart';
import 'ra_sand_providers.dart';
import 'ra_sand_widgets.dart';

/// The merits with what each asks for.
class RaSandMeritsTab extends ConsumerWidget {
  const RaSandMeritsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final search = ref.watch(raSandSearchProvider)!;
    final types = ref.watch(raSandMeritTypesProvider);
    final found = search.merits();
    final shown = [
      for (final merit in found)
        if (types.isEmpty || merit.types.any(types.contains)) merit,
    ];
    return RaSandTabBody(
      filters: [
        RaChipBar<String>(
          name: 'sand-merit',
          selected: types,
          onChanged: (types) =>
              ref.read(raSandMeritTypesProvider.notifier).state = types,
          options: [
            for (final type in search.catalogue.meritTypes)
              (
                value: type.id,
                label: type.name,
                count: found
                    .where((merit) => merit.types.contains(type.id))
                    .length,
              ),
          ],
        ),
      ],
      child: shown.isEmpty
          ? RaSandNothing(i18n: i18n)
          : RaSandList(
              name: 'merits',
              groups: [
                RaSandGroup.single(
                  Text(
                    i18n.t('ra_sand.merit.note'),
                    style: RdText.small.copyWith(height: 1.45),
                  ),
                ),
                RaSandGroup(
                  count: shown.length,
                  builder: (context, index) => _MeritCard(merit: shown[index]),
                ),
              ],
            ),
    );
  }
}

class _MeritCard extends StatelessWidget {
  const _MeritCard({required this.merit});

  final RaSandMerit merit;

  int get _stars => _ranks + 1 - merit.rank;

  /// Rank 1 is the hardest to get: three stars.
  static const _ranks = 3;

  @override
  Widget build(BuildContext context) => RaSandCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                for (var star = _ranks; star >= 1; star--)
                  Icon(
                    star <= _stars ? Icons.star : Icons.star_border,
                    size: 13,
                    color: star <= _stars ? RdColors.gold : RdColors.border,
                  ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    merit.name,
                    style: RdText.sectionTitle.copyWith(fontSize: 14),
                  ),
                  const SizedBox(height: 3),
                  RaSandText(merit.text),
                ],
              ),
            ),
          ],
        ),
      );
}
