import '../../../../domain/packs/rogue_mechanics.dart';
import '../../../../raw_models/raw_helpers.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_mechanics_early.dart';
import 'rogue_mechanics_late.dart';
import 'rogue_mechanics_rows.dart';
import 'rogue_theme.dart';

/// The mechanics of [theme] and the lists every theme has beside them. What
/// the same theme has in the regions of [ahead] and the region itself has
/// not comes after its own entries and carries its source.
RogueMechanics normalizeRogueMechanics(
  String topicId,
  RogueTheme theme, {
  List<RogueAheadTheme> ahead = const [],
}) {
  if (!rogueThemesWithMechanics.contains(topicId)) {
    return const RogueMechanics(sections: []);
  }
  var merged = _sectionsOf(topicId, theme);
  final known = {...theme.raw.items.keys, ..._idsOf(merged)};
  for (final (:source, theme: aheadTheme) in ahead) {
    final sections = _sectionsOf(topicId, aheadTheme, isAhead: true);
    merged = _merge(merged, sections, source, known);
    known
      ..addAll(aheadTheme.raw.items.keys)
      ..addAll(_idsOf(sections));
  }
  return RogueMechanics(sections: merged);
}

List<RogueMechanicSection> _sectionsOf(
  String topicId,
  RogueTheme theme, {
  bool isAhead = false,
}) =>
    [
      ...switch (topicId) {
        'rogue_1' => rogueMechanics1(theme),
        'rogue_2' => rogueMechanics2(theme),
        'rogue_3' => rogueMechanics3(theme),
        'rogue_4' => rogueMechanics4(theme),
        'rogue_5' => rogueMechanics5(theme),
        'rogue_6' => rogueMechanics6(theme),
        _ => const <RogueMechanicSection>[],
      },
      ..._listsOf(theme, isAhead: isAhead),
    ];

Iterable<String> _idsOf(List<RogueMechanicSection> sections) => [
      for (final section in sections)
        for (final entry in section.entries) '${section.id}/${entry.id}',
    ];

List<RogueMechanicSection> _merge(
  List<RogueMechanicSection> own,
  List<RogueMechanicSection> ahead,
  String source,
  Set<String> known,
) {
  final groups = {
    for (final section in own)
      for (final entry in section.entries)
        '${section.id}/${entry.id}': entry.group,
  };
  final added = {
    for (final section in ahead)
      section.id: () {
        // A kind goes by the name the region has for it, found over an entry
        // both have.
        final ownGroup = {
          for (final entry in section.entries)
            if (groups['${section.id}/${entry.id}'] case final group?)
              entry.group: group,
        };
        return [
          for (final entry in section.entries)
            if (!known.contains(entry.id) &&
                !known.contains('${section.id}/${entry.id}'))
              entry.from(source, group: ownGroup[entry.group]),
        ];
      }(),
  };
  final ownIds = {for (final section in own) section.id};
  return [
    for (final section in own)
      RogueMechanicSection(
        id: section.id,
        text: section.text,
        entries: [...section.entries, ...?added[section.id]],
      ),
    for (final section in ahead)
      if (!ownIds.contains(section.id) && added[section.id]!.isNotEmpty)
        RogueMechanicSection(id: section.id, entries: added[section.id]!),
  ];
}

/// Vouchers, tools, monthly squads and challenges, which all themes have.
/// With [isAhead] they are those of a region ahead, whose months are not when
/// the squads come to the pack's own region.
List<RogueMechanicSection> _listsOf(
  RogueTheme theme, {
  required bool isAhead,
}) {
  final lists = theme.raw.lists;
  // A squad's row gives a number of tokens and not which. A theme has two:
  // the one of its reward track, and the one of its permanent upgrades. All
  // upgrades together cost 1,900 at most (`outerBuffTokenSum`) and the squads
  // of a theme give 8,000, so it is the first. The page says that we read it
  // so.
  final tokenId = rogueString(rawMap(lists['detailConst']), 'tokenBpId');
  return [
    ...rogueSection(
      'vouchers',
      // The same voucher has a row per way to get it.
      rogueDistinct(
        [
          for (final (group, table) in const [
            ('@voucher.recruit', 'recruitTickets'),
            ('@voucher.promote', 'upgradeTickets'),
          ])
            for (final row in rogueRows(lists[table]))
              if (theme.named(rogueString(row, 'id')) case final item?)
                rogueItemEntry(item, group: group),
        ],
        (ticket) => (ticket.name, ticket.effect),
      ),
    ),
    ...rogueSection('tools', [
      for (final table in const ['traps', 'exploreTools'])
        for (final row in rogueRows(lists[table]))
          if (theme.named(rogueString(row, 'itemId')) case final item?)
            RogueMechanic(
              id: item.id,
              name: item.name,
              effect: {item.usage, rogueString(row, 'trapDesc')}
                  .where((text) => text.isNotEmpty)
                  .join('\n'),
              text: item.description == item.usage ? '' : item.description,
            ),
    ]),
    ...rogueSection('monthly', [
      for (final row in rogueRows(lists['monthSquad']))
        RogueMechanic(
          id: rogueString(row, 'id'),
          name: rogueString(row, 'teamName'),
          effect: rogueString(row, 'taskDes'),
          text: rogueString(row, 'teamDes'),
          facts: {
            if (rogueString(row, 'teamYear') case final year
                when year.isNotEmpty && !isAhead)
              'month': '$year-${rogueString(row, 'teamMonth')}',
          },
          operatorIds: [
            for (final member in rogueRows(row['teamChars']))
              rogueString(member, 'teamCharId'),
          ],
          rewards: [
            ..._rewardsOf(row['items']),
            if (rawInt(row, 'tokenRewardNum') case final count
                when count > 0 && tokenId.isNotEmpty)
              RogueReward(id: tokenId, count: count),
          ],
        ),
    ]),
    ...rogueSection('challenges', [
      for (final row in rogueRows(lists['challenges']))
        RogueMechanic(
          id: rogueString(row, 'challengeId'),
          name: rogueString(row, 'challengeName'),
          group: rogueString(row, 'challengeGroupName'),
          text: rogueString(row, 'challengeDes'),
          effect: rawStringList(row['challengeConditionDes'])
              .map((line) => line.replaceAll(r'\n', '\n').trim())
              .join('\n'),
          facts: {
            if ({
              for (final task in rogueRows(row['challengeTasks']))
                rogueString(task, 'taskDes'),
            }.where((task) => task.isNotEmpty).join(' / ')
                case final goal when goal.isNotEmpty)
              'goal': goal,
          },
          rewards: _rewardsOf(row['rewards']),
        ),
    ]),
  ];
}

List<RogueReward> _rewardsOf(Object? rows) => [
      for (final row in rogueRows(rows))
        if ((rogueString(row, 'id'), rawInt(row, 'count'))
            case (final id, final count) when id.isNotEmpty && count > 0)
          RogueReward(
            id: id,
            count: count,
            type: switch (rogueString(row, 'type')) {
              '' => RogueReward.defaultType,
              final type => type,
            },
          ),
    ];
