import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../domain/account_profile.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import '../shared/png_capture.dart';
import 'account_widgets.dart';
import 'profile_card.dart';
import 'roster.dart';

/// Shows the picture of the account and saves it.
Future<void> showAccountExportSheet(
  BuildContext context, {
  required AccountProfile profile,
  required Roster roster,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: 720,
    builder: (context) => _ExportSheet(profile: profile, roster: roster),
  );
}

class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet({required this.profile, required this.roster});

  final AccountProfile profile;
  final Roster roster;

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  final _card = GlobalKey();

  /// Off until asked for: a picture gets around further than its owner
  /// thinks.
  bool _uid = false;
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final i18n = ref.read(i18nProvider);
    // The sheet can be closed while the picture is written.
    final exporter = ref.read(imageExportServiceProvider);
    final logger = ref.read(appLoggerProvider);
    // The button turns busy after the picture is taken, which waits for the
    // frames the spinner would keep asking for.
    _saving = true;
    var saved = false;
    Object? failure;
    try {
      final png = await capturePng(_card);
      if (mounted) {
        setState(() {});
      }
      final date = DateFormat('yyyyMMdd').format(DateTime.now());
      saved = await exporter.savePng(
        png,
        fileName: 'arknights-roster-${widget.profile.region}-$date.png',
      );
    } catch (error, stackTrace) {
      logger.warning('account picture failed', error, stackTrace);
      failure = error;
    }
    if (!mounted) {
      return;
    }
    setState(() => _saving = false);
    if (failure != null) {
      showNexusMessage(
        context,
        i18n.t('account.export.failed'),
        type: NexusMessageType.error,
      );
    } else if (saved) {
      showNexusMessage(
        context,
        i18n.t('account.export.saved'),
        type: NexusMessageType.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final sheet = RdSheetFrame.isSheet(context);
    final height = sheet ? 48.0 : 40.0;
    return RdSheetFrame(
      title: i18n.t('account.export.open'),
      closeLabel: i18n.t('common.close'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: RepaintBoundary(
              key: _card,
              child: AccountPicture(
                profile: widget.profile,
                roster: widget.roster,
                i18n: i18n,
                showUid: _uid,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              RdChip(
                key: const Key('account-export-uid'),
                label: i18n.t('account.export.uid'),
                leading: Icon(
                  _uid
                      ? Icons.check_box_outlined
                      : Icons.check_box_outline_blank,
                  size: 16,
                  color: _uid ? RdColors.accentText : RdColors.text3,
                ),
                height: height,
                selected: _uid,
                onPressed: () => setState(() => _uid = !_uid),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: RdButton(
                  key: const Key('account-export-save'),
                  label: i18n.t('account.export.save'),
                  icon: Icons.download_outlined,
                  variant: RdButtonVariant.primary,
                  height: height,
                  busy: _saving,
                  onPressed: _saving ? null : _save,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The card that is saved: the account, its totals and a row per rarity. It
/// has a fixed width and no artwork, which would have to load first.
class AccountPicture extends StatelessWidget {
  const AccountPicture({
    required this.profile,
    required this.roster,
    required this.i18n,
    required this.showUid,
    super.key,
  });

  static const width = 640.0;

  final AccountProfile profile;
  final Roster roster;
  final NexusI18n i18n;
  final bool showUid;

  @override
  Widget build(BuildContext context) {
    final region = accountRegionOf(profile);
    final joined = profile.registeredAt;
    final days = accountDays(profile, profile.syncedAt);
    final counts = roster.counts();
    final sixStars = roster.counts(rarity: 6);
    final date = DateFormat('yyyy-MM-dd');
    String elite(int value) => i18n.t('account.stats.elite', {'value': value});
    String mastery(int value) =>
        i18n.t('account.stats.mastery', {'value': value});

    final figures = [
      (
        i18n.t('account.stats.owned'),
        '${counts.owned}',
        '/ ${counts.total}',
      ),
      (elite(2), '${counts.elites[2]}', null),
      (i18n.t('account.stats.maxLevel'), '${counts.maxLevel}', null),
      (i18n.t('account.stats.fullPotential'), '${counts.fullPotential}', null),
      (i18n.t('account.stats.mastered'), '${counts.masteredOperators}', null),
      (
        i18n.t('account.stats.mastery3Skills'),
        '${counts.masteries[2]}',
        null,
      ),
      (
        i18n.t('account.stats.modules'),
        '${counts.unlockedModules}',
        '/ ${counts.modules}',
      ),
      (
        i18n.t('account.stats.lastStage'),
        '${counts.lastStageModules}',
        '/ ${counts.modules}',
      ),
    ];
    final columns = <(String, String? Function(RosterCounts))>[
      (i18n.t('account.stats.owned'), (c) => '${c.owned}/${c.total}'),
      (elite(2), (c) => c.lastElite < 2 ? null : '${c.elites[2]}'),
      (i18n.t('account.stats.maxLevel'), (c) => '${c.maxLevel}'),
      (i18n.t('account.stats.fullPotential'), (c) => '${c.fullPotential}'),
      (mastery(3), (c) => c.canMaster ? '${c.masteries[2]}' : null),
      (
        i18n.t('account.stats.moduleStage', {
          'value': RosterCounts.moduleLastStage,
        }),
        (c) => c.modules == 0 ? null : '${c.lastStageModules}',
      ),
    ];

    // The picture looks the same whatever text size the device uses.
    return MediaQuery.withNoTextScaling(
      child: Container(
        width: width,
        padding: const EdgeInsets.all(28),
        color: RdColors.bg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        accountNameOf(profile),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: RdColors.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          'Lv.${profile.level}',
                          i18n.t('account.summary.server', {
                            'server': region == null
                                ? profile.region.toUpperCase()
                                : regionLabels[region],
                          }),
                          if (showUid) 'UID ${profile.uid}',
                        ].join(' · '),
                        style: RdText.secondary,
                      ),
                      if (joined != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          i18n.t('account.summary.joined', {
                            'date': date.format(joined),
                            'days': formatWholeNumber(days!),
                          }),
                          style: RdText.small,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                SixStarRing(
                  owned: sixStars.owned,
                  total: sixStars.total,
                  label: i18n.t('account.summary.sixStars'),
                  size: 92,
                ),
              ],
            ),
            const SizedBox(height: 20),
            RdAutoGrid(
              columns: 4,
              gap: 8,
              equalHeight: true,
              children: [
                for (final (label, value, detail) in figures)
                  AccountFigure(label: label, value: value, detail: detail),
              ],
            ),
            const SizedBox(height: 18),
            _table(columns),
            const SizedBox(height: 16),
            Text(
              'ArknightsNexus · ${i18n.t('account.summary.syncedAt', {
                    'time': date.format(profile.syncedAt),
                  })}',
              style: RdText.small,
            ),
          ],
        ),
      ),
    );
  }

  Widget _table(List<(String, String? Function(RosterCounts))> columns) {
    Widget cell(Widget child, {bool first = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Align(
            alignment: first ? Alignment.centerLeft : Alignment.centerRight,
            child: child,
          ),
        );
    const header = TextStyle(fontSize: 12, color: RdColors.text3);
    return Table(
      columnWidths: {
        0: const FlexColumnWidth(0.7),
        // The longest heading.
        columns.length: const FlexColumnWidth(1.25),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: const TableBorder(
        horizontalInside: BorderSide(color: RdColors.hairline),
      ),
      children: [
        TableRow(
          children: [
            cell(
              Text(i18n.t('account.stats.rarity'), style: header),
              first: true,
            ),
            for (final (label, _) in columns)
              cell(Text(label, textAlign: TextAlign.end, style: header)),
          ],
        ),
        for (var rarity = 6; rarity >= 1; rarity--) _row(rarity, columns, cell),
      ],
    );
  }

  TableRow _row(
    int rarity,
    List<(String, String? Function(RosterCounts))> columns,
    Widget Function(Widget child, {bool first}) cell,
  ) {
    final counts = roster.counts(rarity: rarity);
    return TableRow(
      children: [
        cell(
          Text(
            '$rarity★',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: RdColors.rarity,
            ),
          ),
          first: true,
        ),
        for (final (_, value) in columns)
          cell(
            Text(
              value(counts) ?? '—',
              style: RdText.mono(
                fontSize: 14,
                color: value(counts) == null ? RdColors.text3 : RdColors.text,
              ),
            ),
          ),
      ],
    );
  }
}
