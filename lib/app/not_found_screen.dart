import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/tools/nexus_tool.dart';
import '../features/tools/tool_registry.dart';
import '../i18n/nexus_i18n.dart';
import '../ui/redesign/rd_widgets.dart';
import 'shell.dart';

/// What an address without a page shows, inside the app's frame: an old or
/// mistyped link. It leads to the tool the address begins with, else to the
/// tools, else home.
class NotFoundScreen extends ConsumerWidget {
  const NotFoundScreen({required this.location, super.key});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final path = Uri.parse(location).path;
    final tool = [
      for (final NexusTool tool in ref.watch(nexusToolsProvider))
        if (tool.available && path.startsWith('${tool.path}/')) tool,
    ].firstOrNull;
    final (target, name) = tool != null
        ? (tool.path, i18n.t(tool.titleKey))
        : ref.watch(toolsHubEnabledProvider)
            ? (
                NexusSection.tools.path,
                i18n.t(NexusSection.tools.labelKey),
              )
            : (NexusSection.home.path, i18n.t(NexusSection.home.labelKey));
    // go_router's own handling of back needs a page with a route.
    return BackButtonListener(
      onBackButtonPressed: () async {
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          // The search or another dialog over this page.
          await navigator.maybePop();
        } else {
          context.go(target);
        }
        return true;
      },
      child: RdToolPage(
        title: i18n.t('shell.missing.title'),
        backTooltip: i18n.t('kit.back'),
        backFallback: target,
        child: ToolMissingView(
          title: i18n.t('shell.missing.message'),
          message: i18n.t('shell.missing.hint'),
          label: i18n.t('shell.missing.open', {'page': name}),
          path: target,
        ),
      ),
    );
  }
}
