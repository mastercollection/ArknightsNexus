import 'dart:convert';

import '../../../../domain/packs/rogue_events.dart';
import '../../../../raw_models/rogue_topic_table.dart';
import 'rogue_theme.dart';

/// The encounters of [theme].
///
/// The table has one flat map of scenes and one of choices. An encounter is
/// an opening scene `scene_<stem>_enter` with every other scene and choice
/// whose id starts with the same stem. What it repeats is listed once:
/// encounters that are the same word for word, and scenes and choices an
/// encounter has several copies of.
RogueEvents normalizeRogueEvents(RogueTheme theme) {
  final raw = theme.raw;
  final openings = <String, RawRogueScene>{
    for (final scene in raw.scenes)
      if (_openingPattern.firstMatch(scene.id) case final match?)
        match[1]!: scene,
  };
  final scenes = <String, List<RawRogueScene>>{};
  for (final scene in raw.scenes) {
    final stem = _stemOf(scene.id, 'scene_', openings);
    if (stem != null && scene.id != openings[stem]!.id) {
      (scenes[stem] ??= []).add(scene);
    }
  }
  final choices = <String, List<RawRogueChoice>>{};
  for (final choice in raw.choices) {
    final stem = _stemOf(choice.id, 'choice_', openings);
    if (stem != null) {
      (choices[stem] ??= []).add(choice);
    }
  }

  final seen = <String>{};
  final events = <RogueEvent>[];
  for (final MapEntry(key: stem, value: opening) in openings.entries) {
    final event = _event(
      theme,
      stem,
      opening,
      scenes[stem] ?? const [],
      choices[stem] ?? const [],
    );
    final isBlank = event.title.trim().isEmpty && event.text.trim().isEmpty;
    if (!isBlank && seen.add(jsonEncode(event.toJson()..remove('id')))) {
      events.add(event);
    }
  }
  return RogueEvents(events: events);
}

final _openingPattern = RegExp(r'^scene_(.+)_enter$');

/// The longest stem [id] continues; null for a scene or choice of no
/// encounter (`choice_leave`).
String? _stemOf(String id, String prefix, Map<String, Object?> stems) {
  if (!id.startsWith(prefix)) {
    return null;
  }
  var stem = id.substring(prefix.length);
  for (var end = stem.lastIndexOf('_'); end > 0; end = stem.lastIndexOf('_')) {
    stem = stem.substring(0, end);
    if (stems.containsKey(stem)) {
      return stem;
    }
  }
  return null;
}

RogueEvent _event(
  RogueTheme theme,
  String stem,
  RawRogueScene opening,
  List<RawRogueScene> rawScenes,
  List<RawRogueChoice> rawChoices,
) {
  final scenes = <RogueScene>[];
  final byContent = <(String, String), int>{};
  final indexes = <String, int>{};
  for (final raw in rawScenes) {
    if (raw.description.trim().isEmpty) {
      continue;
    }
    final title = raw.title == opening.title ? '' : raw.title;
    indexes[raw.id] = byContent.putIfAbsent((title, raw.description), () {
      scenes.add(RogueScene(text: raw.description, title: title));
      return scenes.length - 1;
    });
  }

  final next = <(String, String, String, String?), List<int>>{};
  for (final raw in rawChoices) {
    if (raw.title.trim().isEmpty) {
      continue;
    }
    final targets = next[(
      raw.title,
      raw.description,
      raw.lock,
      theme.relicOf(raw.itemId),
    )] ??= [];
    final target = indexes[raw.nextSceneId];
    if (target != null && !targets.contains(target)) {
      targets.add(target);
    }
  }

  return RogueEvent(
    id: stem,
    title: opening.title,
    text: opening.description,
    kind: _kindOf(theme, stem, opening.id),
    choices: [
      for (final MapEntry(key: (title, effect, lock, itemRelic), value: targets)
          in next.entries)
        RogueChoice(
          title: title,
          effect: effect,
          lock: lock,
          next: targets,
          // The table leaves the item out of many choices that name one, and
          // has a place for one only.
          relicIds: {
            if (itemRelic != null) itemRelic,
            ...theme.relicsNamedIn(effect),
          }.toList(),
        ),
    ],
    scenes: scenes,
  );
}

/// The node type of an encounter. The table names it only for the scenes its
/// run summary mentions; the rest is read from the id.
String _kindOf(RogueTheme theme, String stem, String openingId) {
  final family =
      _kindByFamily[_familyPattern.firstMatch(stem)?.group(1)?.toLowerCase()];
  return theme.nodeTypeIds[theme.raw.sceneKinds[openingId]] ??
      theme.nodeTypeIds[family] ??
      '';
}

/// The word an id has after its theme: `res` of `ro4_res1`, nothing in
/// `ro2_4`.
final _familyPattern = RegExp(r'^(?:ro\d+_)?([a-z]*)', caseSensitive: false);

/// Our own reading of the ids, not game data: the words that are the name of
/// a node type (or whose choices carry its badge, as `scout`), and those the
/// run summary files under one in at least one theme (the `INCIDENT` ones).
/// Any other word stays without a type.
const _kindByFamily = {
  'rest': 'REST',
  'treasure': 'TREASURE',
  'ent': 'ENTERTAINMENT',
  'wish': 'WISH',
  'sacrifice': 'SACRIFICE',
  'expedition': 'EXPEDITION',
  'scout': 'EXPEDITION',
  'teleport': 'PORTAL',
  'portal': 'PORTAL',
  'nportal': 'PORTAL',
  'eportal': 'PORTAL',
  'story': 'STORY',
  'sala': 'DUEL',
  'evacuate': 'EVACUATE',
  'final': 'FINAL',
  '': 'INCIDENT',
  'bat': 'INCIDENT',
  'double': 'INCIDENT',
  'height': 'INCIDENT',
  'hidden': 'INCIDENT',
  'normal': 'INCIDENT',
  'pick': 'INCIDENT',
  'rec': 'INCIDENT',
  'relic': 'INCIDENT',
  'res': 'INCIDENT',
  'side': 'INCIDENT',
  'spring': 'INCIDENT',
};
