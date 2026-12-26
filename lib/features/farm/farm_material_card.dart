import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;
import 'farm_format.dart';
import 'farm_providers.dart';
import 'farm_widgets.dart';

/// How many stages an opened card lists before it points to the sheet.
const farmCardStageLimit = 6;

/// One material of the farming page: its best stage, the rest behind an
/// expander, and what stands in for stages when it has none (a supply
/// stage, the stages the game lists, a recipe, the game's obtain text).
class FarmMaterialCard extends StatelessWidget {
  const FarmMaterialCard({
    required this.i18n,
    required this.table,
    required this.material,
    required this.filters,
    required this.owned,
    required this.expanded,
    required this.onToggle,
    required this.onOpenStage,
    required this.onOpenSources,
    required this.onOpenItem,
    super.key,
  });

  final NexusI18n i18n;
  final FarmingTable table;
  final FarmMaterial material;
  final FarmFilters filters;
  final int owned;
  final bool expanded;
  final VoidCallback onToggle;
  final FarmStageOpener onOpenStage;

  /// Opens the sources sheet of this material.
  final VoidCallback onOpenSources;

  /// Opens the sources sheet of an ingredient of the recipe.
  final FarmItemOpener onOpenItem;

  @override
  Widget build(BuildContext context) {
    final item = material.item;
    final rows = filters.stagesOf(material);
    final recipe = material.recipe;
    final supply = material.supply;
    final unreleased = item.unreleasedSource;

    final body = <Widget>[];
    if (rows.isNotEmpty) {
      final best = rows.first;
      body.add(
        FarmStageTile(
          i18n: i18n,
          row: best,
          rank: 1,
          sort: filters.sort,
          onOpen: onOpenStage,
        ),
      );
      final schedule = best.schedule;
      if (schedule != null) {
        body.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 2, 6, 6),
            child: FarmScheduleStrip(i18n: i18n, schedule: schedule),
          ),
        );
      }
      if (expanded) {
        for (var i = 1; i < rows.length && i < farmCardStageLimit; i++) {
          body.add(
            FarmStageTile(
              i18n: i18n,
              row: rows[i],
              rank: i + 1,
              sort: filters.sort,
              onOpen: onOpenStage,
            ),
          );
        }
        if (recipe != null) {
          body.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
              child: FarmRecipeBlock(
                i18n: i18n,
                table: table,
                recipe: recipe,
                onOpenItem: onOpenItem,
              ),
            ),
          );
        }
      }
      final hasMore = rows.length > 1 || recipe != null;
      if (hasMore) {
        body.add(
          _CardFooter(
            children: [
              _FooterLink(
                key: ValueKey('farm-toggle-${item.itemId}'),
                label: expanded
                    ? i18n.t('farm.card.less')
                    : rows.length == 1
                        ? i18n.t('farm.card.recipe')
                        : i18n.t(
                            recipe == null
                                ? 'farm.card.more'
                                : 'farm.card.moreRecipe',
                            {'count': rows.length - 1},
                          ),
                icon: expanded ? Icons.expand_less : Icons.expand_more,
                onTap: onToggle,
              ),
              if (expanded && rows.length > farmCardStageLimit)
                _FooterLink(
                  key: ValueKey('farm-all-${item.itemId}'),
                  label: i18n.t('farm.card.all', {'count': rows.length}),
                  icon: Icons.open_in_full,
                  onTap: onOpenSources,
                ),
            ],
          ),
        );
      }
    } else {
      final padded = <Widget>[];
      if (unreleased != null) {
        padded.add(FarmNote(text: i18n.t('farm.none.unreleased')));
      } else if (material.stages.isNotEmpty) {
        // Stages exist, but the filters hide every one of them.
        padded.add(
          FarmNote(
            icon: Icons.filter_alt_outlined,
            text: i18n.t(
              'farm.none.filtered',
              {'count': material.stages.length},
            ),
          ),
        );
      }
      if (material.stages.isEmpty) {
        // What the game's own tables say, in place of measured rows.
        if (supply != null) {
          padded.add(
            FarmSupplyBlock(i18n: i18n, supply: supply, onOpen: onOpenStage),
          );
        } else if (material.listed.isNotEmpty) {
          padded.add(
            FarmListedBlock(
              i18n: i18n,
              listed: material.listed,
              onOpen: onOpenStage,
            ),
          );
        }
        if (material.towerStageCount > 0) {
          padded.add(
            FarmNote(
              icon: Icons.apartment_outlined,
              text: i18n.t(
                'farm.listed.tower',
                {'count': material.towerStageCount},
              ),
            ),
          );
        }
      }
      if (recipe != null) {
        padded.add(
          FarmRecipeBlock(
            i18n: i18n,
            table: table,
            recipe: recipe,
            onOpenItem: onOpenItem,
          ),
        );
      }
      if (padded.isEmpty) {
        padded.add(_noSource());
      }
      body.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < padded.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                padded[i],
              ],
            ],
          ),
        ),
      );
    }

    return RdCard.tile(
      key: ValueKey('farm-card-${item.itemId}'),
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Divider(height: 1, thickness: 1, color: RdColors.hairline),
          ),
          ...body,
        ],
      ),
    );
  }

  /// Nothing to farm and nothing to craft: what the game says, or why the
  /// ranks are missing.
  Widget _noSource() {
    if (table.matrix == null) {
      return FarmNote(
        icon: Icons.cloud_off_outlined,
        text: i18n.t('farm.none.noMatrix'),
      );
    }
    final obtain = material.item.obtainApproach.trim();
    return FarmNote(
      icon: Icons.block,
      text: i18n.t('farm.none.title'),
      detail:
          obtain.isEmpty ? null : i18n.t('farm.none.obtain', {'text': obtain}),
    );
  }

  Widget _header() {
    final item = material.item;
    final unreleased = item.unreleasedSource;
    return Semantics(
      button: true,
      label: i18n.t('farm.sources.open', {'name': item.name}),
      child: InkWell(
        key: ValueKey('farm-sources-${item.itemId}'),
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: onOpenSources,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(
            children: [
              ExcludeSemantics(
                child: ItemIcon(
                  itemId: item.itemId,
                  iconId: item.iconId,
                  name: item.name,
                  size: 44,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: RdColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (farmShowsTier(item))
                          FarmTierPill(tier: material.tier),
                        Text(
                          farmKindLabel(i18n, material.kind),
                          style: RdText.small,
                        ),
                        if (unreleased != null)
                          UnreleasedBadge(
                            label: unreleasedLabel(i18n, unreleased),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                i18n.t(
                  'farm.owned',
                  {'count': formatFarmCount(owned)},
                ),
                style: RdText.small,
              ),
              const Icon(Icons.chevron_right, size: 18, color: RdColors.text3),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardFooter extends StatelessWidget {
  const _CardFooter({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: children,
      ),
    );
  }
}

class _FooterLink extends StatelessWidget {
  const _FooterLink({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.inner),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: RdColors.link),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: RdColors.link,
                    ),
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
