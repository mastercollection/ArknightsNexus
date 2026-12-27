import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/operator.dart';
import '../../domain/packs/events.dart';
import '../../domain/packs/rogue_guide.dart';
import '../../domain/packs/rogue_mechanics.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../events/events_providers.dart';
import '../events/events_widgets.dart';
import '../shared/region_async.dart';
import '../shared/region_snapshot_providers.dart';
import 'rogue_enemies_tab.dart' show RogueEstimatePill;
import 'rogue_filter.dart';
import 'rogue_providers.dart';
import 'rogue_relic_sheet.dart';
import 'rogue_widgets.dart';

/// Sections the page says something about that the game does not.
const _noted = {
  'dice',
  'rolls',
  'collapse',
  'interpretation',
  'tosses',
  'monthly',
};

/// Sections whose values rest on a reading of the data (their note says
/// which).
const _estimated = {'interpretation'};

/// From this width on the entries stand in two columns.
const double _twoColumns = 900;
const double _gap = 12;

/// A text of the mechanics as the page shows it: a code of the app by its
/// string, by its own last part when there is none yet.
String rogueMechanicText(NexusI18n i18n, String text) {
  if (!text.startsWith('@')) {
    return text;
  }
  final code = text.substring(1);
  final key = 'rogue.mech.code.$code';
  final label = i18n.t(key);
  return label == key ? code.split('.').last : label;
}

/// What only this theme has, and the vouchers, tools, monthly squads and
/// challenges every theme has.
class RogueMechanicsTab extends ConsumerStatefulWidget {
  const RogueMechanicsTab({
    required this.topicId,
    required this.guide,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;

  @override
  ConsumerState<RogueMechanicsTab> createState() => _RogueMechanicsTabState();
}

class _RogueMechanicsTabState extends ConsumerState<RogueMechanicsTab> {
  late final TextEditingController _search;

  AutoDisposeStateProvider<RogueMechanicFilter> get _provider =>
      rogueMechanicFilterProvider(widget.topicId);

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(_provider).query);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _set({String? query, required String? section}) {
    final notifier = ref.read(_provider.notifier);
    notifier.state = RogueMechanicFilter(
      query: query ?? notifier.state.query,
      section: section,
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    return ref
        .watch(visibleRogueMechanicsProvider(widget.topicId))
        .orLoading
        .when(
          skipLoadingOnReload: true,
          loading: () => Align(
            alignment: Alignment.topCenter,
            child: RdToolLoading(i18n: i18n),
          ),
          error: (error, _) => Align(
            alignment: Alignment.topCenter,
            child: ToolFailureView(
              i18n: i18n,
              error: error,
              onRetry: () => ref.invalidate(rogueMechanicsOfProvider),
            ),
          ),
          data: (mechanics) => LayoutBuilder(
            builder: (context, constraints) => _list(
              i18n,
              mechanics,
              columns: constraints.maxWidth >= _twoColumns ? 2 : 1,
            ),
          ),
        );
  }

  Widget _list(
    NexusI18n i18n,
    RogueMechanics mechanics, {
    required int columns,
  }) {
    final filter = ref.watch(_provider);
    final view = applyRogueMechanicFilter(
      mechanics,
      filter,
      textOf: (text) => rogueMechanicText(i18n, text),
    );
    final rows = _rowsOf(view.sections, columns);
    return CustomScrollView(
      key: const PageStorageKey('rogue-mechanics'),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: RdSearchField(
                  controller: _search,
                  hintText: i18n.t('rogue.mech.search'),
                  onChanged: (query) =>
                      _set(query: query, section: filter.section),
                ),
              ),
              const SizedBox(height: 12),
              RdFacetChips<String>(
                compact: true,
                facet: RdFacet(
                  label: i18n.t('rogue.mech.section'),
                  single: true,
                  selected: {if (filter.section case final id?) id},
                  onChanged: (picked) => _set(section: picked.firstOrNull),
                  options: [
                    for (final section in mechanics.sections)
                      RdFacetOption(
                        value: section.id,
                        label: i18n.t('rogue.mech.${section.id}'),
                        count: view.counts[section.id] ?? 0,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                i18n.t(
                  'rogue.count',
                  {'shown': view.shown, 'total': view.total},
                ),
                style: RdText.small,
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: RdStatePanel(
              kind: RdStateKind.empty,
              title: i18n.t('rogue.empty'),
            ),
          )
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => switch (rows[index]) {
              _SectionRow(:final section, :final isFirst) => _SectionHead(
                  section: section,
                  isFirst: isFirst,
                  i18n: i18n,
                ),
              _GroupRow(:final group) => Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: Text(
                    rogueMechanicText(i18n, group),
                    style: RdText.sectionTitle.copyWith(color: RdColors.text2),
                  ),
                ),
              _EntryRow(:final sectionId, :final entries) => Padding(
                  padding: const EdgeInsets.only(bottom: _gap),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < columns; i++) ...[
                        if (i > 0) const SizedBox(width: _gap),
                        Expanded(
                          child: i < entries.length
                              ? _MechanicCard(
                                  key: ValueKey(
                                    'rogue-mech-$sectionId-${entries[i].id}',
                                  ),
                                  topicId: widget.topicId,
                                  guide: widget.guide,
                                  sectionId: sectionId,
                                  entry: entries[i],
                                  i18n: i18n,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
            },
          ),
        SliverToBoxAdapter(child: SizedBox(height: rogueListEnd(context))),
      ],
    );
  }
}

/// A line of the list, which is built as it scrolls into view.
sealed class _ListRow {
  const _ListRow();
}

final class _SectionRow extends _ListRow {
  const _SectionRow(this.section, {required this.isFirst});

  final RogueMechanicSection section;
  final bool isFirst;
}

final class _GroupRow extends _ListRow {
  const _GroupRow(this.group);

  final String group;
}

final class _EntryRow extends _ListRow {
  const _EntryRow(this.sectionId, this.entries);

  final String sectionId;
  final List<RogueMechanic> entries;
}

List<_ListRow> _rowsOf(List<RogueMechanicSection> sections, int columns) => [
      for (final (index, section) in sections.indexed) ...[
        _SectionRow(section, isFirst: index == 0),
        for (final MapEntry(key: group, value: entries)
            in _byGroup(section.entries).entries) ...[
          if (group.isNotEmpty) _GroupRow(group),
          for (var i = 0; i < entries.length; i += columns)
            _EntryRow(section.id, entries.skip(i).take(columns).toList()),
        ],
      ],
    ];

Map<String, List<RogueMechanic>> _byGroup(List<RogueMechanic> entries) {
  final groups = <String, List<RogueMechanic>>{};
  for (final entry in entries) {
    (groups[entry.group] ??= []).add(entry);
  }
  return groups;
}

class _SectionHead extends StatelessWidget {
  const _SectionHead({
    required this.section,
    required this.isFirst,
    required this.i18n,
  });

  final RogueMechanicSection section;
  final bool isFirst;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: ValueKey('rogue-mech-${section.id}'),
      padding: EdgeInsets.only(top: isFirst ? 0 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RogueSectionHeader(
            title: i18n.t('rogue.mech.${section.id}'),
            count: section.entries.length,
            note: _noted.contains(section.id)
                ? i18n.t('rogue.mech.note.${section.id}')
                : null,
            pills: [
              if (_estimated.contains(section.id))
                RogueEstimatePill(i18n: i18n),
            ],
          ),
          if (section.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: RogueText(section.text),
            ),
        ],
      ),
    );
  }
}

class _MechanicCard extends StatelessWidget {
  const _MechanicCard({
    required this.topicId,
    required this.guide,
    required this.sectionId,
    required this.entry,
    required this.i18n,
    super.key,
  });

  final String topicId;
  final RogueGuide guide;
  final String sectionId;
  final RogueMechanic entry;
  final NexusI18n i18n;

  static const _effectStyle = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text,
  );
  static const _flavourStyle = TextStyle(
    fontSize: 12,
    height: 1.55,
    color: RdColors.text3,
  );

  /// Some entries have no name in the game: they go by the number they have
  /// in the table.
  String get _title {
    if (entry.name.isNotEmpty) {
      return entry.name;
    }
    final key = switch (sectionId) {
      'tosses' => 'rogue.mech.toss',
      'collapse' => 'rogue.mech.rule',
      _ => 'rogue.mech.roll',
    };
    return i18n.t(key, {'number': _lastNumber.firstMatch(entry.id)?[0] ?? ''});
  }

  static final _lastNumber = RegExp(r'\d+$');

  @override
  Widget build(BuildContext context) {
    final relics = [
      for (final id in entry.relicIds)
        if (guide.relic(id) case final relic?) relic,
    ];
    // The first step of a paradigm has the name of the whole.
    String previous = _title;
    return RdCard.tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(_title, style: RdText.sectionTitle.copyWith(height: 1.35)),
              if (entry.unreleasedSource case final source?)
                RogueUnreleasedBadge(source: source, i18n: i18n, small: true),
            ],
          ),
          if (entry.facts.isNotEmpty) ...[
            const SizedBox(height: 6),
            _Facts(facts: entry.facts, i18n: i18n),
          ],
          if (entry.effect.isNotEmpty) ...[
            const SizedBox(height: 6),
            RogueText(entry.effect, style: _effectStyle),
          ],
          for (final level in entry.levels) ...[
            const SizedBox(height: 8),
            () {
              final label = rogueMechanicText(i18n, level.label);
              final isRepeated = label == previous;
              previous = label;
              return _Level(
                level: level,
                label: isRepeated && entry.levels.first != level ? '' : label,
                i18n: i18n,
              );
            }(),
          ],
          if (entry.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            RogueText(entry.text, style: _flavourStyle),
          ],
          for (final relic in relics) ...[
            const SizedBox(height: 10),
            RogueLink(
              key: ValueKey('rogue-mech-relic-${relic.id}'),
              leading: RogueRelicIcon(relic: relic, size: 32),
              label: relic.name,
              note: i18n.t('rogue.mech.relic'),
              onTap: () => showRogueRelicSheet(
                context,
                topicId: topicId,
                guide: guide,
                relic: relic,
              ),
            ),
          ],
          if (entry.operatorIds.isNotEmpty) _Operators(ids: entry.operatorIds),
          if (entry.rewards.isNotEmpty) _Rewards(rewards: entry.rewards),
        ],
      ),
    );
  }
}

/// A step or an outcome: its label, what it does and its values.
class _Level extends StatelessWidget {
  const _Level({required this.level, required this.label, required this.i18n});

  final RogueMechanicLevel level;
  final String label;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RdInset(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (label.isNotEmpty || level.facts.length == 1)
              Wrap(
                spacing: 12,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (label.isNotEmpty)
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: RdColors.accentText,
                      ),
                    ),
                  if (level.facts.length == 1)
                    _Facts(facts: level.facts, i18n: i18n),
                ],
              ),
            if (level.facts.length > 1) _Facts(facts: level.facts, i18n: i18n),
            if (level.effect.isNotEmpty)
              RogueText(level.effect, style: _MechanicCard._effectStyle),
            if (level.text.isNotEmpty)
              RogueText(level.text, style: _MechanicCard._flavourStyle),
          ],
        ),
      ),
    );
  }
}

/// `Rarity 4   Toil 5` in one quiet line that wraps.
class _Facts extends StatelessWidget {
  const _Facts({required this.facts, required this.i18n});

  final Map<String, String> facts;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        for (final MapEntry(:key, :value) in facts.entries)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${i18n.t('rogue.mech.fact.$key')} '),
                TextSpan(
                  text: rogueMechanicText(i18n, value),
                  style: const TextStyle(
                    color: RdColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            style: RdText.small,
          ),
      ],
    );
  }
}

/// What completing the entry gives, each leading to the item's page.
class _Rewards extends ConsumerWidget {
  const _Rewards({required this.rewards});

  final List<RogueReward> rewards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final lookup =
        ref.watch(eventsLookupProvider).valueOrNull ?? EventsLookup.empty;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(i18n.t('rogue.mech.rewards'), style: RdText.small),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final reward in rewards)
                EventRewardChip(
                  key: ValueKey('rogue-mech-reward-${reward.id}'),
                  reward: EventReward(
                    type: reward.type,
                    id: reward.id,
                    count: reward.count,
                  ),
                  lookup: lookup,
                  i18n: i18n,
                  dense: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The members of a monthly squad the region has, each leading to its page.
class _Operators extends ConsumerWidget {
  const _Operators({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operators = ref.watch(regionSnapshotProvider).valueOrNull?.operators;
    final members = <OperatorDetail>[
      for (final id in ids)
        for (final operator in operators ?? const <OperatorDetail>[])
          if (operator.id == id) operator,
    ];
    if (members.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final operator in members)
            RdChip(
              key: ValueKey('rogue-mech-operator-${operator.id}'),
              label: operator.name,
              height: 40,
              onPressed: () => context.push(
                '/operators/${Uri.encodeComponent(operator.id)}',
              ),
            ),
        ],
      ),
    );
  }
}
