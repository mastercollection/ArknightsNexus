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
///
/// [ahead] are the same theme in the regions that released more of it. What
/// only they have is added with its source: whole encounters after the
/// region's own, and new scenes and choices at the end of an encounter.
RogueEvents normalizeRogueEvents(
  RogueTheme theme, {
  List<RogueAheadTheme> ahead = const [],
}) {
  final own = _EventParts(theme);
  final sources = [
    for (final (:source, :theme) in ahead) (source, _EventParts(theme)),
  ];
  final seen = <String>{};
  final events = <RogueEvent>[];
  for (final stem in own.openings.keys) {
    final builder = _EventBuilder(own, stem);
    final isBlank = builder.title.trim().isEmpty && builder.text.trim().isEmpty;
    if (isBlank || !seen.add(builder.content)) {
      continue;
    }
    final known = [own];
    for (final (source, parts) in sources) {
      builder.addAhead(source, parts, known: known);
      known.add(parts);
    }
    events.add(builder.build());
  }

  final known = {...own.openings.keys};
  for (final (index, (source, parts)) in sources.indexed) {
    for (final event in normalizeRogueEvents(ahead[index].theme).events) {
      if (!known.contains(event.id)) {
        events.add(event.from(source));
      }
    }
    known.addAll(parts.openings.keys);
  }
  return RogueEvents(events: events);
}

/// The scenes and choices of a theme by encounter.
final class _EventParts {
  _EventParts(this.theme)
      : openings = {
          for (final scene in theme.raw.scenes)
            if (_openingPattern.firstMatch(scene.id) case final match?)
              match[1]!: scene,
        } {
    for (final scene in theme.raw.scenes) {
      final stem = _stemOf(scene.id, 'scene_', openings);
      if (stem != null && scene.id != openings[stem]!.id) {
        (scenes[stem] ??= []).add(scene);
        ids.add(scene.id);
      }
    }
    for (final choice in theme.raw.choices) {
      final stem = _stemOf(choice.id, 'choice_', openings);
      if (stem != null) {
        (choices[stem] ??= []).add(choice);
        ids.add(choice.id);
      }
    }
  }

  final RogueTheme theme;

  /// By stem, as the next two.
  final Map<String, RawRogueScene> openings;
  final scenes = <String, List<RawRogueScene>>{};
  final choices = <String, List<RawRogueChoice>>{};

  /// Of every scene and choice above.
  final ids = <String>{};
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

typedef _ChoiceContent = (String, String, String, String?);

/// Puts one encounter together.
final class _EventBuilder {
  _EventBuilder(this._own, this._stem) : _opening = _own.openings[_stem]! {
    final byContent = <(String, String), int>{};
    for (final raw in _own.scenes[_stem] ?? const <RawRogueScene>[]) {
      _addScene(raw, _opening, byContent);
    }
    _choices.addAll(
      _choicesOf(_own, _own.choices[_stem] ?? const [], source: null),
    );
  }

  final _EventParts _own;
  final String _stem;
  final RawRogueScene _opening;
  final _scenes = <RogueScene>[];
  final _choices = <RogueChoice>[];

  /// The place of a scene in [_scenes] by its id in the table.
  final _indexes = <String, int>{};

  String get title => _opening.title;
  String get text => _opening.description;

  /// Equal for encounters that are the same word for word.
  String get content => jsonEncode(build().toJson()..remove('id'));

  RogueEvent build() => RogueEvent(
        id: _stem,
        title: title,
        text: text,
        kind: _kindOf(_own.theme, _stem, _opening.id),
        image: rogueSceneImage(_opening.background),
        choices: [..._choices],
        scenes: [..._scenes],
      );

  /// Adds the scenes and choices of [parts] that none of [known] has.
  void addAhead(
    String source,
    _EventParts parts, {
    required List<_EventParts> known,
  }) {
    final opening = parts.openings[_stem];
    if (opening == null) {
      return;
    }
    bool isKnown(String id) => known.any((parts) => parts.ids.contains(id));

    // Compared in the text of [source]: a new copy of a scene or choice the
    // region has is nothing new.
    final scenes = parts.scenes[_stem] ?? const <RawRogueScene>[];
    final byContent = <(String, String), int>{
      for (final raw in scenes)
        if (_indexes[raw.id] case final index?)
          _sceneContent(raw, opening): index,
    };
    for (final raw in scenes) {
      if (!isKnown(raw.id)) {
        _addScene(raw, opening, byContent, source: source);
      }
    }

    final choices = parts.choices[_stem] ?? const <RawRogueChoice>[];
    final knownContents = {
      for (final raw in choices)
        if (isKnown(raw.id)) _choiceContent(parts.theme, raw),
    };
    _choices.addAll(
      _choicesOf(
        parts,
        [
          for (final raw in choices)
            if (!isKnown(raw.id) &&
                !knownContents.contains(_choiceContent(parts.theme, raw)))
              raw,
        ],
        source: source,
      ),
    );
  }

  static (String, String) _sceneContent(
    RawRogueScene raw,
    RawRogueScene opening,
  ) =>
      (raw.title == opening.title ? '' : raw.title, raw.description);

  void _addScene(
    RawRogueScene raw,
    RawRogueScene opening,
    Map<(String, String), int> byContent, {
    String? source,
  }) {
    if (raw.description.trim().isEmpty) {
      return;
    }
    final content = _sceneContent(raw, opening);
    _indexes[raw.id] = byContent.putIfAbsent(content, () {
      final (title, text) = content;
      _scenes.add(
        RogueScene(text: text, title: title, unreleasedSource: source),
      );
      return _scenes.length - 1;
    });
  }

  static _ChoiceContent _choiceContent(RogueTheme theme, RawRogueChoice raw) =>
      (raw.title, raw.description, raw.lock, theme.relicOf(raw.itemId));

  List<RogueChoice> _choicesOf(
    _EventParts parts,
    List<RawRogueChoice> rawChoices, {
    required String? source,
  }) {
    final next = <_ChoiceContent, List<int>>{};
    for (final raw in rawChoices) {
      if (raw.title.trim().isEmpty) {
        continue;
      }
      final targets = next[_choiceContent(parts.theme, raw)] ??= [];
      final target = _indexes[raw.nextSceneId];
      if (target != null && !targets.contains(target)) {
        targets.add(target);
      }
    }
    return [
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
            ...parts.theme.relicsNamedIn(effect),
          }.toList(),
          unreleasedSource: source,
        ),
    ];
  }
}

/// A scene's `background` as the story art names it: one id of theme 4 keeps
/// its file extension.
String rogueSceneImage(String background) => background.endsWith('.png')
    ? background.substring(0, background.length - '.png'.length)
    : background;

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
