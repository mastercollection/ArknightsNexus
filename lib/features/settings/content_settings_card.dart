import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/region_code.dart';
import '../../domain/penguin_matrix.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import 'settings_card.dart';

/// The stored preferences every list, picker and tool reads: whether
/// unreleased content shows, and whose drop statistics count.
class ContentSettingsCard extends ConsumerWidget {
  const ContentSettingsCard({required this.compact, super.key});

  final bool compact;

  /// Menu value of "follow the region"; a menu cannot return null.
  static const _followRegion = 'region';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final region = ref.watch(regionProvider);
    final includeUnreleased = ref.watch(includeUnreleasedProvider);
    final chosen = ref.watch(userPrefsProvider).valueOrNull?.penguinServer;
    final regionServer = defaultPenguinServer(region);

    Future<void> save(
      Future<void> Function(UserPrefsNotifier prefs) set,
    ) async {
      try {
        await set(ref.read(userPrefsProvider.notifier));
      } catch (error) {
        if (context.mounted) {
          showNexusMessage(context, '$error', type: NexusMessageType.error);
        }
      }
    }

    String serverName(PenguinServer server) =>
        i18n.t('rd.settings.server.${server.name}');

    return SettingsCard(
      compact: compact,
      title: i18n.t('rd.settings.contentTitle'),
      children: [
        _SwitchRow(
          key: const Key('settings-include-unreleased'),
          label: i18n.t('rd.settings.unreleased'),
          note: i18n.t('rd.settings.unreleasedNote'),
          value: includeUnreleased,
          onChanged: (value) =>
              save((prefs) => prefs.setIncludeUnreleased(value)),
        ),
        const SizedBox(height: 12),
        const Divider(height: 1, thickness: 1, color: RdColors.hairline),
        const SizedBox(height: 14),
        ExcludeSemantics(
          child: Text(
            i18n.t('rd.settings.server'),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: RdColors.text,
            ),
          ),
        ),
        const SizedBox(height: 8),
        RdSelect<String>(
          key: const Key('settings-penguin-server'),
          label: i18n.t('rd.settings.server'),
          height: compact ? 48 : 40,
          fontSize: compact ? 15 : 14,
          value: chosen?.name ?? _followRegion,
          options: [
            RdSelectOption(
              _followRegion,
              i18n.t('rd.settings.serverFollow', {
                'server': serverName(regionServer),
              }),
            ),
            for (final server in PenguinServer.values)
              RdSelectOption(server.name, serverName(server)),
          ],
          onChanged: (name) => save(
            (prefs) => prefs.setPenguinServer(
              PenguinServer.values.where((s) => s.name == name).firstOrNull,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          [
            i18n.t('rd.settings.serverNote'),
            if (region == RegionCode.tw && chosen == null)
              i18n.t('rd.settings.serverNoteTw'),
          ].join('\n'),
          style: _noteStyle,
        ),
      ],
    );
  }
}

const _noteStyle = TextStyle(fontSize: 13, height: 1.5, color: RdColors.text3);

/// A labelled on/off setting; the whole row toggles it.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.note,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String label;
  final String note;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      hint: note,
      excludeSemantics: true,
      onTap: () => onChanged(!value),
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.control),
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: RdColors.text,
                      ),
                    ),
                    Text(note, style: _noteStyle),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 40,
                height: 24,
                padding: const EdgeInsets.all(3),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: value ? RdColors.accent : RdColors.surface3,
                  borderRadius: BorderRadius.circular(RdRadii.pill),
                  border: Border.all(
                    color: value ? RdColors.accent : RdColors.border,
                  ),
                ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: value ? RdColors.onAccent : RdColors.text3,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
