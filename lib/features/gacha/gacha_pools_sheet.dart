import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/app_prefs.dart';
import 'gacha_providers.dart';
import 'gacha_widgets.dart';

/// Lets the user choose one of the region's banners. Those of the region
/// ahead are listed while the app shows unreleased content.
Future<GachaPool?> showGachaPoolsSheet(
  BuildContext context, {
  String? selected,
}) {
  return showRdSheet<GachaPool>(
    context: context,
    maxWidth: 680,
    dialogMaxHeight: 760,
    builder: (_) => _PoolsSheet(selected: selected),
  );
}

class _PoolsSheet extends ConsumerStatefulWidget {
  const _PoolsSheet({this.selected});

  final String? selected;

  @override
  ConsumerState<_PoolsSheet> createState() => _PoolsSheetState();
}

class _PoolsSheetState extends ConsumerState<_PoolsSheet> {
  final _query = TextEditingController();
  GachaPoolGroup? _group;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final view = ref.watch(gachaViewProvider).valueOrNull;
    final sheet = RdSheetFrame.isSheet(context);
    final media = MediaQuery.of(context);
    return RdSheetFrame(
      title: i18n.t('gacha.pools.title'),
      closeLabel: i18n.t('kit.viewer.close'),
      sheetHeight: sheet ? media.size.height * 0.88 : null,
      scrollable: false,
      child: view == null
          ? RdToolLoading(i18n: i18n, layout: RdStateLayout.left)
          : _content(view, i18n),
    );
  }

  Widget _content(GachaView view, NexusI18n i18n) {
    final now = ref.read(gachaClockProvider)().millisecondsSinceEpoch ~/ 1000;
    final groups = {
      for (final group in GachaPoolGroup.values)
        if (group != GachaPoolGroup.ahead ||
            ref.watch(includeUnreleasedProvider))
          group: gachaPoolsOf(view.data, group, now),
    }..removeWhere((_, pools) => pools.isEmpty);
    final group = groups.containsKey(_group) ? _group : groups.keys.firstOrNull;
    final needle = _query.text.trim().toLowerCase();
    // A search looks through all of them: who searches for an operator does
    // not know when the banner was.
    final shown = needle.isEmpty
        ? groups[group] ?? const <GachaPool>[]
        : [
            for (final pools in groups.values)
              for (final pool in pools)
                if (_matches(view, i18n, pool, needle)) pool,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdSearchField(
          key: const Key('gacha-pools-search'),
          controller: _query,
          hintText: i18n.t('gacha.pools.search'),
          onChanged: (_) => setState(() {}),
          onCleared: () => setState(() {}),
        ),
        const SizedBox(height: 10),
        RdSegmented<GachaPoolGroup>(
          segments: [
            for (final MapEntry(:key, :value) in groups.entries)
              RdSegment(
                key,
                i18n.t(
                  'gacha.pools.group.${key.name}',
                  {'count': value.length},
                ),
                key: Key('gacha-pools-${key.name}'),
              ),
          ],
          selected: needle.isEmpty ? group : null,
          onChanged: (value) => setState(() {
            _group = value;
            _query.clear();
          }),
        ),
        if (needle.isEmpty && group == GachaPoolGroup.ahead) ...[
          const SizedBox(height: 10),
          RdNotice(text: i18n.t('gacha.pools.ahead.note')),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: shown.isEmpty
              ? Align(
                  alignment: Alignment.topCenter,
                  child: RdStatePanel(
                    kind: RdStateKind.empty,
                    title: i18n.t('gacha.pools.none'),
                  ),
                )
              : ListView.separated(
                  key: PageStorageKey('gacha-pools-$group-$needle'),
                  itemCount: shown.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _PoolRow(
                    key: Key('gacha-pool-${shown[index].id}'),
                    pool: shown[index],
                    view: view,
                    i18n: i18n,
                    selected: shown[index].id == widget.selected,
                  ),
                ),
        ),
      ],
    );
  }

  static bool _matches(
    GachaView view,
    NexusI18n i18n,
    GachaPool pool,
    String needle,
  ) {
    bool has(String text) => text.toLowerCase().contains(needle);
    return has(pool.name) ||
        has(gachaKindLabel(i18n, pool)) ||
        [...pool.featured6, ...pool.featured5].any(
          (id) =>
              has(view.nameOf(id)) || has(view.operators[id]?.codename ?? ''),
        );
  }
}

class _PoolRow extends StatelessWidget {
  const _PoolRow({
    required this.pool,
    required this.view,
    required this.i18n,
    required this.selected,
    super.key,
  });

  final GachaPool pool;
  final GachaView view;
  final NexusI18n i18n;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final featured = [...pool.featured6, ...pool.featured5];
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? RdColors.accentSoft : RdColors.surface3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RdRadii.inner),
          side: selected
              ? const BorderSide(color: RdColors.accentLine)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).pop(pool),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  pool.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: RdColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                GachaPoolTags(pool: pool, i18n: i18n),
                if (featured.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final id in featured) _operator(id),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _operator(String id) {
    final name = view.nameOf(id);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RdPortrait(charId: id, name: name, size: 28, radius: 6),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            pool.inferred.contains(id)
                ? i18n.t('gacha.inferred.name', {'name': name})
                : name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: pool.featured6.contains(id)
                  ? RdColors.rarity
                  : RdColors.accentHover,
            ),
          ),
        ),
      ],
    );
  }
}
