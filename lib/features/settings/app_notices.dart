import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'app_update_status.dart';
import 'changelog.dart';
import 'changelog_sheet.dart';

/// Shows what the app itself has to say (a new version, what changed) below
/// the page the shell shows, so it covers nothing. One message at a time; a
/// closed one does not come back, and the settings keep its action.
class AppNotices extends ConsumerWidget {
  const AppNotices({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(appUpdateProvider);
    final news = ref.watch(whatsNewProvider).valueOrNull;
    final compact = context.rdLayout == RdLayout.compact;

    Widget? notice;
    if (update.available && !update.dismissed) {
      final i18n = ref.watch(i18nProvider);
      final notifier = ref.read(appUpdateProvider.notifier);
      notice = _NoticeBar(
        key: const Key('app-notice-update'),
        icon: Icons.system_update_alt,
        text: i18n.t('rd.settings.updateReady'),
        actionLabel: i18n.t('rd.settings.reload'),
        onAction: notifier.reload,
        busy: update.reloading,
        closeLabel: i18n.t('kit.viewer.close'),
        onClose: notifier.dismiss,
      );
    } else if (news != null && news.hasNews) {
      final i18n = ref.watch(i18nProvider);
      notice = _NoticeBar(
        key: const Key('app-notice-news'),
        icon: Icons.auto_awesome_outlined,
        text: i18n.t('rd.settings.updated', {'version': news.version!}),
        actionLabel: i18n.t('rd.settings.whatsNew'),
        onAction: () => unawaited(showChangelogSheet(context)),
        closeLabel: i18n.t('kit.viewer.close'),
        onClose: ref.read(whatsNewProvider.notifier).markSeen,
      );
    }

    // The page keeps its place in the tree, and so its state, when a notice
    // comes or goes. On phones the tab bar below deals with the safe area.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: notice != null && !compact,
            child: child,
          ),
        ),
        if (notice != null)
          SafeArea(
            top: false,
            left: false,
            bottom: !compact,
            child: notice,
          ),
      ],
    );
  }
}

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
    required this.closeLabel,
    required this.onClose,
    this.busy = false,
    super.key,
  });

  final IconData icon;
  final String text;
  final String actionLabel;
  final VoidCallback onAction;
  final bool busy;
  final String closeLabel;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: RdColors.surface2,
        shape: const Border(top: BorderSide(color: RdColors.accentLine)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(compact ? 16 : 24, 8, 8, 8),
          child: Row(
            children: [
              Icon(icon, size: 20, color: RdColors.accentHover),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: RdColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              RdButton(
                key: const Key('app-notice-action'),
                label: actionLabel,
                variant: RdButtonVariant.tonal,
                height: compact ? 44 : 40,
                busy: busy,
                onPressed: onAction,
              ),
              const SizedBox(width: 4),
              RdIconButton(
                key: const Key('app-notice-close'),
                icon: Icons.close,
                tooltip: closeLabel,
                filled: false,
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
