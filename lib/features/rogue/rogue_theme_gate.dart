import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import 'rogue_providers.dart';
import 'rogue_tool.dart';

/// Whether the selected region's list of themes is there and [topicId] is
/// not in it: a mistyped address, or a theme another region has.
bool isRogueThemeMissing(WidgetRef ref, String topicId) {
  final index = ref.watch(rogueIndexProvider).valueOrNull;
  return index != null && index.topic(topicId) == null;
}

/// The content of a page of one theme. Without the theme there is no file to
/// load, so [child] would report a failure that no retry can mend; this says
/// what is wrong instead. When the list of themes cannot be read, [child]
/// has to find out by itself.
class RogueThemeGate extends ConsumerWidget {
  const RogueThemeGate({required this.topicId, required this.child, super.key});

  final String topicId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    Widget top(Widget child) =>
        Align(alignment: Alignment.topCenter, child: child);
    if (isRogueThemeMissing(ref, topicId)) {
      return top(
        ToolMissingView(
          title: i18n.t('rogue.topic.missing'),
          label: i18n.t('rogue.topic.toList'),
          path: rogueTool.path,
        ),
      );
    }
    final index = ref.watch(rogueIndexProvider).orLoading;
    return index.isLoading && !index.hasValue
        ? top(RdToolLoading(i18n: i18n))
        : child;
  }
}
