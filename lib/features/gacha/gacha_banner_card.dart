import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/gacha.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/gacha_engine.dart';
import '../../services/gacha_planner_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../gacha_planner/gacha_planner_tool.dart';
import '../shared/app_prefs.dart';
import '../shared/operator_picker.dart';
import '../tools/nexus_tool.dart';
import '../tools/tool_registry.dart';
import 'gacha_pools_sheet.dart';
import 'gacha_providers.dart';
import 'gacha_widgets.dart';

/// What is pulled on: the type, the banner of the data it stands for and
/// the rate-ups.
class GachaBannerCard extends ConsumerWidget {
  const GachaBannerCard({
    required this.view,
    required this.play,
    required this.i18n,
    required this.now,
    super.key,
  });

  final GachaView view;
  final GachaPlay play;
  final NexusI18n i18n;
  final int now;

  Future<void> _choosePool(BuildContext context, WidgetRef ref) async {
    final pool = await showGachaPoolsSheet(
      context,
      selected: play.setup.poolId,
    );
    if (pool != null) {
      ref.read(gachaPlayProvider.notifier).choosePool(pool);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = play.setup;
    final notifier = ref.read(gachaPlayProvider.notifier);
    final pool = setup.poolId == null ? null : view.data.pool(setup.poolId!);
    final inferred = pool == null
        ? const <String>{}
        : {
            for (final id in [...setup.featured6, ...setup.featured5])
              if (pool.inferred.contains(id)) id,
          };
    final missing = setup.missing6(pool);
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('gacha.banner.title')),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final type in GachaBannerType.values)
                RdChip(
                  key: Key('gacha-type-${type.name}'),
                  label: gachaTypeLabel(i18n, type),
                  selected: type == setup.type,
                  height: 40,
                  onPressed: () => notifier.setType(type),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (pool == null)
            RdButton(
              key: const Key('gacha-pools'),
              label: i18n.t('gacha.pools.open'),
              icon: Icons.list_alt,
              variant: RdButtonVariant.tonal,
              expand: true,
              onPressed: () => _choosePool(context, ref),
            )
          else
            _PoolBox(
              pool: pool,
              setup: setup,
              view: view,
              i18n: i18n,
              onChange: () => _choosePool(context, ref),
              onLeave: notifier.leavePool,
            ),
          for (final rarity in const [6, 5]) ...[
            const SizedBox(height: 14),
            _Slots(
              view: view,
              setup: setup,
              pool: pool,
              rarity: rarity,
              i18n: i18n,
              onChanged: (ids) => notifier.setFeatured(rarity, ids),
            ),
            if (rarity == 6 && missing > 0) ...[
              const SizedBox(height: 12),
              RdNotice(
                key: const Key('gacha-missing'),
                text: i18n.t('gacha.missing.note', {
                  'stars': gachaStars(i18n, 6),
                  'total': setup.featured6.length + missing,
                  'count': setup.featured6.length,
                  'share': gachaPercent(setup.shareOf(6, pool)),
                }),
                tone: RdNoticeTone.warn,
              ),
            ],
          ],
          if (inferred.isNotEmpty) ...[
            const SizedBox(height: 12),
            RdNotice(text: i18n.t('gacha.inferred.note')),
          ],
          if (play.pulls.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(i18n.t('gacha.change.hint'), style: RdText.caption),
          ],
        ],
      ),
    );
  }
}

/// The chosen banner with its dates and its own rules.
class _PoolBox extends ConsumerWidget {
  const _PoolBox({
    required this.pool,
    required this.setup,
    required this.view,
    required this.i18n,
    required this.onChange,
    required this.onLeave,
  });

  final GachaPool pool;
  final GachaSetup setup;
  final GachaView view;
  final NexusI18n i18n;
  final VoidCallback onChange;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(gachaItemNamesProvider).valueOrNull ?? const {};
    final tickets = [
      for (final ticket in view.data.tickets)
        if (ticket.poolId == pool.id)
          if (names[ticket.itemId] case final name?) name,
    ];
    final free = view.data.freePulls
        .where((entry) => entry.poolId == pool.id && entry.count > 0)
        .firstOrNull;
    final guarantee = pool.guarantee;
    final target = guarantee?.operatorId;
    // The planner has the banners that are open or announced.
    final plans = ref.watch(nexusToolsProvider).offers(gachaPlannerTool) &&
        gachaSchedule(
          view.data,
          now: ref.watch(gachaClockProvider)(),
          includeUnreleased: ref.watch(includeUnreleasedProvider),
        ).any((row) => row.id == pool.id);
    return RdInset(
      key: const Key('gacha-pool'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    pool.name,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                ),
              ),
              RdIconButton(
                key: const Key('gacha-pool-leave'),
                icon: Icons.close,
                tooltip: i18n.t('gacha.pool.leave'),
                size: 40,
                filled: false,
                onPressed: onLeave,
              ),
            ],
          ),
          const SizedBox(height: 8),
          GachaPoolTags(pool: pool, i18n: i18n),
          if (guarantee != null)
            _Fact(
              icon: Icons.verified_outlined,
              text: i18n.t(
                // Nobody to give: the simulator cannot apply it.
                target == null && setup.featured6.isEmpty
                    ? 'gacha.rule.guarantee.unset'
                    : guarantee.repeats
                        ? 'gacha.rule.guarantee.repeat'
                        : 'gacha.rule.guarantee.once',
                {
                  'name': target == null
                      ? i18n.t('gacha.rule.guarantee.featured')
                      : view.nameOf(target),
                  'pulls': guarantee.pulls,
                },
              ),
            ),
          if (pool.only6.isNotEmpty)
            _Fact(
              icon: Icons.format_list_bulleted,
              text: i18n.t('gacha.rule.only6', {'count': pool.only6.length}),
            ),
          if (pool.selectionName case final name?)
            _Fact(
              icon: Icons.info_outline,
              text: i18n.t('gacha.rule.selection', {'name': name}),
            ),
          if (pool.kind == GachaBannerKind.other)
            _Fact(
              icon: Icons.info_outline,
              text: i18n.t('gacha.rule.other'),
            ),
          if (free != null)
            _Fact(
              icon: Icons.redeem,
              text: i18n.t('gacha.pool.free', {
                'dates': formatEventDateRange(free.openTime, free.endTime),
              }),
            ),
          if (tickets.isNotEmpty)
            _Fact(
              icon: Icons.confirmation_number_outlined,
              text: i18n.t(
                'gacha.pool.tickets',
                {'names': tickets.join(' · ')},
              ),
            ),
          const SizedBox(height: 10),
          RdButton(
            key: const Key('gacha-pools'),
            label: i18n.t('gacha.pools.change'),
            icon: Icons.list_alt,
            height: 40,
            expand: true,
            onPressed: onChange,
          ),
          if (plans) ...[
            const SizedBox(height: 8),
            RdButton(
              key: const Key('gacha-pool-plan'),
              label: i18n.t(gachaPlannerTool.titleKey),
              icon: gachaPlannerTool.icon,
              height: 40,
              expand: true,
              onPressed: () => context.push(gachaPlannerPoolPath(pool.id)),
            ),
          ],
        ],
      ),
    );
  }
}

/// One rule or offer of the banner.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 16, color: RdColors.text3),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: RdColors.text2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The rate-ups of one rarity. A tap on any of them opens the picker with
/// all of them.
class _Slots extends StatelessWidget {
  const _Slots({
    required this.view,
    required this.setup,
    required this.pool,
    required this.rarity,
    required this.i18n,
    required this.onChanged,
  });

  final GachaView view;
  final GachaSetup setup;
  final GachaPool? pool;
  final int rarity;
  final NexusI18n i18n;
  final ValueChanged<List<String>> onChanged;

  int get _max => rarity == 6 ? setup.type.slots6 : setup.type.slots5;

  Future<void> _pick(BuildContext context) async {
    final picked = setup.featured(rarity);
    final ids = await showOperatorMultiPicker(
      context,
      title: i18n.t('gacha.slots.pick', {'stars': gachaStars(i18n, rarity)}),
      selected: picked,
      max: _max,
      where: (operator) =>
          picked.contains(operator.id) || view.allows(setup, rarity, operator),
    );
    if (ids != null && !_same(ids, picked)) {
      onChanged(ids);
    }
  }

  static bool _same(List<String> a, List<String> b) =>
      a.length == b.length && a.toSet().containsAll(b);

  @override
  Widget build(BuildContext context) {
    if (rarity == 6 && (pool?.only6.isNotEmpty ?? false)) {
      // The banner's own list decides; there is nothing to fill.
      return const SizedBox.shrink();
    }
    final ids = setup.featured(rarity);
    final choices = rarity == 6 ? pool?.choices6 : pool?.choices5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                i18n.t('gacha.slots.title', {
                  'stars': gachaStars(i18n, rarity),
                }),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: gachaRarityColor(rarity),
                ),
              ),
            ),
            Text(
              ids.isEmpty
                  ? choices?.isNotEmpty ?? false
                      ? i18n.t('gacha.slots.choose', {'count': _max})
                      : i18n.t(
                          // Of a banner of the data nobody says there is
                          // no rate-up; the tables are silent.
                          pool == null
                              ? 'gacha.slots.none'
                              : 'gacha.slots.unknown',
                        )
                  : i18n.t('gacha.slots.share', {
                      'stars': gachaStars(i18n, rarity),
                      'share': gachaPercent(setup.shareOf(rarity, pool)),
                    }),
              style: RdText.caption,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < _max; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              // Four of them are wider than a narrow phone.
              Flexible(
                child: _Slot(
                  key: Key('gacha-slot-$rarity-$index'),
                  view: view,
                  operatorId: ids.elementAtOrNull(index),
                  rarity: rarity,
                  inferred: pool?.inferred ?? const {},
                  i18n: i18n,
                  onTap: () => _pick(context),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.view,
    required this.operatorId,
    required this.rarity,
    required this.inferred,
    required this.i18n,
    required this.onTap,
    super.key,
  });

  final GachaView view;
  final String? operatorId;
  final int rarity;
  final Set<String> inferred;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static const _size = 64.0;

  @override
  Widget build(BuildContext context) {
    final id = operatorId;
    final name = id == null ? i18n.t('gacha.slots.empty') : view.nameOf(id);
    return Semantics(
      button: true,
      label: name,
      excludeSemantics: true,
      child: SizedBox(
        width: 74,
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.inner),
          onTap: onTap,
          child: Column(
            children: [
              if (id == null)
                Container(
                  width: _size,
                  height: _size,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: RdColors.border),
                  ),
                  child: const Icon(Icons.add, color: RdColors.text3),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: gachaRarityColor(rarity)),
                  ),
                  child: RdPortrait(
                    charId: id,
                    name: name,
                    size: _size - 2,
                    radius: 10,
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: id == null ? RdColors.text3 : RdColors.text,
                ),
              ),
              if (id != null && inferred.contains(id))
                Text(
                  i18n.t('gacha.inferred.mark'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: RdColors.warningText,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
