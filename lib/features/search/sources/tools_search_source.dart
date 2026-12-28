import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../i18n/nexus_i18n.dart';
import '../../tools/nexus_tool.dart';
import '../../tools/tool_registry.dart';
import '../search_match.dart';
import 'search_source.dart';

/// The available tools, all of them while nothing is typed.
class ToolsSearchSource extends SearchSource {
  const ToolsSearchSource();

  @override
  String get id => 'tools';

  @override
  String get titleKey => 'search.group.tools';

  @override
  IconData get icon => Icons.widgets_outlined;

  @override
  bool available(Ref ref) => ref.watch(toolsHubEnabledProvider);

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
    // The hub's order.
    final tools = [
      for (final tool in ref.watch(nexusToolsProvider))
        if (tool.available) tool,
    ]..sort((a, b) {
        final byGroup = a.group.index.compareTo(b.group.index);
        if (byGroup != 0) {
          return byGroup;
        }
        final byOrder = a.order.compareTo(b.order);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    return SearchIndex([for (final tool in tools) _entry(tool, i18n)]);
  }

  SearchEntry<SearchHit> _entry(NexusTool tool, NexusI18n i18n) {
    final summary = i18n.t(tool.summaryKey);
    final keywordsKey = 'search.keywords.${tool.id}';
    final keywords = i18n.t(keywordsKey);
    return SearchEntry(
      SearchHit(
        sourceId: id,
        // The slug: it is the page's address.
        id: tool.slug,
        title: i18n.t(tool.titleKey),
        subtitle: searchSubtitle([summary]),
        icon: tool.icon,
      ),
      id: tool.slug,
      names: [i18n.t(tool.titleKey)],
      details: [summary],
      keywords: [
        tool.id,
        if (keywords != keywordsKey) ...keywords.split(', '),
      ],
    );
  }

  @override
  String locationOf(String hitId) => '/tools/$hitId';

  /// Like the rail and the hub: a section's page replaces the stack.
  @override
  void open(BuildContext context, SearchHit hit) =>
      GoRouter.of(context).go(locationOf(hit.id));
}
