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

  /// The encounters without what the region has not released.
  RogueEvents released() => RogueEvents(
        events: [
          for (final event in events)
            if (event.unreleasedSource == null) event.released(),
        ],
      );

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
    this.image = '',
    this.unreleasedSource,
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

  /// Everything after the opening scene. Scenes of a region that is ahead
  /// come after the region's own, which no choice of its own leads to.
  final List<RogueScene> scenes;

  /// The picture behind it (`CachedImageKind.storyImage`); every scene of an
  /// encounter has the same. Empty when it has none.
  final String image;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  /// The indexes of the scenes no choice names: the game picks them itself.
  List<int> get unlinkedScenes {
    final linked = {for (final choice in choices) ...choice.next};
    return [
      for (var i = 0; i < scenes.length; i++)
        if (!linked.contains(i)) i,
    ];
  }

  /// The encounter without the choices and scenes the region has not
  /// released.
  RogueEvent released() {
    if (choices.every((choice) => choice.unreleasedSource == null) &&
        scenes.every((scene) => scene.unreleasedSource == null)) {
      return this;
    }
    return RogueEvent(
      id: id,
      title: title,
      text: text,
      kind: kind,
      image: image,
      choices: [
        for (final choice in choices)
          if (choice.unreleasedSource == null) choice,
      ],
      scenes: [
        for (final scene in scenes)
          if (scene.unreleasedSource == null) scene,
      ],
      unreleasedSource: unreleasedSource,
    );
  }

  RogueEvent from(String source) => RogueEvent(
        id: id,
        title: title,
        text: text,
        kind: kind,
        image: image,
        choices: choices,
        scenes: scenes,
        unreleasedSource: source,
      );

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
        image: json['image'] as String? ?? '',
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'text': text,
        if (kind.isNotEmpty) 'kind': kind,
        'choices': [for (final choice in choices) choice.toJson()],
        if (scenes.isNotEmpty)
          'scenes': [for (final scene in scenes) scene.toJson()],
        if (image.isNotEmpty) 'image': image,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

final class RogueChoice {
  const RogueChoice({
    required this.title,
    this.effect = '',
    this.lock = '',
    this.next = const [],
    this.relicIds = const [],
    this.unreleasedSource,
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

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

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
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'title': title,
        if (effect.isNotEmpty) 'effect': effect,
        if (lock.isNotEmpty) 'lock': lock,
        if (next.isNotEmpty) 'next': next,
        if (relicIds.isNotEmpty) 'relics': relicIds,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}

final class RogueScene {
  const RogueScene({
    required this.text,
    this.title = '',
    this.unreleasedSource,
  });

  /// Empty when it is the event's.
  final String title;
  final String text;

  /// The region its text is from while the pack's own region has not released
  /// it; null for everything else.
  final String? unreleasedSource;

  factory RogueScene.fromJson(Map<String, Object?> json) => RogueScene(
        text: json['text'] as String? ?? '',
        title: json['title'] as String? ?? '',
        unreleasedSource: json['from'] as String?,
      );

  Map<String, Object?> toJson() => {
        'text': text,
        if (title.isNotEmpty) 'title': title,
        if (unreleasedSource != null) 'from': unreleasedSource,
      };
}
