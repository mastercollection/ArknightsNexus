import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'gacha_providers.dart';
import 'gacha_widgets.dart';

/// The rules the simulator works by, in the app's own words, with the size
/// of the region's pools as they are today.
Future<void> showGachaHelpSheet(BuildContext context, GachaView view) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 640,
    dialogMaxHeight: 760,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final i18n = ref.watch(i18nProvider);
        return RdSheetFrame(
          title: i18n.t('gacha.help.title'),
          closeLabel: i18n.t('kit.viewer.close'),
          child: _Help(view: view, i18n: i18n),
        );
      },
    ),
  );
}

class _Help extends StatelessWidget {
  const _Help({required this.view, required this.i18n});

  final GachaView view;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final data = view.data;
    String size(int rarity, {required bool kernel}) =>
        '${data.poolOf(rarity, kernel: kernel).length}';
    final five = gachaStars(i18n, 5);
    final six = gachaStars(i18n, 6);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('rates', [
          _Table(
            rows: [
              [
                for (final rarity in gachaBaseRates.keys)
                  gachaStars(i18n, rarity),
              ],
              [
                for (final rate in gachaBaseRates.values) gachaPercent(rate),
              ],
            ],
          ),
          _text('gacha.help.rates.pity', {
            'six': six,
            'start': gachaPityStart,
            'step': gachaPercent(gachaPityStep),
          }),
          _text('gacha.help.rates.five', {'five': five, 'count': 10}),
        ]),
        _section('featured', [
          for (final type in GachaBannerType.values)
            _text('gacha.help.featured.line', {
              'type': gachaTypeLabel(i18n, type),
              'six': six,
              'five': five,
              'share6': gachaPercent(type.share6),
              'share5': gachaPercent(type.share5),
            }),
          _text('gacha.help.featured.guarantee'),
        ]),
        _section('pools', [
          _Table(
            key: const Key('gacha-help-pools'),
            leading: true,
            rows: [
              [
                '',
                for (final rarity in const [6, 5, 4, 3])
                  gachaStars(i18n, rarity),
              ],
              for (final kernel in const [false, true])
                [
                  i18n.t(
                    kernel ? 'gacha.type.kernel' : 'gacha.type.standard',
                  ),
                  for (final rarity in const [6, 5, 4, 3])
                    size(rarity, kernel: kernel),
                ],
            ],
          ),
          _text('gacha.help.pools.note', {'six': six, 'five': five}),
        ]),
        _section('sources', [_text('gacha.help.sources.text')]),
        _section(
          'limits',
          [
            for (final part in const [
              'selection',
              'celebration',
              'past',
              'inferred',
            ])
              _text('gacha.help.limits.$part'),
          ],
          last: true,
        ),
      ],
    );
  }

  Widget _section(String id, List<Widget> children, {bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          RdHeading(i18n.t('gacha.help.$id'), fontSize: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _text(String key, [Map<String, Object?> values = const {}]) => Text(
        i18n.t(key, values),
        style: const TextStyle(
          fontSize: 13,
          height: 1.55,
          color: RdColors.text2,
        ),
      );
}

/// Numbers under their headings; with [leading] the first column names the
/// row.
class _Table extends StatelessWidget {
  const _Table({required this.rows, this.leading = false, super.key});

  final List<List<String>> rows;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Table(
        columnWidths: {if (leading) 0: const FlexColumnWidth(1.6)},
        children: [
          for (final (index, row) in rows.indexed)
            TableRow(
              children: [
                for (final (column, cell) in row.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      cell,
                      textAlign: leading && column == 0
                          ? TextAlign.start
                          : TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            index == 0 ? FontWeight.w600 : FontWeight.w400,
                        color: index == 0 || (leading && column == 0)
                            ? RdColors.text2
                            : RdColors.text,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
