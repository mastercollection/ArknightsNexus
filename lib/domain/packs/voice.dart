import 'archive.dart';

/// What makes a set of voice lines its own.
enum VoiceSetKind {
  /// The operator's own lines.
  standard,

  /// The lines of another form of the operator (Amiya).
  form,

  /// The lines some art or outfits come with.
  outfit,

  /// The lines of a dialect or another language of the operator's homeland.
  language,

  /// The lines the game has no title for, and any set the tables do not
  /// explain.
  other;

  static VoiceSetKind parse(Object? name) {
    for (final kind in values) {
      if (kind.name == name) {
        return kind;
      }
    }
    return other;
  }
}

/// Who speaks one language of a voice set.
final class VoiceActor {
  const VoiceActor({required this.language, required this.names});

  /// Key of [OperatorVoiceShard.languages].
  final String language;
  final List<String> names;

  factory VoiceActor.fromJson(Object? json) {
    final list = json! as List;
    return VoiceActor(
      language: list[0] as String,
      names: [for (final name in list.skip(1)) name as String],
    );
  }

  List<Object?> toJson() => [language, ...names];

  bool sameAs(VoiceActor other) =>
      language == other.language && names.join('|') == other.names.join('|');
}

/// One voice line.
final class VoiceLine {
  const VoiceLine({
    required this.title,
    required this.text,
    this.unlock = OperatorTextUnlock.direct,
  });

  /// When it is said, in the game's words ("Talk 1", "Deployed 2"); empty
  /// where the game does not say.
  final String title;

  /// With the game's `{@nickname}` where it says the player's name.
  final String text;
  final OperatorTextUnlock unlock;

  bool sameAs(VoiceLine other) =>
      title == other.title && text == other.text && unlock == other.unlock;
}

/// Lines that belong together, and who speaks them.
final class VoiceSet {
  const VoiceSet({
    required this.key,
    required this.kind,
    this.outfits = const [],
    this.eliteArt = false,
    this.formId,
    this.actors = const [],
    this.sameLines = false,
    this.lines = const [],
  });

  /// The game's id of the set, with `_EX` after it for the untitled lines.
  final String key;
  final VoiceSetKind kind;

  /// Names of the outfits that come with the set.
  final List<String> outfits;

  /// The operator's Elite 2 art comes with the set.
  final bool eliteArt;

  /// The form that speaks: a key of [OperatorVoices.forms].
  final String? formId;
  final List<VoiceActor> actors;

  /// The words are those of the operator's standard set, only spoken another
  /// way; [lines] is then empty.
  final bool sameLines;

  /// In the game's order.
  final List<VoiceLine> lines;
}

/// The voice of one operator.
final class OperatorVoices {
  const OperatorVoices({
    this.unreleasedSource,
    this.sets = const [],
    this.forms = const {},
  });

  /// See `OperatorArchive.unreleasedSource`.
  final String? unreleasedSource;

  /// The standard set first.
  final List<VoiceSet> sets;

  /// See `OperatorArchive.forms`.
  final Map<String, String> forms;
}

/// One file of the `voice` pack: the operators `operatorPackShardOf` puts in
/// it, by id.
final class OperatorVoiceShard {
  const OperatorVoiceShard({
    this.languages = const {},
    this.operators = const {},
  });

  /// Names of the voice languages by id, in the game's order.
  final Map<String, String> languages;
  final Map<String, OperatorVoices> operators;

  factory OperatorVoiceShard.fromJson(Map<String, Object?> json) {
    final titles = [
      for (final title in json['titles']! as List) title as String,
    ];
    return OperatorVoiceShard(
      languages: _strings(json['languages']),
      operators: {
        for (final MapEntry(:key, :value)
            in (json['operators']! as Map).entries)
          key as String: _voicesFromJson(value as Map, titles),
      },
    );
  }

  /// The same forty titles head the lines of every operator, so a line names
  /// its title by its place in `titles`.
  Map<String, Object?> toJson() {
    final titles = <String, int>{};
    int titleIndex(String title) =>
        titles.putIfAbsent(title, () => titles.length);
    final encoded = {
      for (final MapEntry(:key, :value) in operators.entries)
        key: _voicesToJson(value, titleIndex),
    };
    return {
      'languages': languages,
      'titles': [...titles.keys],
      'operators': encoded,
    };
  }
}

Map<String, Object?> _voicesToJson(
  OperatorVoices voices,
  int Function(String title) titleIndex,
) {
  return {
    if (voices.unreleasedSource != null) 'source': voices.unreleasedSource,
    if (voices.forms.isNotEmpty) 'forms': voices.forms,
    'sets': [
      for (final set in voices.sets)
        {
          'key': set.key,
          'kind': set.kind.name,
          if (set.outfits.isNotEmpty) 'outfits': set.outfits,
          if (set.eliteArt) 'eliteArt': true,
          if (set.formId != null) 'form': set.formId,
          'actors': [for (final actor in set.actors) actor.toJson()],
          if (set.sameLines)
            'same': true
          else
            'lines': [
              for (final line in set.lines)
                [
                  titleIndex(line.title),
                  line.text,
                  if (line.unlock.toCode() case final code?) code,
                ],
            ],
        },
    ],
  };
}

OperatorVoices _voicesFromJson(
  Map<Object?, Object?> json,
  List<String> titles,
) {
  VoiceLine line(Object? value) {
    final list = value! as List;
    return VoiceLine(
      title: titles[list[0] as int],
      text: list[1] as String,
      unlock: OperatorTextUnlock.fromCode(list.length > 2 ? list[2] : null),
    );
  }

  VoiceSet set(Map<Object?, Object?> value) {
    return VoiceSet(
      key: value['key']! as String,
      kind: VoiceSetKind.parse(value['kind']),
      outfits: [
        for (final name in value['outfits'] as List? ?? const [])
          name as String,
      ],
      eliteArt: value['eliteArt'] == true,
      formId: value['form'] as String?,
      actors: [
        for (final actor in value['actors'] as List? ?? const [])
          VoiceActor.fromJson(actor),
      ],
      sameLines: value['same'] == true,
      lines: [
        for (final entry in value['lines'] as List? ?? const []) line(entry),
      ],
    );
  }

  return OperatorVoices(
    unreleasedSource: json['source'] as String?,
    forms: _strings(json['forms']),
    sets: [for (final value in json['sets']! as List) set(value as Map)],
  );
}

Map<String, String> _strings(Object? json) => {
      for (final MapEntry(:key, :value) in (json as Map? ?? const {}).entries)
        key as String: value as String,
    };
