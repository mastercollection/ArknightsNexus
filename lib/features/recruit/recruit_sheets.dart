import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/operator.dart';
import '../../domain/recruit_data.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/recruit_engine.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/operator_favorites.dart';
import 'recruit_providers.dart';
import 'recruit_widgets.dart';

const _sheetWidth = 640.0;

/// The rules the calculator works by, in the app's own words, with the
/// time bands and the rarity tags of the region's table.
Future<void> showRecruitRulesSheet(BuildContext context) {
  return _show(
    context,
    titleKey: 'recruit.rules.title',
    builder: (view, i18n) => _Rules(view: view, i18n: i18n),
  );
}

/// The shortest tag combinations that guarantee four or five stars. A tap
/// on one marks its tags in the calculator.
Future<void> showRecruitGuaranteedSheet(BuildContext context) {
  return _show(
    context,
    titleKey: 'recruit.guaranteed.title',
    builder: (view, i18n) => _Guaranteed(view: view, i18n: i18n),
  );
}

/// The combinations that can return one operator: [operatorId], or the one
/// picked in the sheet.
Future<void> showRecruitLookupSheet(
  BuildContext context, {
  String? operatorId,
}) {
  return _show(
    context,
    titleKey: 'recruit.lookup.title',
    builder: (view, i18n) => _Lookup(
      view: view,
      i18n: i18n,
      initialOperatorId: operatorId,
    ),
  );
}

/// The favourite operators recruitment can return, each with its narrowest
/// combinations. [onLookup] is called after the sheet closed, with the
/// operator whose whole list was asked for.
Future<void> showRecruitWatchSheet(
  BuildContext context, {
  required ValueChanged<String> onLookup,
}) {
  return _show(
    context,
    titleKey: 'recruit.watch.title',
    builder: (view, i18n) => _Watch(view: view, i18n: i18n, onLookup: onLookup),
  );
}

Future<void> _show(
  BuildContext context, {
  required String titleKey,
  required Widget Function(RecruitView view, NexusI18n i18n) builder,
}) {
  return showRdSheet<void>(
    context: context,
    maxWidth: _sheetWidth,
    dialogMaxHeight: 720,
    builder: (sheetContext) => Consumer(
      builder: (context, ref, _) {
        final i18n = ref.watch(i18nProvider);
        final view = ref.watch(recruitViewProvider).valueOrNull;
        return RdSheetFrame(
          title: i18n.t(titleKey),
          closeLabel: i18n.t('kit.viewer.close'),
          // The page under the sheet shows why there is no data.
          child: view == null || !view.engine.data.isUsable
              ? RdToolLoading(i18n: i18n, layout: RdStateLayout.left)
              : builder(view, i18n),
        );
      },
    ),
  );
}

/// Marks the tags of [combination] in the calculator and closes the sheet.
/// A combination that does not hold for the longest recruitment takes its
/// time band along, so the calculator shows the same candidates.
void _apply(
  BuildContext context,
  WidgetRef ref,
  RecruitCombination combination,
) {
  ref.read(recruitSelectionProvider.notifier).replace(
        combination.tagIds,
        maxMinutes:
            combination.shorterTime ? combination.band.maxMinutes : null,
      );
  Navigator.of(context).pop();
}

/// What a tap on a row of [results] does, for the line above the list.
String _applyHint(NexusI18n i18n, Iterable<RecruitCombination> results) {
  return i18n.t(
    results.any((result) => result.shorterTime)
        ? 'recruit.sheet.applyHintTime'
        : 'recruit.sheet.applyHint',
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, super.key});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdHeading(title, fontSize: 14),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }
}

const _bodyStyle = TextStyle(fontSize: 13, height: 1.55, color: RdColors.text2);

class _Rules extends StatelessWidget {
  const _Rules({required this.view, required this.i18n});

  final RecruitView view;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final engine = view.engine;
    final longest = recruitTime(engine.longestBand.maxMinutes);
    final special = engine.specialTags;
    // The rarities no recruitment time reaches, with the tag that does.
    final tagOnly = [
      for (final (tag, rarities) in special)
        for (final rarity in rarities)
          if (!engine.bands.any(
            (band) => rarity >= band.minRarity && rarity <= band.maxRarity,
          ))
            (tag, rarity),
    ];
    final shorter = engine.shorterTimeTags;

    final sections = <Widget>[
      if (engine.hasTimes)
        _Section(
          title: i18n.t('recruit.rules.bands.title'),
          children: [
            RdInset(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  for (final (index, band) in engine.bands.indexed) ...[
                    if (index > 0)
                      const Divider(height: 1, color: RdColors.hairline),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              i18n.t('recruit.rules.bands.time', {
                                'from': recruitTime(band.minMinutes),
                                'to': recruitTime(band.maxMinutes),
                              }),
                              style: RdText.mono(fontSize: 13),
                            ),
                          ),
                          Text(
                            band.minRarity == band.maxRarity
                                ? recruitStars(i18n, band.minRarity)
                                : '${recruitStars(i18n, band.minRarity)} – '
                                    '${recruitStars(i18n, band.maxRarity)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: RdColors.rarity,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(i18n.t('recruit.rules.bands.note'), style: RdText.caption),
          ],
        )
      else
        RdNotice(
          text: i18n.t('recruit.data.partial'),
          tone: RdNoticeTone.warn,
        ),
      if (special.isNotEmpty)
        _Section(
          title: i18n.t('recruit.rules.special.title'),
          children: [
            for (final (tag, rarities) in special)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  i18n.t(
                    engine.hasTimes
                        ? 'recruit.rules.special.row'
                        : 'recruit.rules.special.rowNoTime',
                    {
                      'tag': tag.name,
                      'rarity': [
                        for (final rarity in rarities)
                          recruitStars(i18n, rarity),
                      ].join(' / '),
                      'time': longest,
                    },
                  ),
                  style: _bodyStyle,
                ),
              ),
            for (final (tag, rarity) in tagOnly)
              Text(
                i18n.t(
                  'recruit.rules.special.only',
                  {'tag': tag.name, 'rarity': recruitStars(i18n, rarity)},
                ),
                style: _bodyStyle,
              ),
          ],
        ),
      if (engine.hasTimes && shorter.isNotEmpty)
        _Section(
          title: i18n.t('recruit.rules.shorter.title'),
          children: [
            Text(
              i18n.t('recruit.rules.shorter.body', {
                'time': longest,
                'rarity': recruitStars(i18n, engine.longestBand.minRarity),
              }),
              style: _bodyStyle,
            ),
            const SizedBox(height: 8),
            for (final result in shorter)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    RecruitGuaranteeBadge(combination: result, i18n: i18n),
                    const SizedBox(width: 8),
                    Flexible(
                      child: RecruitTagPills(
                        engine: engine,
                        tagIds: result.tagIds,
                      ),
                    ),
                    const SizedBox(width: 8),
                    RecruitTimePill.of(result, i18n: i18n),
                  ],
                ),
              ),
          ],
        ),
      _Section(
        title: i18n.t('recruit.rules.reading.title'),
        children: [
          Text(
            i18n.t('recruit.rules.reading.exact', {
              'rarity': recruitStars(i18n, recruitHighRarity + 1),
            }),
            style: _bodyStyle,
          ),
          Text(
            i18n.t('recruit.rules.reading.atLeast', {
              'rarity': recruitStars(i18n, recruitHighRarity),
            }),
            style: _bodyStyle,
          ),
          const SizedBox(height: 6),
          Text(
            i18n.t(
              'recruit.rules.reading.limit',
              {'limit': recruitTagLimit, 'size': recruitCombinationSize},
            ),
            style: _bodyStyle,
          ),
        ],
      ),
      RdNotice(text: i18n.t('recruit.rules.assumption')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, section) in sections.indexed) ...[
          if (index > 0) const SizedBox(height: 18),
          section,
        ],
      ],
    );
  }
}

/// A row of a sheet's list: a guarantee, tags and a trailing note. A tap
/// marks the tags in the calculator, with the row's recruitment time when
/// that is a shorter one.
class _CombinationRow extends ConsumerWidget {
  const _CombinationRow({
    required this.combination,
    required this.view,
    required this.i18n,
    required this.trailing,
    this.detail,
    this.change,
    this.showTime = true,
    super.key,
  });

  final RecruitCombination combination;
  final RecruitView view;
  final NexusI18n i18n;
  final String trailing;

  /// Whether a shorter recruitment time is said on the row; false when a
  /// note above the list says it for every row. A row that a still shorter
  /// time changes says its times either way.
  final bool showTime;

  /// A line under the tags (the candidates' names).
  final String? detail;

  /// What the coming operators change; null for nothing.
  final RecruitChange? change;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine = view.engine;
    return Semantics(
      button: true,
      hint: i18n.t('recruit.sheet.apply'),
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.inner),
          onTap: () => _apply(context, ref, combination),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RecruitGuaranteeBadge(combination: combination, i18n: i18n),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          for (final tagId in combination.tagIds)
                            RdPill(
                              label: engine.tag(tagId)?.name ?? '$tagId',
                              color: RdColors.surface2,
                              textColor: RdColors.text,
                              fontSize: 13,
                            ),
                          if (combination.shorterTime &&
                              engine.hasTimes &&
                              (showTime || !combination.anyShorterTime))
                            RecruitTimePill.of(combination, i18n: i18n),
                        ],
                      ),
                      if (detail != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          detail!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RdText.small,
                        ),
                      ],
                      if (change case final change?) ...[
                        const SizedBox(height: 6),
                        RecruitChangeNote(change: change, i18n: i18n),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(trailing, style: RdText.small),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Guaranteed extends StatefulWidget {
  const _Guaranteed({required this.view, required this.i18n});

  final RecruitView view;
  final NexusI18n i18n;

  @override
  State<_Guaranteed> createState() => _GuaranteedState();
}

class _GuaranteedState extends State<_Guaranteed> {
  int _minRarity = recruitHighRarity;

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final view = widget.view;
    final engine = view.engine;
    final results = engine.guaranteed(_minRarity);
    final lost = switch (view.before) {
      final before? => engine.lostGuarantees(before, _minRarity),
      null => const <RecruitCombination>[],
    };
    final special = [for (final (tag, _) in engine.specialTags) tag.name];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdSegmented<int>(
          semanticLabel: i18n.t('recruit.guaranteed.title'),
          selected: _minRarity,
          onChanged: (value) => setState(() => _minRarity = value),
          segments: [
            for (final rarity in const [
              recruitHighRarity,
              recruitHighRarity + 1,
            ])
              RdSegment(
                rarity,
                i18n.t('recruit.guaranteed.tab', {
                  'rarity': recruitStars(i18n, rarity),
                  'count': engine.guaranteed(rarity).length,
                }),
                key: Key('recruit-guaranteed-$rarity'),
              ),
          ],
        ),
        RecruitComingSwitch(
          view: view,
          i18n: i18n,
          padding: const EdgeInsets.only(top: 10),
        ),
        const SizedBox(height: 10),
        Text(
          [
            i18n.t(
              engine.hasTimes
                  ? 'recruit.guaranteed.intro'
                  : 'recruit.guaranteed.introNoTime',
              {
                'time': recruitTime(engine.longestBand.maxMinutes),
                'rarity': recruitStars(i18n, _minRarity),
              },
            ),
            if (special.isNotEmpty)
              i18n.t(
                'recruit.guaranteed.special',
                {'tags': special.join(' · ')},
              ),
            _applyHint(i18n, [...results, ...lost]),
          ].join(' '),
          style: RdText.caption,
        ),
        const SizedBox(height: 12),
        if (results.isEmpty)
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            surface: RdStateSurface.inner,
            title: i18n.t('recruit.guaranteed.empty'),
          ),
        for (final (index, result) in results.indexed) ...[
          if (index > 0) const SizedBox(height: 6),
          _row(result),
        ],
        if (lost.isNotEmpty) ...[
          const SizedBox(height: 18),
          _Section(
            key: const Key('recruit-guaranteed-lost'),
            title: i18n.t('recruit.coming.lost', {
              'rarity': recruitStars(i18n, _minRarity),
              'count': lost.length,
            }),
            children: [
              for (final (index, result) in lost.indexed) ...[
                if (index > 0) const SizedBox(height: 6),
                _row(result),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _row(RecruitCombination result) {
    final i18n = widget.i18n;
    final view = widget.view;
    return _CombinationRow(
      key: Key('recruit-guaranteed-row-${result.tagIds.join('-')}'),
      combination: result,
      change: view.changeOf(result),
      view: view,
      i18n: i18n,
      trailing: i18n.t(
        'recruit.candidates.count',
        {'count': result.candidates.length},
      ),
      detail: [
        for (final entry in result.candidates) view.nameOf(entry.operatorId),
      ].join(' · '),
    );
  }
}

class _Lookup extends StatefulWidget {
  const _Lookup({
    required this.view,
    required this.i18n,
    this.initialOperatorId,
  });

  final RecruitView view;
  final NexusI18n i18n;
  final String? initialOperatorId;

  @override
  State<_Lookup> createState() => _LookupState();
}

class _LookupState extends State<_Lookup> {
  final _search = TextEditingController();
  String? _operatorId;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialOperatorId?.trim();
    _operatorId = initial == null || initial.isEmpty ? null : initial;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final operatorId = _operatorId;
    return operatorId == null ? _picker() : _results(operatorId);
  }

  Widget _picker() {
    final i18n = widget.i18n;
    final view = widget.view;
    final query = _search.text.trim().toLowerCase();
    // Highest rarity first; the pool keeps the table's order inside one.
    final entries = [
      for (var rarity = 6; rarity >= 1; rarity--)
        for (final entry in view.engine.data.pool)
          if (entry.rarity == rarity &&
              (query.isEmpty ||
                  _matches(view.operators[entry.operatorId], query)))
            entry,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RdSearchField(
          controller: _search,
          hintText: i18n.t('recruit.lookup.search'),
          onChanged: (_) => setState(() {}),
        ),
        RecruitComingSwitch(
          view: view,
          i18n: i18n,
          padding: const EdgeInsets.only(top: 10),
        ),
        const SizedBox(height: 10),
        Text(
          i18n.t(
            'recruit.lookup.pool',
            {'count': view.poolSize},
          ),
          style: RdText.caption,
        ),
        const SizedBox(height: 10),
        if (entries.isEmpty)
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            surface: RdStateSurface.inner,
            title: i18n.t('recruit.lookup.noMatch'),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in entries)
                RdChip(
                  key: Key('recruit-lookup-${entry.operatorId}'),
                  label: view.nameOf(entry.operatorId),
                  height: 34,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Text(
                        recruitStars(i18n, entry.rarity),
                        style: const TextStyle(
                          fontSize: 11,
                          color: RdColors.rarity,
                        ),
                      ),
                      if (view.coming.containsKey(entry.operatorId))
                        RecruitComingBadge(
                          operatorId: entry.operatorId,
                          view: view,
                          i18n: i18n,
                        ),
                    ],
                  ),
                  onPressed: () =>
                      setState(() => _operatorId = entry.operatorId),
                ),
            ],
          ),
      ],
    );
  }

  bool _matches(OperatorSummary? operator, String query) {
    if (operator == null) {
      return false;
    }
    return operator.name.toLowerCase().contains(query) ||
        operator.codename.toLowerCase().contains(query);
  }

  Widget _results(String operatorId) {
    final i18n = widget.i18n;
    final view = widget.view;
    final engine = view.engine;
    final coming = view.coming[operatorId];
    final entry = engine.entry(operatorId) ?? coming?.entry;
    final name = view.nameOf(operatorId);
    final results = engine.combinationsFor(operatorId);

    final header = Row(
      children: [
        RdPortrait(charId: operatorId, name: name, size: 44, radius: 10),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: RdText.sectionTitle,
              ),
              if (entry != null)
                Row(
                  spacing: 6,
                  children: [
                    Text(
                      recruitStars(i18n, entry.rarity),
                      style:
                          const TextStyle(fontSize: 12, color: RdColors.rarity),
                    ),
                    if (coming != null)
                      Flexible(
                        child: RecruitComingBadge(
                          operatorId: operatorId,
                          view: view,
                          i18n: i18n,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        // Beside a button of large text the name has no room.
        if (MediaQuery.textScalerOf(context).scale(10) > 14)
          RdIconButton(
            icon: Icons.swap_horiz,
            tooltip: i18n.t('recruit.lookup.change'),
            filled: false,
            onPressed: () => setState(() => _operatorId = null),
          )
        else
          RdButton(
            label: i18n.t('recruit.lookup.change'),
            icon: Icons.swap_horiz,
            variant: RdButtonVariant.ghost,
            height: 40,
            onPressed: () => setState(() => _operatorId = null),
          ),
      ],
    );

    if (entry == null || results.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 14),
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            surface: RdStateSurface.inner,
            title: i18n.t(
              coming == null
                  ? 'recruit.lookup.notInPool.title'
                  : 'recruit.coming.lookup.title',
            ),
            message: i18n.t(
              coming == null
                  ? 'recruit.lookup.notInPool.message'
                  : 'recruit.coming.lookup.message',
              {'source': coming?.source.toUpperCase() ?? ''},
            ),
          ),
          RecruitComingSwitch(
            view: view,
            i18n: i18n,
            padding: const EdgeInsets.only(top: 12),
          ),
        ],
      );
    }

    // What every combination has in common: a tag that has to be there and
    // a timer that has to be short.
    final needed = _neededTag(engine, results);
    final band = results.first.band;
    final sameBand = results.every((result) => result.band == band);
    final timeNote = engine.hasTimes && sameBand && results.first.shorterTime;
    final notes = [
      if (needed != null)
        i18n.t('recruit.lookup.needsTag', {'tag': needed.name}),
      if (timeNote)
        i18n.t(
          'recruit.lookup.needsTime',
          {'time': recruitTime(band.maxMinutes)},
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        RecruitComingSwitch(
          view: view,
          i18n: i18n,
          padding: const EdgeInsets.only(top: 12),
        ),
        const SizedBox(height: 12),
        Text(
          [i18n.t('recruit.lookup.intro'), _applyHint(i18n, results)].join(' '),
          style: RdText.caption,
        ),
        for (final note in notes) ...[
          const SizedBox(height: 8),
          RdNotice(text: note, tone: RdNoticeTone.warn),
        ],
        const SizedBox(height: 12),
        for (final (index, result) in results.indexed) ...[
          if (index > 0) const SizedBox(height: 6),
          _CombinationRow(
            key: Key('recruit-lookup-row-${result.tagIds.join('-')}'),
            combination: result,
            // Every one is new for a coming operator: the badge says so.
            change: coming == null
                ? view.changeOf(result, including: operatorId)
                : null,
            view: view,
            i18n: i18n,
            showTime: !timeNote,
            trailing: result.candidates.length == 1
                ? i18n.t('recruit.lookup.only')
                : i18n.t(
                    'recruit.lookup.among',
                    {'count': result.candidates.length},
                  ),
          ),
        ],
      ],
    );
  }

  /// The rarity tag every one of [results] contains, if there is one.
  RecruitTag? _neededTag(
    RecruitEngine engine,
    List<RecruitCombination> results,
  ) {
    for (final (tag, _) in engine.specialTags) {
      if (results.every((result) => result.tagIds.contains(tag.id))) {
        return tag;
      }
    }
    return null;
  }
}

/// Combinations shown per favourite before "all combinations".
const _watchRows = 3;

class _Watch extends ConsumerWidget {
  const _Watch({
    required this.view,
    required this.i18n,
    required this.onLookup,
  });

  final RecruitView view;
  final NexusI18n i18n;
  final ValueChanged<String> onLookup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(operatorFavoritesProvider).valueOrNull;
    if (favorites == null) {
      return RdToolLoading(i18n: i18n, layout: RdStateLayout.left);
    }
    final engine = view.engine;
    // Highest rarity first, in the pool's order.
    final watched = [
      for (var rarity = 6; rarity >= 1; rarity--)
        for (final entry in engine.data.pool)
          if (entry.rarity == rarity && favorites.contains(entry.operatorId))
            entry,
    ];
    final comingSwitch = RecruitComingSwitch(
      view: view,
      i18n: i18n,
      padding: const EdgeInsets.only(bottom: 12),
    );
    if (watched.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (view.coming.keys.any(favorites.contains)) comingSwitch,
          RdStatePanel(
            kind: RdStateKind.empty,
            layout: RdStateLayout.left,
            surface: RdStateSurface.inner,
            title: i18n.t(
              favorites.isEmpty
                  ? 'recruit.watch.empty.title'
                  : 'recruit.watch.none.title',
            ),
            message: i18n.t(
              favorites.isEmpty
                  ? 'recruit.watch.empty.message'
                  : 'recruit.watch.none.message',
              {'count': favorites.length},
            ),
          ),
        ],
      );
    }
    final results = {
      for (final entry in watched)
        entry.operatorId: engine.combinationsFor(entry.operatorId),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        comingSwitch,
        Text(
          [
            i18n.t('recruit.watch.intro', {
              'count': watched.length,
              'total': favorites.length,
            }),
            _applyHint(i18n, [
              for (final rows in results.values) ...rows.take(_watchRows),
            ]),
          ].join(' '),
          style: RdText.caption,
        ),
        for (final entry in watched) ...[
          const SizedBox(height: 16),
          _watched(context, entry, results[entry.operatorId]!),
        ],
      ],
    );
  }

  Widget _watched(
    BuildContext context,
    RecruitPoolEntry entry,
    List<RecruitCombination> results,
  ) {
    final name = view.nameOf(entry.operatorId);
    final shown = results.take(_watchRows).toList();
    final coming = view.coming.containsKey(entry.operatorId);
    return Column(
      key: Key('recruit-watch-${entry.operatorId}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            RdPortrait(
              charId: entry.operatorId,
              name: name,
              size: 36,
              radius: 8,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: name),
                        TextSpan(
                          text: '  ${recruitStars(i18n, entry.rarity)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: RdColors.rarity,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.sectionTitle,
                  ),
                  if (coming)
                    RecruitComingBadge(
                      operatorId: entry.operatorId,
                      view: view,
                      i18n: i18n,
                    ),
                ],
              ),
            ),
            if (results.length > shown.length)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: RdButton(
                  label: i18n.t(
                    'recruit.watch.all',
                    {'count': results.length},
                  ),
                  variant: RdButtonVariant.ghost,
                  height: 36,
                  onPressed: () {
                    Navigator.of(context).pop();
                    onLookup(entry.operatorId);
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final (index, result) in shown.indexed) ...[
          if (index > 0) const SizedBox(height: 6),
          _CombinationRow(
            combination: result,
            change: coming
                ? null
                : view.changeOf(result, including: entry.operatorId),
            view: view,
            i18n: i18n,
            trailing: result.candidates.length == 1
                ? i18n.t('recruit.lookup.only')
                : i18n.t(
                    'recruit.lookup.among',
                    {'count': result.candidates.length},
                  ),
          ),
        ],
      ],
    );
  }
}
