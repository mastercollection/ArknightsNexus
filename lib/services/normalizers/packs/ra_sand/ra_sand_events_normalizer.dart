import '../../../../domain/packs/ra_sand.dart';
import '../../../../raw_models/ra_sand_table.dart';

/// Weather, seasons and encounters.
RaSandEvents normalizeRaSandEvents(RawSandTable table) {
  final season = table.season!;
  final constants = season.row('gameConst');
  final spans = constants.numbers('seasonDurationLoop');
  return RaSandEvents(
    encounters: _encounters(season),
    weathers: [
      for (final row in season.rows('weatherData'))
        RaSandWeather(
          id: row.text('weatherId'),
          name: row.text('name'),
          typeId: row.text('weatherType'),
          typeName: row.text('weatherTypeName'),
          level: row.number('weatherLevel'),
          effect: row.text('functionDesc'),
          text: row.text('description'),
          inBattle: season.effectText(row.text('buffId')),
        ),
    ],
    seasons: [
      for (final row in season.rows('seasonData'))
        RaSandSeason(
          id: row.text('seasonType'),
          name: row.text('name'),
          effect: row.text('functionDesc'),
          text: row.text('description'),
          color: int.tryParse(row.text('color'), radix: 16),
        ),
    ],
    firstSeasonDays: constants.number('firstSeasonDuration'),
    cycle: [
      for (final (index, id)
          in constants.strings('seasonTransitionLoop').indexed)
        if (index < spans.length)
          RaSandSeasonSpan(seasonId: id, days: spans[index]),
    ],
    effects: [
      for (final row in season.rows('eventEffectData'))
        RaSandLastingEffect(
          text: row.text('desc'),
          days: row.number('duration'),
          inBattle: season.effectText(row.text('buffId')),
        ),
    ],
  );
}

List<RaSandEncounter> _encounters(RawSandRow season) {
  final scenes = season.rowsById('eventSceneData');
  final choices = season.rowsById('eventChoiceData');
  final dispatches = season.rowsById('expeditionData');

  RaSandScene scene(String id) => RaSandScene(
        id: id,
        title: scenes[id]!.text('title'),
        text: scenes[id]!.text('desc'),
        choices: [
          for (final choiceId in scenes[id]!.strings('choiceIds'))
            if (choices[choiceId] case final choice?)
              _choice(choiceId, choice, scenes, dispatches),
        ],
      );

  return [
    for (final row in season.rows('eventData'))
      if (scenes.containsKey(row.text('enterSceneId')))
        RaSandEncounter(
          id: row.text('eventId'),
          kind: switch (row.text('type')) {
            'MISSION' => RaSandEncounterKind.mission,
            'QUEST_EVENT' => RaSandEncounterKind.questEvent,
            'QUEST_MISSION' => RaSandEncounterKind.questMission,
            _ => RaSandEncounterKind.event,
          },
          typeName: row.text('iconName'),
          scenes: [
            for (final id in _scenesOf(row.text('enterSceneId'), scenes))
              scene(id),
          ],
        ),
  ];
}

/// The scenes of the encounter that opens with [enterId]. Only that one is
/// in the encounter's row; the others share its id up to the last part
/// (`scene_gate1_enter`, `scene_gate1_1`).
List<String> _scenesOf(String enterId, Map<String, RawSandRow> scenes) {
  final end = enterId.lastIndexOf('_');
  final prefix = end < 0 ? enterId : enterId.substring(0, end + 1);
  return [
    enterId,
    for (final id in scenes.keys)
      if (id != enterId &&
          id.startsWith(prefix) &&
          int.tryParse(id.substring(prefix.length)) != null)
        id,
  ];
}

RaSandChoice _choice(
  String id,
  RawSandRow row,
  Map<String, RawSandRow> scenes,
  Map<String, RawSandRow> dispatches,
) {
  final dispatch = dispatches[row.text('expeditionId')];
  // `choice_gate1_1` leads to `scene_gate1_1`: the table has no link.
  final next = id.replaceFirst('choice_', 'scene_');
  return RaSandChoice(
    id: id,
    title: row.text('title'),
    text: row.text('desc'),
    cost: row.number('costAction'),
    leaves: row.text('type') == 'LEAVE',
    nextScene: scenes.containsKey(next) ? next : '',
    dispatch: dispatch == null
        ? null
        : RaSandDispatch(
            text: dispatch.text('desc'),
            effect: dispatch.text('effectDesc'),
            operators: dispatch.number('charCnt'),
            elite: dispatch.number('minEliteRank'),
            days: dispatch.number('duration'),
            drinks: dispatch.number('costDrink'),
            cost: dispatch.number('costAction'),
            professions: _professions(dispatch.strings('professions')),
          ),
  );
}

/// All eight professions are no condition.
List<String> _professions(List<String> ids) =>
    ids.toSet().length >= 8 ? const [] : ids;
