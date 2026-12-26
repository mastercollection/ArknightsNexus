import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'skins_filter.dart';
import 'skins_format.dart';
import 'skins_providers.dart';

/// The gallery's filters: the side column of an expanded layout and the
/// content of the filter sheet elsewhere.
class SkinsFilterPanel extends ConsumerWidget {
  const SkinsFilterPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(skinsFilterProvider);
    final catalog = ref.watch(skinsCatalogProvider).valueOrNull;
    if (catalog == null) {
      return const SizedBox.shrink();
    }
    final counts = catalog.counts(filter);
    void set(SkinsFilter next) =>
        ref.read(skinsFilterProvider.notifier).state = next;
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => set(filter.cleared()),
      children: [
        RdFacetChips<SkinTrait>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('skins.facet.trait'),
            options: [
              for (final MapEntry(key: trait, value: count)
                  in counts.traits.entries)
                RdFacetOption(
                  value: trait,
                  label: skinTraitLabel(i18n, trait),
                  count: count,
                ),
            ],
            selected: filter.traits,
            onChanged: (traits) => set(filter.copyWith(traits: traits)),
          ),
        ),
        RdFacetChips<String>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('skins.facet.obtain'),
            options: [
              for (final MapEntry(key: way, value: count)
                  in counts.obtain.entries)
                RdFacetOption(value: way, label: way, count: count),
            ],
            selected: filter.obtain,
            onChanged: (obtain) => set(filter.copyWith(obtain: obtain)),
          ),
        ),
        RdFacetChips<String>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('skins.facet.brand'),
            options: [
              for (final MapEntry(key: id, value: count)
                  in counts.brands.entries)
                RdFacetOption(
                  value: id,
                  label: catalog.data.brand(id)?.name ?? id,
                  count: count,
                ),
            ],
            selected: filter.brands,
            onChanged: (brands) => set(filter.copyWith(brands: brands)),
          ),
        ),
      ],
    );
  }
}

/// The panel as a side column. It is taller than most windows, so it scrolls
/// and its scrollbar always shows.
class SkinsFilterColumn extends StatefulWidget {
  const SkinsFilterColumn({super.key});

  /// The room the scrollbar takes next to the card.
  static const gutter = 12.0;

  @override
  State<SkinsFilterColumn> createState() => _SkinsFilterColumnState();
}

class _SkinsFilterColumnState extends State<SkinsFilterColumn> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      // Desktops would add a second scrollbar of their own.
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsetsDirectional.only(
            end: SkinsFilterColumn.gutter,
            bottom: 24,
          ),
          child: const RdCard.tile(child: SkinsFilterPanel()),
        ),
      ),
    );
  }
}

/// Opens the filter sheet; lit while a filter is set.
class SkinsFilterButton extends ConsumerWidget {
  const SkinsFilterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final active = ref.watch(
      skinsFilterProvider.select((filter) => filter.activeCount),
    );
    final title = i18n.t('kit.filter.title');
    return RdIconButton(
      key: const Key('skins-filter-button'),
      icon: Icons.filter_alt_outlined,
      tooltip: active == 0
          ? title
          : '$title · ${i18n.t('kit.filter.active', {'count': active})}',
      size: 40,
      active: active > 0,
      onPressed: () => showRdFilterSheet(
        context,
        title: title,
        builder: (context) => const SkinsFilterPanel(),
      ),
    );
  }
}
