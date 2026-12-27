import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'medals_catalog.dart';
import 'medals_format.dart';
import 'medals_providers.dart';
import 'medals_settings.dart';
import 'medals_widgets.dart';

/// The codex's filters: the side column of an expanded layout and the content
/// of the filter sheet elsewhere.
class MedalsFilterPanel extends ConsumerWidget {
  const MedalsFilterPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filter = ref.watch(medalsFilterProvider);
    final catalog = ref.watch(medalsCatalogProvider).valueOrNull;
    if (catalog == null) {
      return const SizedBox.shrink();
    }
    final counts = catalog.counts(
      filter,
      now: medalsNow(ref.watch(medalsClockProvider)),
      isCovered: ref.watch(medalsSettingsProvider).isCovered,
    );
    void set(MedalsFilter next) =>
        ref.read(medalsFilterProvider.notifier).state = next;
    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filter.activeCount,
      onReset: () => set(filter.cleared()),
      children: [
        RdFacetChips<String>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('medals.facet.type'),
            options: [
              for (final type in catalog.types)
                RdFacetOption(
                  value: type.id,
                  label: type.name,
                  count: counts.types[type.id],
                ),
            ],
            selected: filter.types,
            onChanged: (types) => set(filter.copyWith(types: types)),
          ),
        ),
        RdFacetChips<MedalGrade>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('medals.facet.grade'),
            options: [
              for (final MapEntry(key: grade, value: count)
                  in counts.grades.entries)
                RdFacetOption(
                  value: grade,
                  label: medalGradeLabel(i18n, grade),
                  count: count,
                ),
            ],
            selected: filter.grades,
            onChanged: (grades) => set(filter.copyWith(grades: grades)),
          ),
        ),
        RdFacetChips<MedalTrait>(
          compact: true,
          facet: RdFacet(
            label: i18n.t('medals.facet.trait'),
            options: [
              for (final MapEntry(key: trait, value: count)
                  in counts.traits.entries)
                RdFacetOption(
                  value: trait,
                  label: i18n.t('medals.trait.${trait.name}'),
                  count: count,
                ),
            ],
            selected: filter.traits,
            onChanged: (traits) => set(filter.copyWith(traits: traits)),
          ),
        ),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: MedalsHiddenChip(),
        ),
      ],
    );
  }
}

/// The panel as a side column, with a scrollbar that always shows where it is
/// taller than the window.
class MedalsFilterColumn extends StatefulWidget {
  const MedalsFilterColumn({super.key});

  /// The room the scrollbar takes next to the card.
  static const gutter = 12.0;

  @override
  State<MedalsFilterColumn> createState() => _MedalsFilterColumnState();
}

class _MedalsFilterColumnState extends State<MedalsFilterColumn> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
        // Desktops would add a second scrollbar of their own.
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsetsDirectional.only(
              end: MedalsFilterColumn.gutter,
              bottom: 24,
            ),
            child: const RdCard.tile(child: MedalsFilterPanel()),
          ),
        ),
      );
}

/// Opens the filter sheet; lit while a filter is set.
class MedalsFilterButton extends ConsumerWidget {
  const MedalsFilterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final active = ref.watch(
      medalsFilterProvider.select((filter) => filter.activeCount),
    );
    final title = i18n.t('kit.filter.title');
    return RdIconButton(
      key: const Key('medals-filter-button'),
      icon: Icons.filter_alt_outlined,
      tooltip: active == 0
          ? title
          : '$title · ${i18n.t('kit.filter.active', {'count': active})}',
      size: 40,
      active: active > 0,
      onPressed: () => showRdFilterSheet(
        context,
        title: title,
        builder: (context) => const MedalsFilterPanel(),
      ),
    );
  }
}
