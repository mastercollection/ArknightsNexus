import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../data_sources/region_code.dart';
import '../../domain/account_profile.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'account_widgets.dart';
import 'roster.dart';

/// The server [profile] is on; null for one this app does not know.
RegionCode? accountRegionOf(AccountProfile profile) => RegionCode.values
    .where((region) => region.value == profile.region)
    .firstOrNull;

/// `Doctor#1234`.
String accountNameOf(AccountProfile profile) => profile.nickNumber.isEmpty
    ? profile.nickName
    : '${profile.nickName}#${profile.nickNumber}';

/// Whole days since the account was registered; null when it is not known.
int? accountDays(AccountProfile profile, DateTime now) {
  final joined = profile.registeredAt;
  return joined == null ? null : now.difference(joined).inDays;
}

/// The imported account: who it is, what it has, and what can be done with
/// it.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    required this.profile,
    required this.roster,
    required this.i18n,
    required this.compact,
    required this.onExport,
    required this.onShare,
    required this.onResync,
    required this.onRemove,
    super.key,
  });

  final AccountProfile profile;

  /// Null while the region's data loads or when there is none.
  final Roster? roster;
  final NexusI18n i18n;
  final bool compact;

  /// Null while there is nothing to export.
  final VoidCallback? onExport;
  final VoidCallback onShare;
  final VoidCallback onResync;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final region = accountRegionOf(profile);
    final joined = profile.registeredAt;
    final counts = roster?.counts();
    final sixStars = roster?.counts(rarity: 6);

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            Text(
              accountNameOf(profile),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: RdColors.text,
              ),
            ),
            Text('Lv.${profile.level}', style: RdText.mono(fontSize: 15)),
            RdPill(
              key: const Key('account-server'),
              label: i18n.t('account.summary.server', {
                'server': region == null
                    ? profile.region.toUpperCase()
                    : regionLabels[region],
              }),
              color: RdColors.accentSoft,
              textColor: RdColors.accentText,
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text('UID ${profile.uid}', style: RdText.secondary),
            ),
            RdIconButton(
              key: const Key('account-copy-uid'),
              icon: Icons.copy,
              iconSize: 15,
              size: compact ? 44 : 32,
              filled: false,
              tooltip: i18n.t('account.summary.copyUid'),
              onPressed: () => copyAccountText(
                context,
                i18n,
                profile.uid,
                done: i18n.t('account.summary.uidCopied'),
              ),
            ),
          ],
        ),
        if (joined != null)
          Text(
            i18n.t('account.summary.joined', {
              'date': DateFormat('yyyy-MM-dd').format(joined),
              'days': formatWholeNumber(accountDays(profile, now)!),
            }),
            style: RdText.small,
          ),
      ],
    );

    final buttonHeight = compact ? 48.0 : 40.0;
    final actions = [
      RdButton(
        key: const Key('account-export'),
        label: i18n.t('account.export.open'),
        icon: Icons.image_outlined,
        variant: RdButtonVariant.tonal,
        height: buttonHeight,
        expand: compact,
        onPressed: onExport,
      ),
      RdButton(
        key: const Key('account-share'),
        label: i18n.t('account.share.open'),
        icon: Icons.ios_share,
        variant: RdButtonVariant.tonal,
        height: buttonHeight,
        expand: compact,
        onPressed: onShare,
      ),
      if (accountImportSupported)
        RdButton(
          key: const Key('account-resync'),
          label: i18n.t('account.summary.resync'),
          icon: Icons.refresh,
          height: buttonHeight,
          expand: compact,
          onPressed: onResync,
        ),
      RdButton(
        key: const Key('account-remove'),
        label: i18n.t('account.summary.remove'),
        variant: RdButtonVariant.ghost,
        height: buttonHeight,
        expand: compact,
        onPressed: onRemove,
      ),
    ];

    return AccountCard(
      compact: compact,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: identity),
            if (sixStars != null) ...[
              const SizedBox(width: 12),
              SixStarRing(
                key: const Key('account-six-star-ring'),
                owned: sixStars.owned,
                total: sixStars.total,
                label: i18n.t('account.summary.sixStars'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        RdAutoGrid(
          minTileWidth: compact ? 140 : 150,
          gap: compact ? 8 : 10,
          children: [
            for (final (label, value, detail)
                in accountFigures(i18n, profile, counts, now))
              AccountFigure(label: label, value: value, detail: detail),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          i18n.t('account.summary.syncedAt', {
            'time': DateFormat('yyyy-MM-dd HH:mm').format(profile.syncedAt),
          }),
          style: RdText.small,
        ),
        const SizedBox(height: 10),
        if (compact)
          RdAutoGrid(columns: 2, gap: 8, equalHeight: true, children: actions)
        else
          Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    );
  }
}

/// The figures of the profile card: label, number and what it is out of.
List<(String, String, String?)> accountFigures(
  NexusI18n i18n,
  AccountProfile profile,
  RosterCounts? counts,
  DateTime now,
) =>
    [
      if (counts != null) ...[
        (
          i18n.t('account.stats.total'),
          '${counts.owned}',
          '/ ${counts.total}',
        ),
        (
          i18n.t('account.stats.elite', {'value': 2}),
          '${counts.elites[2]}',
          null
        ),
      ],
      (
        i18n.t('account.summary.ap'),
        '${profile.currentAp(now)}',
        '/ ${profile.maxAp}',
      ),
      (i18n.t('account.summary.lmd'), formatWholeNumber(profile.gold), null),
      (
        i18n.t('account.summary.orundum'),
        formatWholeNumber(profile.orundum),
        null,
      ),
      (
        i18n.t('account.summary.originium'),
        formatWholeNumber(profile.originium),
        null,
      ),
    ];
