import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_tool.dart';
import '../shared/region_async.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'medal_sheet.dart';
import 'medals_catalog.dart';
import 'medals_format.dart';
import 'medals_providers.dart';
import 'medals_tool.dart';
import 'medals_widgets.dart';

/// `/tools/medals?set=<medalGroupId>`: one set with its text, the events that
/// give it and its medals, the advanced ones after those they better.
class MedalSetScreen extends ConsumerWidget {
  const MedalSetScreen({required this.setId, super.key});

  final String setId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(medalsCatalogProvider).orLoading;
    final catalog = async.valueOrNull;
    final set = catalog?.set(setId);
    return RdToolPage(
      title: set?.name ?? i18n.t('medals.tool.title'),
      subtitle: set == null ? null : catalog!.data.type(set.typeId)?.name,
      backTooltip: i18n.t('kit.back'),
      backFallback: medalsTool.path,
      child: catalog == null
          ? async.hasError
              ? ToolFailureView(
                  i18n: i18n,
                  error: async.error!,
                  onRetry: () => ref.invalidate(medalsDataOfProvider),
                )
              : RdToolLoading(i18n: i18n)
          : set == null
              ? ToolMissingView(
                  title: i18n.t('medals.missing.set'),
                  message: i18n.t('common.missing.message'),
                  label: i18n.t('medals.missing.action'),
                  path: medalsTool.path,
                )
              : _SetBody(catalog: catalog, set: set),
    );
  }
}

class _SetBody extends ConsumerWidget {
  const _SetBody({required this.catalog, required this.set});

  final MedalsCatalog catalog;
  final MedalSet set;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final medals = catalog.medalsOf(set);
    final events = ref.watch(nexusToolsProvider).offers(eventsTool)
        ? catalog.events(set.eventIds)
        : const <MedalEvent>[];
    final source = set.unreleasedSource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (source != null || set.description.isNotEmpty || events.isNotEmpty)
          RdCard.tile(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (source != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MedalUnreleasedBadge(
                      source: source,
                      i18n: i18n,
                      small: false,
                      noteKey: 'medals.unreleased.setNote',
                    ),
                  ),
                  const SizedBox(height: 10),
                  RdNotice(
                    text: i18n.t(
                      'medals.unreleased.setNote',
                      {'source': source.toUpperCase()},
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (set.description.isNotEmpty)
                  SelectableText(
                    set.description,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.6,
                      color: RdColors.text2,
                    ),
                  ),
                if (events.isNotEmpty) ...[
                  if (set.description.isNotEmpty) const SizedBox(height: 14),
                  RdAutoGrid(
                    minTileWidth: 260,
                    gap: 8,
                    children: [
                      for (final event in events)
                        medalEventLink(i18n, event, context.push),
                    ],
                  ),
                ],
              ],
            ),
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            RdHeading(i18n.t('medals.tool.title')),
            const SizedBox(width: 8),
            Text(
              medalCountText(i18n, medals, isAhead: source != null),
              style: RdText.muted,
            ),
          ],
        ),
        const SizedBox(height: 10),
        MedalsGrid(catalog: catalog, medals: medals, linksSet: false),
      ],
    );
  }
}

/// A few medals in a grid that has its full height, with their whole
/// conditions: medals of a set often differ in the last words only. The
/// codex's own grid is lazy and cuts them.
class MedalsGrid extends StatelessWidget {
  const MedalsGrid({
    required this.catalog,
    required this.medals,
    this.linksSet = true,
    this.color = RdColors.card,
    super.key,
  });

  final MedalsCatalog catalog;
  final List<Medal> medals;
  final bool linksSet;
  final Color color;

  @override
  Widget build(BuildContext context) => RdAutoGrid(
        minTileWidth: MedalTile.minWidth(context),
        gap: context.rdLayout == RdLayout.compact ? 8 : 12,
        equalHeight: true,
        children: [
          for (final medal in medals)
            MedalTile(
              key: ValueKey(medal.id),
              medal: medal,
              color: color,
              whole: true,
              onTap: () => showMedalSheet(
                context,
                catalog: catalog,
                medal: medal,
                linksSet: linksSet,
              ),
            ),
        ],
      );
}
