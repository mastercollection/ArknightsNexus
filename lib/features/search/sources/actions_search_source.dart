import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../../ui/redesign/rd_widgets.dart' show failureText;
import '../../shared/region_sync.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// The data sync and the app's pages, all of them while nothing is typed.
class ActionsSearchSource extends SearchSource {
  const ActionsSearchSource();

  static const syncId = 'sync';

  @override
  String get id => 'actions';

  @override
  String get titleKey => 'search.group.actions';

  @override
  IconData get icon => Icons.bolt_outlined;

  @override
  bool available(Ref ref) => true;

  @override
  bool get usesRegionData => false;

  @override
  Future<List<SearchHit>> search(Ref ref, String needle) async {
    final index = _index(ref);
    return needle.isEmpty
        ? [for (final entry in index.entries) entry.value]
        : searchHitsOf(index, needle);
  }

  @override
  Future<SearchHit?> find(Ref ref, String hitId) async =>
      _index(ref)[hitId]?.value;

  SearchIndex<SearchHit> _index(Ref ref) {
    final i18n = ref.watch(i18nProvider);
    final hub = ref.watch(toolsHubEnabledProvider);
    final syncSummary = i18n.t('search.action.sync.summary', {
      'region': regionLabels[ref.watch(regionProvider)],
    });
    return SearchIndex([
      SearchEntry(
        SearchHit(
          sourceId: id,
          id: syncId,
          title: i18n.t('search.action.sync'),
          subtitle: syncSummary,
          icon: Icons.sync,
        ),
        id: syncId,
        names: [i18n.t('search.action.sync')],
        details: [syncSummary],
      ),
      for (final section in NexusSection.values)
        if (hub || section != NexusSection.tools)
          SearchEntry(
            SearchHit(
              sourceId: id,
              id: section.name,
              title: i18n.t(section.labelKey),
              icon: section.icon,
            ),
            id: section.name,
            names: [i18n.t(section.labelKey)],
          ),
    ]);
  }

  @override
  String locationOf(String hitId) =>
      (NexusSection.values.asNameMap()[hitId] ?? NexusSection.home).path;

  /// Pages open like the rail opens them: they replace the stack.
  @override
  void open(BuildContext context, SearchHit hit) {
    if (hit.id == syncId) {
      unawaited(_sync(context));
    } else {
      GoRouter.of(context).go(locationOf(hit.id));
    }
  }

  /// The page below may show nothing of a sync, so messages say that it runs
  /// and how it ended.
  Future<void> _sync(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final i18n = container.read(i18nProvider);
    final running = container.read(regionSyncControllerProvider);
    showNexusMessage(context, i18n.t('common.syncing'));
    if (running) {
      return;
    }
    final error =
        await container.read(regionSyncControllerProvider.notifier).sync();
    if (!context.mounted) {
      return;
    }
    if (error == null) {
      showNexusMessage(
        context,
        i18n.t('home.messages.syncCompleted'),
        type: NexusMessageType.success,
      );
    } else {
      showNexusMessage(
        context,
        failureText(i18n, error),
        type: NexusMessageType.error,
      );
    }
  }
}
