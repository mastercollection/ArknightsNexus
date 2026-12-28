import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../domain/account_profile.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import 'home_ticker.dart';

/// The game account on home: name, level, sanity by now and the age of the
/// import, or a call to link one. Opens the account page either way.
///
/// Nothing while the user data is read or when it cannot be read: neither
/// "linked" nor "not linked" would be true. Nor in a build that cannot link
/// one, whose account page only says so. [gap] is the space kept above
/// the card.
class HomeAccountCard extends ConsumerWidget {
  const HomeAccountCard({required this.compact, this.gap = 0, super.key});

  final bool compact;
  final double gap;

  static void _open(BuildContext context) => context.push('/account');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProfileProvider);
    if (!account.hasValue || account.hasError) {
      return const SizedBox.shrink();
    }
    final i18n = ref.watch(i18nProvider);
    final profile = account.value;
    if (profile == null && !ref.watch(accountImportSupportedProvider)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: EdgeInsets.only(top: gap),
      child: profile == null
          ? _notLinked(context, i18n)
          : HomeTicker(
              clock: ref.watch(eventsClockProvider),
              builder: (context, now) => _linked(context, i18n, profile, now),
            ),
    );
  }

  Widget _title(NexusI18n i18n) => Semantics(
        header: true,
        child: Text(
          i18n.t('rd.home.account.title'),
          style: RdText.sectionTitle,
        ),
      );

  Widget _notLinked(BuildContext context, NexusI18n i18n) {
    return RdCard(
      key: const Key('home-account'),
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(i18n),
          const SizedBox(height: 6),
          Text(
            i18n.t('rd.home.account.unlinked'),
            style: const TextStyle(
              fontSize: 13,
              height: 1.5,
              color: RdColors.text3,
            ),
          ),
          const SizedBox(height: 12),
          RdButton(
            key: const Key('home-account-link'),
            label: i18n.t('rd.home.account.link'),
            icon: Icons.link,
            variant: RdButtonVariant.tonal,
            height: compact ? 44 : 40,
            expand: true,
            onPressed: () => _open(context),
          ),
        ],
      ),
    );
  }

  Widget _linked(
    BuildContext context,
    NexusI18n i18n,
    AccountProfile profile,
    DateTime now,
  ) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(RdRadii.card),
      side: const BorderSide(color: RdColors.line2),
    );
    return Semantics(
      button: true,
      child: Material(
        key: const Key('home-account'),
        color: RdColors.card,
        shape: shape,
        child: InkWell(
          key: const Key('home-account-open'),
          customBorder: shape,
          onTap: () => _open(context),
          child: Padding(
            padding: EdgeInsets.all(compact ? 16 : 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _title(i18n)),
                    RdPill(label: profile.region.toUpperCase()),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: RdColors.text3,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.nickName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: RdColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Lv.${profile.level}',
                            style: RdText.mono(
                              fontSize: 13,
                              color: RdColors.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // An account without a sanity cap was imported without
                    // its status.
                    if (profile.maxAp > 0) ...[
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            i18n.t('rd.home.account.sanity'),
                            style: RdText.small,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${profile.currentAp(now)}/${profile.maxAp}',
                            key: const Key('home-account-sanity'),
                            style: RdText.mono(fontSize: 18),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  homeSyncAge(i18n, now.difference(profile.syncedAt)),
                  key: const Key('home-account-age'),
                  style: RdText.small,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How long ago the account was imported, in the largest whole unit.
String homeSyncAge(NexusI18n i18n, Duration age) {
  if (age.inMinutes < 1) {
    // A clock set back gives a negative age.
    return i18n.t('rd.home.account.age.now');
  }
  if (age.inHours < 1) {
    return i18n.t('rd.home.account.age.minutes', {'count': age.inMinutes});
  }
  if (age.inDays < 1) {
    return i18n.t('rd.home.account.age.hours', {'count': age.inHours});
  }
  return i18n.t('rd.home.account.age.days', {'count': age.inDays});
}
