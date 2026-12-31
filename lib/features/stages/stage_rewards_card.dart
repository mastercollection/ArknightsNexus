import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/item.dart';
import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/farming_service.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../farm/farm_format.dart';
import '../farm/farm_providers.dart';
import '../farm/farm_sources_sheet.dart';
import '../farm/farm_widgets.dart';
import '../plan/plan_shortage.dart';
import 'stage_drops.dart';
import 'stage_format.dart';
import 'stage_section.dart';

/// Everything a stage gives, grouped as the game does. A material shows
/// what players measured here (rate, sanity per item, this stage's rank
/// among the stages that drop it) and how many the plan still lacks.
///
/// Before the drop matrix is there, and for a reward it has no row of, the
/// game's own word for the chance stands in.
///
/// The reward list of an event stage is the event run's. Where the permanent
/// record is played instead, the card lists what [record] gives; while that
/// is not known it says that its drops and its sanity cost may be others.
///
/// Of a stage the region does not have yet ([StageRewardsCard.aheadSource])
/// nothing is measured there, and the plan does not reckon with it: only the
/// game's own list shows.
class StageRewardsCard extends ConsumerStatefulWidget {
  const StageRewardsCard({
    required this.i18n,
    required this.stage,
    required this.items,
    required this.operatorNames,
    this.hasRecord = false,
    this.record,
    this.aheadSource,
    super.key,
  });

  final NexusI18n i18n;
  final StageSummary stage;
  final Map<String, ItemEntry> items;
  final Map<String, String> operatorNames;

  /// Whether the stage's event has an open permanent record.
  final bool hasRecord;

  /// [stage] as that record has it; null while the event itself runs.
  final StageRecord? record;

  /// The code of the region ahead that [stage] is from; null for one of the
  /// region's own.
  final String? aheadSource;

  @override
  ConsumerState<StageRewardsCard> createState() => _StageRewardsCardState();
}

class _StageRewardsCardState extends ConsumerState<StageRewardsCard> {
  NexusI18n get i18n => widget.i18n;

  @override
  Widget build(BuildContext context) {
    final aheadSource = widget.aheadSource;
    final own = aheadSource == null;
    final data = own ? ref.watch(farmDataProvider).valueOrNull : null;
    final shortage = own
        ? ref.watch(planShortageProvider(PlanShortageMode.planned)).valueOrNull
        : null;
    // The same count as on the item's page. What the recipes above a
    // material take is left out: it is the same need once more.
    int shortOf(String id) => shortage?.shortOf(id).ceil() ?? 0;

    final record = widget.record;
    final groups = stageDrops(
      record?.stage ?? widget.stage,
      data?.table,
      minSamples: FarmFilters.defaultMinSamples,
    );
    if (groups.isEmpty) {
      return const SizedBox.shrink();
    }
    final drops = groups.values.expand((drops) => drops);
    final measured = drops.where((drop) => drop.row != null);
    final copies = measured.where((drop) => drop.row!.permanentCopy);
    final matrix = data?.table.matrix;
    final fromEvent = (widget.hasRecord || copies.isNotEmpty) &&
        !(record?.rewardsKnown ?? false);
    final recordNotes = [
      if (fromEvent) i18n.t('stages.rewards.recordLists'),
      if (record != null && record.ownRewards)
        i18n.t('stages.rewards.recordOwn'),
      if (copies.isNotEmpty) i18n.t('stages.rewards.recordRates'),
      if (copies.any(
        (drop) => drop.row!.eventCost && drop.row!.sanityPerItem != null,
      ))
        i18n.t('stages.rewards.recordCost'),
    ];
    final notes = [
      if (aheadSource != null)
        i18n.t(
          'stages.ahead.rewards',
          {'source': aheadSource.toUpperCase()},
        ),
      if (drops.any((drop) => drop.rank != null))
        i18n.t(
          'stages.rewards.rankNote',
          {'count': FarmFilters.defaultMinSamples},
        ),
      if (drops.any((drop) => shortOf(drop.id) > 0))
        i18n.t('stages.rewards.shortNote'),
      if (data?.matrixError != null && groups.keys.any(_isDrop))
        i18n.t('stages.rewards.noRates'),
    ];

    return StageSection(
      title: i18n.t('stages.rewards'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (recordNotes.isNotEmpty) ...[
            RdNotice(text: recordNotes.join('\n')),
            const SizedBox(height: 14),
          ],
          for (final (index, MapEntry(key: group, value: drops))
              in groups.entries.indexed) ...[
            if (index > 0) const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(i18n.t(group.labelKey), style: RdText.small),
            ),
            const SizedBox(height: 8),
            switch (group) {
              StageDropGroup.first => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final drop in drops) _once(drop, shortOf(drop.id)),
                  ],
                ),
              StageDropGroup.regular || StageDropGroup.special => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, drop) in drops.indexed) ...[
                      if (index > 0) const SizedBox(height: 8),
                      _row(drop, shortOf(drop.id), fromEvent),
                    ],
                  ],
                ),
              StageDropGroup.extra || StageDropGroup.record => RdAutoGrid(
                  minTileWidth: 150,
                  gap: 8,
                  equalHeight: true,
                  children: [
                    for (final drop in drops)
                      _tile(drop, shortOf(drop.id), fromEvent),
                  ],
                ),
            },
          ],
          if (notes.isNotEmpty || measured.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final note in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(note, style: RdText.caption),
              ),
            if (measured.isNotEmpty && matrix != null)
              FarmAttribution(i18n: i18n, matrix: matrix),
          ],
        ],
      ),
    );
  }

  /// Whether [group] is one players measure.
  static bool _isDrop(StageDropGroup group) => group != StageDropGroup.first;

  String _nameOf(StageDrop drop) {
    final name = widget.items[drop.id]?.name ??
        (drop.reward?.type == 'CHAR' ? widget.operatorNames[drop.id] : null);
    if (name != null) {
      return name;
    }
    // What the region's data does not name: say what it is.
    return switch (drop.reward?.type) {
      'FURN' => i18n.t('events.reward.type.furniture'),
      'CHARM' => i18n.t('events.reward.type.charm'),
      _ => drop.id,
    };
  }

  String? _targetOf(StageDrop drop) {
    if (widget.items.containsKey(drop.id)) {
      return '/items/${Uri.encodeComponent(drop.id)}';
    }
    return drop.reward?.type == 'CHAR' &&
            widget.operatorNames.containsKey(drop.id)
        ? '/operators/${Uri.encodeComponent(drop.id)}'
        : null;
  }

  Widget _icon(StageDrop drop, double size) {
    final name = _nameOf(drop);
    if (drop.reward?.type == 'CHAR' &&
        widget.operatorNames.containsKey(drop.id)) {
      return RdPortrait(charId: drop.id, name: name, size: size, radius: 8);
    }
    final glyph = switch (drop.reward?.type) {
      'FURN' => Icons.chair_outlined,
      'CHARM' => Icons.sell_outlined,
      _ => null,
    };
    if (glyph != null && !widget.items.containsKey(drop.id)) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: RdColors.white5,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          glyph,
          size: size * 0.55,
          color: RdColors.text3,
        ),
      );
    }
    return ItemIcon(
      itemId: drop.id,
      iconId: widget.items[drop.id]?.iconId,
      name: name,
      size: size,
    );
  }

  /// The game's word for the chance; nothing for a reward it has none for.
  /// [fromEvent] says that it is the event run's: the record may not drop
  /// the item at all.
  String? _word(StageDrop drop, bool fromEvent) {
    final reward = drop.reward;
    if (reward == null) {
      return null;
    }
    final word = i18n.t('stages.occ.${reward.occPercent}');
    return fromEvent
        ? i18n.t('stages.rewards.eventWord', {'word': word})
        : word;
  }

  /// The rate where one is measured, else the game's word.
  String? _chance(StageDrop drop, bool fromEvent) {
    final row = drop.row;
    return row == null ? _word(drop, fromEvent) : formatDropRate(row.dropRate);
  }

  String? _sanity(StageDrop drop) {
    final sanity = drop.row?.sanityPerItem;
    return sanity == null
        ? null
        : i18n.t(
            'farm.row.sanityValue',
            {'value': formatSanityPerItem(sanity)},
          );
  }

  /// Whether too few clears were reported to compare [drop] with the drops
  /// of other stages.
  static bool _isThin(StageDrop drop) =>
      drop.row?.sanityPerItem != null && drop.rank == null;

  String _samples(FarmStageRow row) => i18n.t(
        'farm.row.samples',
        {'count': formatFarmCount(row.samples)},
      );

  Widget _name(StageDrop drop, {double fontSize = 13, int maxLines = 2}) =>
      Text(
        _nameOf(drop),
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: fontSize,
          color: _targetOf(drop) == null ? RdColors.text : RdColors.link,
        ),
      );

  Widget _short(int count) => RdPill(
        label: i18n.t(
          'stages.rewards.short',
          {'count': formatFarmCount(count)},
        ),
        color: RdColors.warningFill,
        textColor: RdColors.warningText,
        fontSize: 11,
      );

  /// A reward's box; a tap opens the page of the item or operator.
  Widget _box(StageDrop drop, Widget child) {
    final target = _targetOf(drop);
    return Semantics(
      button: target != null,
      label: target == null
          ? null
          : i18n.t('stages.openReward', {'name': _nameOf(drop)}),
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: target == null ? null : () => context.push(target),
          child: child,
        ),
      ),
    );
  }

  /// A first-clear reward.
  Widget _once(StageDrop drop, int short) {
    return _box(
      drop,
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _icon(drop, 36),
            const SizedBox(width: 10),
            // A reward the region's data has no name for shows its id, which
            // may be wider than a phone.
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _name(drop),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        i18n.t('stages.drop.${drop.reward!.dropType}'),
                        style: RdText.small,
                      ),
                      if (short > 0) _short(short),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A regular or special drop: the materials a stage is played for.
  Widget _row(StageDrop drop, int short, bool fromEvent) {
    final row = drop.row;
    final chance = _chance(drop, fromEvent);
    final sanity = _sanity(drop);
    return _box(
      drop,
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
        child: Row(
          children: [
            _icon(drop, 44),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _name(drop, fontSize: 14),
                            if (short > 0) _short(short),
                          ],
                        ),
                      ),
                      if (chance != null) ...[
                        const SizedBox(width: 10),
                        Text(
                          chance,
                          style: row == null
                              ? RdText.small
                              : RdText.mono(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                        ),
                      ],
                    ],
                  ),
                  if (row != null || drop.hasSources) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 10,
                            children: [
                              for (final text in [
                                if (sanity != null) sanity,
                                if (row != null) _samples(row),
                                // Why a drop with a sanity value has no
                                // rank.
                                if (_isThin(drop))
                                  i18n.t('stages.rewards.fewSamples'),
                              ])
                                Text(text, style: RdText.small),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _sources(drop),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The stage's rank, which opens every source of the material.
  Widget _sources(StageDrop drop) {
    final rank = drop.rank;
    return Semantics(
      label: rank == null
          ? i18n.t('farm.sources.open', {'name': _nameOf(drop)})
          : i18n.t('stages.rewards.rankLabel', {
              'name': _nameOf(drop),
              'rank': rank,
              'total': drop.rankedStages,
            }),
      excludeSemantics: true,
      button: true,
      onTap: () => _openSources(drop),
      child: RdChip(
        height: 32,
        label: rank == null
            ? i18n.t('farm.sources.title')
            : i18n.t('stages.rewards.rank', {
                'rank': rank,
                'total': drop.rankedStages,
              }),
        selected: rank == 1,
        trailing: const Icon(
          Icons.chevron_right,
          size: 16,
          color: RdColors.text3,
        ),
        onPressed: () => _openSources(drop),
      ),
    );
  }

  void _openSources(StageDrop drop) =>
      showFarmSourcesSheet(context, itemId: drop.id);

  /// An extra drop: there are many of them, so each is small.
  Widget _tile(StageDrop drop, int short, bool fromEvent) {
    final chance = _chance(drop, fromEvent);
    final sanity = _sanity(drop);
    final rank = drop.rank;
    return _box(
      drop,
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 7, 8, 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _icon(drop, 32),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _name(drop),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (chance != null) chance,
                      if (rank != null)
                        i18n.t('stages.rewards.rank', {
                          'rank': rank,
                          'total': drop.rankedStages,
                        }),
                      if (_isThin(drop)) i18n.t('stages.rewards.fewSamples'),
                    ].join(' · '),
                    style: RdText.small,
                  ),
                  if (sanity != null) Text(sanity, style: RdText.small),
                  if (short > 0) ...[
                    const SizedBox(height: 4),
                    _short(short),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
