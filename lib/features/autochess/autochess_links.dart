import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/autochess.dart';
import '../shared/app_prefs.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'autochess_providers.dart';
import 'autochess_shell.dart';
import 'autochess_tool.dart';

/// The seasons a page outside the tool can lead to: none while the tool is
/// not offered or its index is not loaded.
final autochessLinkedSeasonsProvider = Provider<List<AutochessSeasonInfo>>(
  (ref) {
    if (!ref.watch(nexusToolsProvider).offers(autochessTool)) {
      return const [];
    }
    final index = ref.watch(autochessIndexProvider).valueOrNull;
    return index == null
        ? const []
        : visibleAutochessSeasons(
            index,
            includeUnreleased: ref.watch(includeUnreleasedProvider),
          );
  },
);

/// The season that is the event [eventId]: the two have one id. Null for any
/// other event, which does not load the index for it.
final autochessSeasonOfEventProvider =
    Provider.family<AutochessSeasonInfo?, String>(
  (ref, eventId) => eventId.endsWith('autochess')
      ? ref
          .watch(autochessLinkedSeasonsProvider)
          .where((season) => season.id == eventId)
          .firstOrNull
      : null,
);
