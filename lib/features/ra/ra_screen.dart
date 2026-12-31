import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'ra_season.dart';
import 'ra_tool.dart';

/// `/tools/ra`: a card per season that can be shown.
class RaScreen extends ConsumerWidget {
  const RaScreen({super.key});

  static const routeName = 'ra';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(raTool.titleKey),
      subtitle: i18n.t(raTool.summaryKey),
      backTooltip: i18n.t('kit.back'),
      child: RdAutoGrid(
        minTileWidth: 280,
        maxColumns: 2,
        equalHeight: true,
        children: [
          for (final season in ref.watch(raAvailableSeasonsProvider))
            _SeasonCard(
              key: ValueKey('ra-season-${season.id}'),
              season: season,
              title: i18n.t(season.titleKey),
            ),
        ],
      ),
    );
  }
}

class _SeasonCard extends StatelessWidget {
  const _SeasonCard({required this.season, required this.title, super.key});

  final RaSeason season;
  final String title;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.tile),
      side: const BorderSide(color: RdColors.line2),
    );
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.card,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: () => context.push(raSeasonPath(season.id)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(child: Text(title, style: RdText.sectionTitle)),
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: RdColors.text3),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
