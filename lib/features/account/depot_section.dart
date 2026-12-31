import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_media.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/number_format.dart';
import 'account_providers.dart';
import 'account_widgets.dart';
import 'depot.dart';

/// The currencies and items somebody has, by class. A tile opens the item.
class DepotSection extends ConsumerStatefulWidget {
  const DepotSection({required this.compact, super.key});

  final bool compact;

  @override
  ConsumerState<DepotSection> createState() => _DepotSectionState();
}

class _DepotSectionState extends ConsumerState<DepotSection> {
  final Set<DepotGroup> _open = {};

  Future<void> _openItem(ItemEntry item) async {
    await context.push('/items/${Uri.encodeComponent(item.itemId)}');
    // The amount can be edited there.
    if (mounted) {
      ref.invalidate(storedItemCountsProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final compact = widget.compact;
    final depot = ref.watch(depotProvider).valueOrNull;
    if (depot == null || depot.isEmpty) {
      return const SizedBox.shrink();
    }
    // Three rows on a phone, two on a PC.
    final limit = compact ? 6 : 10;
    return AccountCard(
      key: const Key('account-depot'),
      compact: compact,
      title: i18n.t('account.summary.depot'),
      description: i18n.t('account.depot.description', {
        'count': formatWholeNumber(depot.kinds),
      }),
      children: [
        for (final (index, MapEntry(key: group, value: items))
            in depot.groups.entries.indexed) ...[
          if (index > 0) const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text.rich(
              TextSpan(
                text: i18n.t('account.depot.${group.name}'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text2,
                ),
                children: [
                  TextSpan(
                    text: '  ${items.length}',
                    style: RdText.mono(fontSize: 12, color: RdColors.text3),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          RdAutoGrid(
            minTileWidth: compact ? 148 : 200,
            gap: compact ? 6 : 8,
            equalHeight: true,
            children: [
              for (final item
                  in _open.contains(group) ? items : items.take(limit))
                _DepotItem(
                  key: ValueKey('account-item-${item.itemId}'),
                  item: item,
                  onTap: () => _openItem(item),
                ),
            ],
          ),
          if (items.length > limit) ...[
            const SizedBox(height: 6),
            ShowAllButton(
              key: ValueKey('account-depot-all-${group.name}'),
              i18n: i18n,
              compact: compact,
              open: _open.contains(group),
              count: items.length,
              onPressed: () => setState(() {
                if (!_open.remove(group)) {
                  _open.add(group);
                }
              }),
            ),
          ],
        ],
        if (depot.unknown > 0) ...[
          const SizedBox(height: 12),
          Text(
            i18n.t('account.depot.unknown', {'count': depot.unknown}),
            key: const Key('account-depot-unknown'),
            style: RdText.small,
          ),
        ],
      ],
    );
  }
}

class _DepotItem extends StatelessWidget {
  const _DepotItem({required this.item, required this.onTap, super.key});

  final ItemEntry item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: ItemIcon(
                    itemId: item.itemId,
                    iconId: item.iconId,
                    name: item.name,
                    size: 40,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: RdColors.text2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatWholeNumber(item.ownedCount),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: RdText.mono(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
