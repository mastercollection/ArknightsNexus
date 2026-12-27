import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_tool.dart';

/// `/tools/stories/:setId`: a placeholder that W3-STORIES replaces.
class StorySetScreen extends ConsumerWidget {
  const StorySetScreen({
    required this.setId,
    super.key,
  });

  static const routeName = 'story-set';

  final String setId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return RdToolPage(
      title: i18n.t(storiesTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      backFallback: storiesTool.path,
      child: RdToolLoading(i18n: i18n),
    );
  }
}
