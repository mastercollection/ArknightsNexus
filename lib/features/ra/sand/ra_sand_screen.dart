import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../ra_season_switch.dart';
import '../ra_tool.dart';
import 'ra_sand_season.dart';

/// `/tools/ra/sand`: a placeholder that W3-RA-SAND replaces.
class RaSandScreen extends ConsumerWidget {
  const RaSandScreen({super.key});

  static const routeName = 'ra-sand';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(raSandSeason.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: raTool.path,
      headerBottom: RaSeasonSwitch.maybeOf(ref, current: raSandSeason.id),
      child: RdToolLoading(i18n: i18n),
    );
  }
}
