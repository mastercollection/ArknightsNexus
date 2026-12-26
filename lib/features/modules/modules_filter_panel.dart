import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'module_stage_card.dart' show moduleProfessionOrder;
import 'modules_providers.dart';

/// Class and module type: the side column on wide windows, the content of
/// the filter sheet elsewhere.
///
/// Watches the filter state itself, so it follows the taps inside a sheet.
class ModulesFilterPanel extends ConsumerWidget {
  const ModulesFilterPanel({required this.page, super.key});

  final ModulesPage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final filters = ref.watch(modulesFiltersProvider(page));
    final types =
        ref.watch(modulesDataProvider).valueOrNull?.types ?? const <String>[];

    void update(ModulesFilters Function(ModulesFilters filters) change) {
      final notifier = ref.read(modulesFiltersProvider(page).notifier);
      notifier.state = change(notifier.state);
    }

    return RdFilterPanel(
      resetLabel: i18n.t('kit.filter.reset'),
      activeCount: filters.activeCount,
      onReset: () => update(
        (filters) => filters.copyWith(professions: const {}, types: const {}),
      ),
      children: [
        RdFacetChips<String>(
          facet: RdFacet(
            label: i18n.t('modules.filter.profession'),
            options: [
              for (final profession in moduleProfessionOrder)
                RdFacetOption(
                  value: profession,
                  label: i18n.profession(profession),
                ),
            ],
            selected: filters.professions,
            onChanged: (selected) =>
                update((filters) => filters.copyWith(professions: selected)),
          ),
        ),
        RdFacetChips<String>(
          facet: RdFacet(
            label: i18n.t('modules.filter.type'),
            options: [
              for (final type in types) RdFacetOption(value: type, label: type),
            ],
            selected: filters.types,
            onChanged: (selected) =>
                update((filters) => filters.copyWith(types: selected)),
          ),
        ),
      ],
    );
  }
}
