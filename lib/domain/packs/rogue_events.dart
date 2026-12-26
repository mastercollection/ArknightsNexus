/// The encounters of one Integrated Strategies theme, in the table's order.
final class RogueEvents {
  const RogueEvents({required this.events});

  final List<RogueEvent> events;

  RogueEvent? event(String eventId) {
    for (final event in events) {
      if (event.id == eventId) {
        return event;
      }
    }
    return null;
  }

  factory RogueEvents.fromJson(Map<String, Object?> json) => RogueEvents(
        events: [
          for (final event in json['events']! as List)
            RogueEvent.fromJson((event as Map).cast()),
        ],
      );

  Map<String, Object?> toJson() => {
        'events': [for (final event in events) event.toJson()],
      };
}

/// An encounter: its opening, the choices that can come up in it, and the
/// scenes the choices lead to.
final class RogueEvent {
  const RogueEvent({
    required this.id,
    required this.title,
    required this.text,
    required this.choices,
    this.kind = '',
    this.scenes = const [],
  });

  /// The part its scenes and choices share in their ids (`ro4_res1`).
  final String id;
  final String title;

  /// The opening scene.
  final String text;

  /// The node type it belongs to (`RogueNodeType.id`), read from its id;
  /// empty when the id does not tell.
  final String kind;

  /// In the table's order. The table does not say in which scene a choice
  /// is offered.
  final List<RogueChoice> choices;

  /// Everything after the opening scene.
  final List<RogueScene> scenes;

  /// The indexes of the scenes no choice names: the game picks them itself.
  List<int> get unlinkedScenes {
    final linked = {for (final choice in choices) ...choice.next};
    return [
      for (var i = 0; i < scenes.length; i++)
        if (!linked.contains(i)) i,
    ];
  }

  factory RogueEvent.fromJson(Map<String, Object?> json) => RogueEvent(
        id: json['id']! as String,
        title: json['title']! as String,
        text: json['text'] as String? ?? '',
        kind: json['kind'] as String? ?? '',
        choices: [
          for (final choice in json['choices']! as List)
            RogueChoice.fromJson((choice as Map).cast()),
        ],
        scenes: [
          for (final scene in json['scenes'] as List? ?? const [])
            RogueScene.fromJson((scene as Map).cast()),
        ],
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        if (kind.isNotEmpty) 'kind': kind,
        'choices': [for (final choice in choices) choice.toJson()],
        if (scenes.isNotEmpty)
          'scenes': [for (final scene in scenes) scene.toJson()],
      };
}

final class RogueChoice {
  const RogueChoice({
    required this.title,
    this.effect = '',
    this.lock = '',
    this.next = const [],
    this.relicIds = const [],
  });

  final String title;

  /// What it costs and gives.
  final String effect;

  /// Why it cannot be taken, when it is locked.
  final String lock;

  /// Indexes in [RogueEvent.scenes]. More than one when copies of the choice
  /// lead to different scenes.
  final List<int> next;

  /// The collectibles it names (`RogueRelic.id`): what it gives, asks for or
  /// takes away.
  final List<String> relicIds;

  factory RogueChoice.fromJson(Map<String, Object?> json) => RogueChoice(
        title: json['title']! as String,
        effect: json['effect'] as String? ?? '',
        lock: json['lock'] as String? ?? '',
        next: [
          for (final index in json['next'] as List? ?? const [])
            (index as num).toInt(),
        ],
        relicIds: [
          for (final id in json['relics'] as List? ?? const []) id as String,
        ],
      );

  Map<String, Object?> toJson() => {
        'title': title,
        if (effect.isNotEmpty) 'effect': effect,
        if (lock.isNotEmpty) 'lock': lock,
        if (next.isNotEmpty) 'next': next,
        if (relicIds.isNotEmpty) 'relics': relicIds,
      };
}

final class RogueScene {
  const RogueScene({required this.text, this.title = ''});

  /// Empty when it is the event's.
  final String title;
  final String text;

  factory RogueScene.fromJson(Map<String, Object?> json) => RogueScene(
        text: json['text'] as String? ?? '',
        title: json['title'] as String? ?? '',
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (title.isNotEmpty) 'title': title,
      };
}
