import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'changelog.dart';

/// Shows what each version changed and counts all of it as seen.
Future<void> showChangelogSheet(BuildContext context) {
  final container = ProviderScope.containerOf(context, listen: false);
  final i18n = container.read(i18nProvider);
  final entries = container.read(changelogProvider).valueOrNull ?? const [];
  final unseen =
      container.read(whatsNewProvider).valueOrNull?.unseen ?? const <String>{};
  unawaited(container.read(whatsNewProvider.notifier).markSeen());
  return showRdSheet<void>(
    context: context,
    maxWidth: 560,
    dialogMaxHeight: 640,
    builder: (context) => RdSheetFrame(
      title: i18n.t('rd.settings.whatsNew'),
      closeLabel: i18n.t('kit.viewer.close'),
      closeKey: const Key('changelog-close'),
      child: Column(
        key: const Key('changelog-entries'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, entry) in entries.indexed) ...[
            if (index > 0)
              const Divider(
                height: 33,
                thickness: 1,
                color: RdColors.hairline,
              ),
            _EntryView(
              entry: entry,
              lines: entry.linesFor(i18n.locale),
              newLabel: unseen.contains(entry.version)
                  ? i18n.t('rd.settings.newBadge')
                  : null,
            ),
          ],
        ],
      ),
    ),
  );
}

class _EntryView extends StatelessWidget {
  const _EntryView({
    required this.entry,
    required this.lines,
    required this.newLabel,
  });

  final ChangelogEntry entry;
  final List<String> lines;
  final String? newLabel;

  @override
  Widget build(BuildContext context) {
    const lineStyle =
        TextStyle(fontSize: 14, height: 1.55, color: RdColors.text2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                entry.version,
                style: RdText.mono(fontSize: 15, color: RdColors.text),
              ),
              if (newLabel != null) SettingsNewBadge(label: newLabel!),
              if (entry.date.isNotEmpty)
                Text(
                  entry.date,
                  style: RdText.mono(fontSize: 12, color: RdColors.text3),
                ),
            ],
          ),
        ),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const ExcludeSemantics(child: Text('•', style: lineStyle)),
                const SizedBox(width: 10),
                Expanded(child: Text(line, style: lineStyle)),
              ],
            ),
          ),
      ],
    );
  }
}

/// "NEW" mark of news the user has not opened yet.
class SettingsNewBadge extends StatelessWidget {
  const SettingsNewBadge({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) => RdPill(
        label: label,
        color: RdColors.accentSoft,
        textColor: RdColors.accentText,
        fontSize: 11,
      );
}
