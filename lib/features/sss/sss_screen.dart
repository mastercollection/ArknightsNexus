import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/tower.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/sss_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_format.dart';
import '../events/events_widgets.dart';
import '../shared/region_async.dart';
import 'sss_providers.dart';
import 'sss_tool.dart';
import 'sss_view.dart';
import 'sss_widgets.dart';

/// The parts of [SssScreen].
enum SssTab { season, areas, cards, history }

/// `/tools/sss`: the running season, every area in groups, the season cards
/// with the tactical equipment, and the seasons before and after.
class SssScreen extends ConsumerStatefulWidget {
  const SssScreen({super.key});

  static const routeName = 'sss';

  @override
  ConsumerState<SssScreen> createState() => _SssScreenState();
}

class _SssScreenState extends ConsumerState<SssScreen> {
  var _tab = SssTab.season;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final async = ref.watch(sssDataProvider).orLoading;
    final data = async.valueOrNull;
    final view = ref.watch(sssViewProvider);

    final Widget body;
    if (data == null || view == null) {
      body = async.hasError
          ? ToolFailureView(
              i18n: i18n,
              error: async.error!,
              onRetry: () =>
                  ref.invalidate(sssPackProvider(ref.read(regionProvider))),
            )
          : RdToolLoading(i18n: i18n);
    } else {
      body = KeyedSubtree(
        key: ValueKey('sss-tab-${_tab.name}'),
        child: switch (_tab) {
          SssTab.season => _SeasonTab(data: data, view: view),
          SssTab.areas => _AreasTab(data: data, view: view),
          SssTab.cards => _CardsTab(data: data, view: view),
          SssTab.history => _HistoryTab(data: data, view: view),
        },
      );
    }

    final tabs = RdSegmented<SssTab>(
      selected: _tab,
      onChanged: (tab) => setState(() => _tab = tab),
      semanticLabel: i18n.t(sssTool.titleKey),
      segments: [
        for (final tab in SssTab.values)
          RdSegment(
            tab,
            i18n.t('sss.tab.${tab.name}'),
            key: ValueKey('sss-segment-${tab.name}'),
          ),
      ],
    );
    return RdToolPage(
      title: i18n.t(sssTool.titleKey),
      backTooltip: i18n.t('kit.back'),
      headerBottom: context.rdLayout == RdLayout.compact
          ? tabs
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: tabs,
              ),
            ),
      child: body,
    );
  }
}

const _gap = SizedBox(height: 14);
const _groupGap = SizedBox(height: 22);

/// Pills and dates of a season. A season of a region ahead keeps that
/// region's dates, and says so.
class _SeasonDates extends ConsumerWidget {
  const _SeasonDates({required this.season});

  final TowerSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final clock = ref.watch(sssClockProvider);
    final source = season.unreleasedSource;
    final period = season.periodAt(SssService.epochSecondsOf(clock()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RdPill(label: i18n.t('sss.season.number', {'n': season.number})),
            if (source != null)
              SssUnreleasedBadge(source: source, i18n: i18n)
            else if (period == TowerSeasonPeriod.running)
              RdCountdownChip(
                // The end is the last second of the season.
                until: SssService.dateTimeOf(season.end + 1),
                i18n: i18n,
                prefix: i18n.t('sss.season.endsIn'),
                now: clock,
              )
            else if (period == TowerSeasonPeriod.upcoming)
              RdCountdownChip(
                until: SssService.dateTimeOf(season.start),
                i18n: i18n,
                prefix: i18n.t('sss.season.startsIn'),
                now: clock,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          source == null
              ? formatEventDateTimeRange(season.start, season.end)
              : i18n.t('sss.season.sourceDates', {
                  'source': source.toUpperCase(),
                  'dates': formatEventDateRange(season.start, season.end),
                }),
          style: RdText.muted,
        ),
      ],
    );
  }
}

/// The missions of a season with their rewards.
class _Missions extends StatelessWidget {
  const _Missions({required this.missions, this.onOpen});

  final List<TowerMission> missions;

  /// See [SssRewardChip.onOpen].
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, mission) in missions.indexed) ...[
          if (index > 0)
            const Divider(height: 21, thickness: 1, color: RdColors.line),
          SssText(mission.description),
          const SizedBox(height: 7),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final reward in mission.rewards)
                SssRewardChip(reward: reward, onOpen: onOpen),
            ],
          ),
        ],
      ],
    );
  }
}

/// The areas of a season as tiles that open them.
class _SeasonAreas extends StatelessWidget {
  const _SeasonAreas({required this.data, required this.season});

  final TowerData data;
  final TowerSeason season;

  @override
  Widget build(BuildContext context) {
    return RdAutoGrid(
      minTileWidth: 300,
      equalHeight: true,
      children: [
        for (final id in season.towerIds)
          if (data.tower(id) case final tower?)
            SssTowerTile(
              key: ValueKey('sss-tower-$id'),
              tower: tower,
              returning: season.returningTowerIds.contains(id),
            ),
      ],
    );
  }
}

class _SeasonTab extends ConsumerWidget {
  const _SeasonTab({required this.data, required this.view});

  final TowerData data;
  final SssView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final season = view.running ?? view.next;
    if (season == null) {
      return RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('sss.season.none'),
        message: i18n.t('sss.season.none.message'),
      );
    }

    final head = EventSection(
      title: season.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _SeasonDates(season: season),
          const SizedBox(height: 14),
          Text(i18n.t('sss.season.areas'), style: RdText.small),
          const SizedBox(height: 8),
          _SeasonAreas(data: data, season: season),
        ],
      ),
    );
    final cards = [
      for (final id in season.cardIds)
        if (data.card(id) case final card?) card,
    ];
    final cardSection = EventSection(
      title: i18n.t('sss.season.cards'),
      child: RdAutoGrid(
        minTileWidth: 320,
        gap: 22,
        children: [for (final card in cards) SssCardView(card: card)],
      ),
    );
    final missions = EventSection(
      title: i18n.t('sss.season.missions'),
      child: _Missions(missions: season.missions),
    );
    final caps = data.rules.caps.isEmpty ? null : SssCaps(data: data);

    final notice = view.running == null
        ? [RdNotice(text: i18n.t('sss.season.none')), _gap]
        : const <Widget>[];
    if (context.rdLayout != RdLayout.expanded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...notice,
          head,
          if (season.missions.isNotEmpty) ...[_gap, missions],
          if (cards.isNotEmpty) ...[_gap, cardSection],
          if (caps != null) ...[_gap, caps],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...notice,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  head,
                  if (cards.isNotEmpty) ...[_gap, cardSection],
                  if (caps != null) ...[_gap, caps],
                ],
              ),
            ),
            if (season.missions.isNotEmpty) ...[
              const SizedBox(width: 14),
              SizedBox(width: 400, child: missions),
            ],
          ],
        ),
      ],
    );
  }
}

class _AreasTab extends ConsumerWidget {
  const _AreasTab({required this.data, required this.view});

  final TowerData data;
  final SssView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);

    Widget group(String title, List<Tower> towers, {String? note}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SssGroupTitle(title: title, count: towers.length, note: note),
          RdAutoGrid(
            minTileWidth: 330,
            equalHeight: true,
            children: [
              for (final tower in towers)
                SssTowerTile(
                  key: ValueKey('sss-tower-${tower.id}'),
                  tower: tower,
                  seasons: data.seasonsOf(tower.id).toList(),
                ),
            ],
          ),
        ],
      );
    }

    final groups = [
      if (view.current.isNotEmpty)
        group(i18n.t('sss.season.areas'), view.current),
      if (view.others.isNotEmpty)
        group(
          i18n.t(
            view.current.isEmpty ? 'sss.areas.all' : 'sss.areas.others',
          ),
          view.others,
        ),
      if (view.unreleased.isNotEmpty)
        group(
          i18n.t('sss.areas.unreleased'),
          view.unreleased,
          note: i18n.t('sss.areas.unreleased.note'),
        ),
      if (view.training.isNotEmpty)
        group(i18n.t('sss.areas.training'), view.training),
      if (view.retired.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SssGroupTitle(
              title: i18n.t('sss.areas.retired'),
              count: view.retired.length,
              note: i18n.t('sss.areas.retired.note'),
            ),
            RdAutoGrid(
              minTileWidth: 330,
              equalHeight: true,
              children: [
                for (final id in view.retired) _RetiredTile(towerId: id),
              ],
            ),
          ],
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, group) in groups.indexed) ...[
          if (index > 0) _groupGap,
          group,
        ],
      ],
    );
  }
}

class _RetiredTile extends ConsumerWidget {
  _RetiredTile({required this.towerId})
      : super(key: ValueKey('sss-tower-$towerId'));

  final String towerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final stages = ref.watch(sssLookupProvider).zones[towerId]?.length ?? 0;
    return SssTile(
      onTap: () => context.push(sssTowerPath(towerId)),
      child: Row(
        children: [
          const SssTowerIcon(tower: null, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(sssRetiredName(i18n, towerId), style: RdText.body),
                if (stages > 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    i18n.t('sss.areas.stageCount', {'count': stages}),
                    style: RdText.small,
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20, color: RdColors.text3),
        ],
      ),
    );
  }
}

class _CardsTab extends ConsumerWidget {
  const _CardsTab({required this.data, required this.view});

  final TowerData data;
  final SssView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.equipment.isNotEmpty) ...[
          EventSection(
            title: i18n.t('sss.equipment.title'),
            note: i18n.t('sss.equipment.note'),
            child: _EquipmentTable(equipment: data.equipment),
          ),
          _groupGap,
        ],
        SssGroupTitle(
          title: i18n.t('sss.season.cards'),
          count: view.seasonCards.length,
          note: data.rules.moduleText,
        ),
        RdAutoGrid(
          minTileWidth: 420,
          equalHeight: context.rdLayout != RdLayout.compact,
          children: [
            for (final card in view.seasonCards)
              RdCard.tile(child: SssCardView(card: card)),
          ],
        ),
      ],
    );
  }
}

/// Both kinds of equipment per class: a table, or a block per class on
/// phones.
class _EquipmentTable extends ConsumerWidget {
  const _EquipmentTable({required this.equipment});

  final List<TowerEquipment> equipment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final byClass = <String, List<TowerEquipment>>{};
    for (final entry in equipment) {
      (byClass[entry.profession] ??= []).add(entry);
    }

    Widget className(String profession) => Text(
          i18n.profession(profession),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: RdColors.text,
          ),
        );
    Widget kind(TowerEquipment entry) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RdPill(
              label: entry.type,
              color: entry.isDefault ? RdColors.accentSoft : RdColors.surface3,
              textColor: entry.isDefault ? RdColors.accentText : RdColors.text2,
            ),
            const SizedBox(width: 10),
            Expanded(child: SssText(entry.description)),
          ],
        );

    final compact = context.rdLayout == RdLayout.compact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (index, MapEntry(key: profession, value: entries))
            in byClass.entries.indexed) ...[
          if (index > 0)
            const Divider(height: 25, thickness: 1, color: RdColors.line),
          if (compact) ...[
            className(profession),
            for (final entry in entries) ...[
              const SizedBox(height: 8),
              kind(entry),
            ],
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 120, child: className(profession)),
                for (final entry in entries) ...[
                  const SizedBox(width: 14),
                  Expanded(child: kind(entry)),
                ],
              ],
            ),
        ],
      ],
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab({required this.data, required this.view});

  final TowerData data;
  final SssView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    if (view.history.isEmpty) {
      return RdStatePanel(
        kind: RdStateKind.empty,
        title: i18n.t('sss.history.empty'),
      );
    }
    return RdAutoGrid(
      minTileWidth: 480,
      children: [
        for (final season in view.history)
          _SeasonCard(
            key: ValueKey('sss-season-${season.number}'),
            data: data,
            season: season,
          ),
      ],
    );
  }
}

/// A season of the history: dates, areas and cards; its missions open on
/// demand.
class _SeasonCard extends ConsumerWidget {
  const _SeasonCard({required this.data, required this.season, super.key});

  final TowerData data;
  final TowerSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);

    Widget links(String label, List<Widget> children) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: RdText.small),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: children),
            ],
          ),
        );
    final towers = [
      for (final id in season.towerIds)
        if (data.tower(id) case final tower?) tower,
    ];
    final cards = [
      for (final id in season.cardIds)
        if (data.card(id) case final card?) card,
    ];
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          RdHeading(season.name),
          const SizedBox(height: 8),
          _SeasonDates(season: season),
          if (towers.isNotEmpty)
            links(i18n.t('sss.season.areasOf'), [
              for (final tower in towers)
                _LinkChip(
                  label: season.returningTowerIds.contains(tower.id)
                      ? i18n.t(
                          'sss.season.returningArea',
                          {'name': tower.name},
                        )
                      : tower.name,
                  semanticLabel: i18n.t('events.open', {'name': tower.name}),
                  onTap: () => context.push(sssTowerPath(tower.id)),
                ),
            ]),
          if (cards.isNotEmpty)
            links(i18n.t('sss.season.cards'), [
              for (final card in cards)
                _LinkChip(
                  label: card.name,
                  semanticLabel: i18n.t('events.open', {'name': card.name}),
                  onTap: () => _showCard(context, i18n, card),
                ),
            ]),
          if (season.missions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RdButton(
                label: i18n.t(
                  'sss.season.showMissions',
                  {'count': season.missions.length},
                ),
                variant: RdButtonVariant.tonal,
                height: 36,
                onPressed: () => _showMissions(context, i18n, season),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The missions of a past season. A reward closes the sheet and opens its
/// page over the one the sheet was on.
Future<void> _showMissions(
  BuildContext context,
  NexusI18n i18n,
  TowerSeason season,
) async {
  final target = await showRdSheet<String>(
    context: context,
    builder: (context) => RdSheetFrame(
      title: season.name,
      closeLabel: i18n.t('common.close'),
      child: _Missions(
        missions: season.missions,
        onOpen: (target) => Navigator.of(context).pop(target),
      ),
    ),
  );
  if (target != null && context.mounted) {
    await context.push(target);
  }
}

void _showCard(BuildContext context, NexusI18n i18n, TowerCard card) {
  showRdSheet<void>(
    context: context,
    builder: (context) => RdSheetFrame(
      title: i18n.t('sss.season.cards'),
      closeLabel: i18n.t('common.close'),
      child: SssCardView(card: card),
    ),
  );
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({
    required this.label,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(RdRadii.control);
    return Semantics(
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: RdColors.surface3,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: RdColors.link),
            ),
          ),
        ),
      ),
    );
  }
}
