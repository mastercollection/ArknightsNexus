import '../../domain/stage.dart';
import '../../i18n/nexus_i18n.dart';

/// The stage list's top-level groups, from the zone type.
enum StageCategory {
  main('stages.category.main'),
  event('stages.category.event'),
  other('stages.category.other');

  const StageCategory(this.labelKey);

  final String labelKey;

  static StageCategory of(StageSummary stage) {
    switch (stage.zoneType) {
      case 'MAINLINE' || 'MAINLINE_ACTIVITY' || 'MAINLINE_RETRO':
        return main;
      case 'ACTIVITY' || 'SIDESTORY' || 'BRANCHLINE':
        return event;
      case null:
        return stage.stageType == 'MAIN' || stage.stageType == 'SUB'
            ? main
            : stage.stageType == 'ACTIVITY'
                ? event
                : other;
      default:
        return other;
    }
  }
}

/// The variants of one operation the list switches between.
enum StageDifficulty {
  normal('stages.difficulty.normal'),
  tough('stages.difficulty.tough'),
  challenge('stages.difficulty.challenge'),

  /// The six-star stages of the later mainline episodes.
  sixStar('stages.difficulty.sixStar'),

  /// The Emergency Supply floor of a Stationary Security Service floor
  /// (the stage whose id ends in `_ex`).
  emergency('stages.difficulty.emergency');

  const StageDifficulty(this.labelKey);

  final String labelKey;

  /// Null for the stages the list leaves out: Story Mode (`EASY`, which the
  /// upstream repository has no levels for).
  static StageDifficulty? of(StageSummary stage) {
    if (stage.diffGroup == 'EASY') {
      return null;
    }
    if (stage.difficulty == 'SIX_STAR') {
      return sixStar;
    }
    if (stage.stageType == 'CLIMB_TOWER' && stage.stageId.endsWith('_ex')) {
      return emergency;
    }
    if (stage.isChallengeMode) {
      return challenge;
    }
    return stage.diffGroup == 'TOUGH' ? tough : normal;
  }
}

/// The stages of one zone, in stage table order.
class StageZone {
  const StageZone({
    required this.zoneId,
    required this.name,
    required this.category,
    required this.stages,
  });

  final String zoneId;
  final String name;
  final StageCategory category;
  final List<StageSummary> stages;

  Set<StageDifficulty> get difficulties => {
        for (final stage in stages) StageDifficulty.of(stage)!,
      };

  List<StageSummary> stagesOf(StageDifficulty difficulty) => [
        for (final stage in stages)
          if (StageDifficulty.of(stage) == difficulty) stage,
      ];
}

/// [stages] grouped by zone: main story zones by episode, events newest
/// first, the rest in table order.
List<StageZone> stageZones(List<StageSummary> stages) {
  final byZone = <String, List<StageSummary>>{};
  for (final stage in stages) {
    if (StageDifficulty.of(stage) == null) {
      continue;
    }
    (byZone[stage.zoneId] ??= []).add(stage);
  }
  final zones = [
    for (final MapEntry(key: zoneId, value: zoneStages) in byZone.entries)
      StageZone(
        zoneId: zoneId,
        name: _zoneName(zoneStages.first),
        category: StageCategory.of(zoneStages.first),
        stages: zoneStages,
      ),
  ];
  final main = [
    for (final zone in zones)
      if (zone.category == StageCategory.main) zone,
  ]..sort((a, b) => _episode(a.zoneId).compareTo(_episode(b.zoneId)));
  return [
    ...main,
    for (final zone in zones.reversed)
      if (zone.category == StageCategory.event) zone,
    for (final zone in zones)
      if (zone.category == StageCategory.other) zone,
  ];
}

/// The zone's name, or its id for a zone the tables name elsewhere (the
/// towers of the Stationary Security Service have an empty name).
String _zoneName(StageSummary stage) {
  final name = stage.zoneName;
  return name == null || name.trim().isEmpty ? stage.zoneId : name;
}

final _episodePattern = RegExp(r'_(\d+)$');

/// `main_14` → 14; zones without a number after the numbered ones.
int _episode(String zoneId) {
  final match = _episodePattern.firstMatch(zoneId);
  return match == null ? 1 << 20 : int.parse(match.group(1)!);
}

/// The same operation at its difficulties (same zone and code), [stage]
/// among them, one stage per difficulty. Stages that share a code at the
/// same difficulty (the rounds of a boss rush, the maps of a campaign) are
/// other operations, not variants.
List<StageSummary> stageVariants(
  StageSummary stage,
  List<StageSummary> stages,
) {
  final own = StageDifficulty.of(stage);
  if (own == null) {
    return const [];
  }
  final byDifficulty = <StageDifficulty, StageSummary>{own: stage};
  for (final other in stages) {
    final difficulty = StageDifficulty.of(other);
    if (difficulty != null &&
        other.zoneId == stage.zoneId &&
        other.code == stage.code) {
      byDifficulty.putIfAbsent(difficulty, () => other);
    }
  }
  return [
    for (final difficulty in StageDifficulty.values)
      if (byDifficulty[difficulty] case final variant?) variant,
  ];
}

/// `m:ss`.
String formatStageTime(double seconds) {
  final whole = seconds.floor().clamp(0, 1 << 30);
  final minutes = whole ~/ 60;
  final rest = whole % 60;
  return '$minutes:${rest.toString().padLeft(2, '0')}';
}

/// Lanes numbered top to bottom, then left to right by where they start,
/// the way a player reads the map.
List<int> laneOrder(List<StageLane> lanes) {
  return [for (var i = 0; i < lanes.length; i++) i]..sort((a, b) {
      final la = lanes[a].start;
      final lb = lanes[b].start;
      if (la.row != lb.row) {
        return lb.row.compareTo(la.row);
      }
      if (la.col != lb.col) {
        return la.col.compareTo(lb.col);
      }
      return a.compareTo(b);
    });
}

String laneLabel(NexusI18n i18n, StageLane lane, int number) {
  final parts = [
    i18n.t('stages.lane', {'n': number}),
  ];
  if (lane.motionMode == 'FLY') {
    parts.add(i18n.t('stages.lane.fly'));
  }
  if (!lane.fromGate) {
    parts.add(i18n.t('stages.lane.midMap'));
  }
  return parts.join(' · ');
}

final _markupPattern = RegExp(r'<@[^>]*>|</>|<\$[^>]*>');

/// A stage briefing without the game's `<@...>` style markup.
String plainStageText(String text) => text.replaceAll(_markupPattern, '');

/// A stretch of a game text in one style.
class StageTextRun {
  const StageTextRun(this.text, {this.style, this.color});

  final String text;

  /// The game's style name (`lv.item`, `lv.fs`, ...) without the `@`; null
  /// outside a styled stretch.
  final String? style;

  /// `0xAARRGGBB` of a `<color=#...>` stretch; null outside one.
  final int? color;

  @override
  bool operator ==(Object other) =>
      other is StageTextRun &&
      other.text == text &&
      other.style == style &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, style, color);

  @override
  String toString() =>
      'StageTextRun($text, $style, ${color?.toRadixString(16)})';
}

final _runPattern = RegExp(
  r'<@([^>]*)>|</>|<color=#([0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?)>|</color>'
  r'|<\$[^>]*>',
);

/// A stage briefing, a condition or a tile text split at the game's markup:
/// `<@style>…</>` and `<color=#RRGGBB>…</color>` (also `#RRGGBBAA`). Other
/// angle brackets are the game's own (`<Originium Altar>`) and stay; the
/// two-character `\n` some tables write becomes a line break.
List<StageTextRun> stageTextRuns(String text) {
  final source = text.replaceAll(r'\n', '\n');
  final runs = <StageTextRun>[];
  final styles = <String>[];
  final colors = <int>[];
  void add(String part) {
    if (part.isEmpty) {
      return;
    }
    final style = styles.isEmpty ? null : styles.last;
    final color = colors.isEmpty ? null : colors.last;
    if (runs.isNotEmpty &&
        runs.last.style == style &&
        runs.last.color == color) {
      runs.last =
          StageTextRun(runs.last.text + part, style: style, color: color);
    } else {
      runs.add(StageTextRun(part, style: style, color: color));
    }
  }

  var at = 0;
  for (final match in _runPattern.allMatches(source)) {
    add(source.substring(at, match.start));
    at = match.end;
    final tag = match.group(0)!;
    if (match.group(1) case final style?) {
      styles.add(style);
    } else if (match.group(2) case final hex?) {
      colors.add(_argb(hex));
    } else if (tag == '</>') {
      if (styles.isNotEmpty) {
        styles.removeLast();
      }
    } else if (tag == '</color>') {
      if (colors.isNotEmpty) {
        colors.removeLast();
      }
    }
  }
  add(source.substring(at));
  return runs;
}

/// `RRGGBB` or `RRGGBBAA` as `0xAARRGGBB`.
int _argb(String hex) {
  final rgb = int.parse(hex.substring(0, 6), radix: 16);
  final alpha = hex.length == 8 ? int.parse(hex.substring(6), radix: 16) : 0xFF;
  return alpha << 24 | rgb;
}
