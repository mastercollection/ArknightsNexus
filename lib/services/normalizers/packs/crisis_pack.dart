import '../../../core/errors/app_failure.dart';
import '../../../data_sources/region_code.dart';
import '../../../domain/packs/crisis.dart';
import '../../../domain/packs/pack_spec.dart';
import '../../../raw_models/crisis_recal_rune.dart';
import '../../../raw_models/medal_table.dart';
import '../../../raw_models/raw_helpers.dart';
import '../game_text.dart';
import '../operator_normalizer.dart' show humanizeProfession;
import '../stage_rune_applier.dart';

/// The seasons of the Holographic Combat Matrix; see [CrisisData].
const crisisPack = CrisisPackSpec();

const _crisisTable = 'crisis_v2_table.json';
const _medalTable = 'medal_table.json';
const _enemyHandbook = 'enemy_handbook_table.json';

final class CrisisPackSpec extends PackSpec<CrisisData> {
  const CrisisPackSpec();

  @override
  String get id => 'crisis';

  @override
  int get formatVersion => 1;

  @override
  List<String> get tables => const [_crisisTable, _medalTable, _enemyHandbook];

  /// Only CN has every season; EN, the other region ahead, has none either.
  @override
  List<RegionCode> sourceRegions(RegionCode region) =>
      region == RegionCode.cn ? const [] : const [RegionCode.cn];

  @override
  Map<String, CrisisData> normalize(PackInput input) {
    final own = _RegionTables(input.tables);
    final seasons = [
      for (final season in own.seasons) _season(season, texts: own),
    ];
    for (final MapEntry(key: region, value: tables) in input.sources.entries) {
      final source = _RegionTables(tables.tables);
      final known = {for (final season in seasons) season.id};
      for (final season in source.seasons) {
        if (!known.contains(season.id)) {
          seasons.add(
            _season(season, texts: source, own: own, source: region.value),
          );
        }
      }
    }
    if (seasons.isEmpty) {
      throw const ParseFailure(
        '$_crisisTable has no season under `recalRuneData`',
        source: _crisisTable,
      );
    }
    seasons.sort((a, b) => b.number.compareTo(a.number));
    return {'': CrisisData(seasons: seasons)};
  }

  @override
  Map<String, Object?> encode(CrisisData data) => data.toJson();

  @override
  CrisisData decode(Map<String, Object?> json) => CrisisData.fromJson(json);
}

/// What the pack reads from the tables of one region.
final class _RegionTables {
  _RegionTables(Map<String, Map<String, Object?>> tables)
      : seasons = RawRecalRuneData.fromTable(tables[_crisisTable] ?? const {})
            .seasons,
        medals = {
          for (final medal
              in RawMedalTable.fromJson(tables[_medalTable] ?? const {}).medals)
            medal.id: medal,
        },
        enemyNames = rawMapOf(
          tables[_enemyHandbook]?['enemyData'],
          (enemy) => rawString(enemy, 'name').trim(),
        );

  final List<RawRecalRuneSeason> seasons;
  final Map<String, RawMedal> medals;
  final Map<String, String> enemyNames;

  /// Enemy ids by name; several enemies may share one.
  late final Map<String, List<String>> enemyIds = () {
    final ids = <String, List<String>>{};
    for (final MapEntry(key: id, value: name) in enemyNames.entries) {
      (ids[name] ??= []).add(id);
    }
    return ids;
  }();

  late final Map<String, String> stageTitles = hologramStageTitles(
    medals.values,
  );
}

/// The names of the matrix stages by stage id, taken out of the medals that
/// ask for a score there: no other table of a region without the contracts
/// has them.
///
/// Every such sentence is the same but for the name and the score (`Score 8
/// in #Death of a Patriot`, `#愛国者の死で評価値8を獲得。`), and a name
/// begins with `#`. So the name is what stands between that sign and the end
/// the sentences of one score have in common. With a single sentence the end
/// cannot be told, and there is no name.
Map<String, String> hologramStageTitles(Iterable<RawMedal> medals) {
  final byScore = <String, Map<String, String>>{};
  for (final medal in medals) {
    if (medal.template != _scoreTemplate || medal.params.length < 3) {
      continue;
    }
    final text = gameText(medal.obtain).trim();
    final start = text.indexOf('#');
    if (start >= 0) {
      (byScore[medal.params[2]] ??= {})[medal.params[1]] =
          text.substring(start);
    }
  }
  final titles = <String, String>{};
  for (final sentences in byScore.values) {
    if (sentences.length < 2) {
      continue;
    }
    var end = sentences.values.first;
    for (final sentence in sentences.values.skip(1)) {
      while (!sentence.endsWith(end)) {
        end = end.substring(1);
      }
    }
    for (final MapEntry(key: stageId, value: sentence) in sentences.entries) {
      final title = sentence.substring(0, sentence.length - end.length).trim();
      if (title.length > 1) {
        titles.putIfAbsent(stageId, () => title);
      }
    }
  }
  return titles;
}

/// `unlockParam`: the season, the stage, the score.
const _scoreTemplate = 'RecalRuneStageScoreSome';

/// [season] with the texts of [texts], the region whose table it is from;
/// what the pack's own region [own] can say about a season of [source] is
/// in its language: the medals, the names of the stages and of the enemies.
HologramSeason _season(
  RawRecalRuneSeason season, {
  required _RegionTables texts,
  _RegionTables? own,
  String? source,
}) {
  final known = own != null && own.medals.containsKey(season.mainMedalId);
  final medalTable = known ? own : texts;
  final medals = <HologramMedal>[];
  void addMedal(String id, {String? stageId, int? score}) {
    final medal = medalTable.medals[id];
    if (medal != null) {
      medals.add(
        HologramMedal(
          id: medal.id,
          name: gameText(medal.name).trim(),
          obtain: gameText(medal.obtain).trim(),
          description: gameText(medal.description).trim(),
          stageId: stageId,
          score: score,
          needs: medal.preMedalIds,
        ),
      );
    }
  }

  addMedal(season.mainMedalId);
  for (final stage in season.stages) {
    addMedal(stage.juniorMedalId, stageId: stage.id, score: stage.juniorScore);
    addMedal(stage.seniorMedalId, stageId: stage.id, score: stage.seniorScore);
  }
  return HologramSeason(
    id: season.id,
    number: int.tryParse(season.code) ?? season.sortId,
    start: season.startTs,
    source: source,
    unreleased: source != null && !known,
    stages: [
      for (final stage in season.stages)
        _stage(
          stage,
          title: known ? own.stageTitles[stage.id] : null,
          texts: texts,
          own: own,
        ),
    ],
    medals: medals,
  );
}

HologramStage _stage(
  RawRecalRuneStage stage, {
  required String? title,
  required _RegionTables texts,
  _RegionTables? own,
}) {
  final runes = [...stage.runes]..sort((a, b) => a.sortId.compareTo(b.sortId));
  // Which of several enemies of one name a text means: one its stage names.
  final mentioned = {
    for (final rune in runes)
      for (final effect in rune.effects)
        for (final entry in effect.blackboard) ..._ids(entry.valueStr),
  };
  String text(String raw) {
    final clean = gameText(raw).trim();
    return own == null
        ? clean
        : clean.replaceAllMapped(_bracketed, (match) {
            final ids = texts.enemyIds[match[1]] ?? const [];
            final id =
                ids.where(mentioned.contains).firstOrNull ?? ids.firstOrNull;
            final name = own.enemyNames[id];
            return name == null || name.isEmpty ? match[0]! : '<$name>';
          });
  }

  return HologramStage(
    id: stage.id,
    levelId: stage.levelId,
    code: stage.code,
    title: title ?? gameText(stage.name).trim(),
    seriesName: gameText(stage.seriesName).trim(),
    sourceZone: gameText(stage.sourceName).trim(),
    description: text(stage.description),
    medalScores: [
      for (final score in [stage.juniorScore, stage.seniorScore])
        if (score > 0) score,
    ],
    contracts: [for (final rune in runes) _contract(rune, text)],
  );
}

/// `<爱国者>`: a name in a text, as opposed to a tag (`<@...>`, `</>`).
final _bracketed = RegExp('<([^@/<>\$][^<>]*)>');

final _placeholder = RegExp(r'\{-?([^{}:]+)(?::[^{}]*)?\}');

HologramContract _contract(RawRecalRune rune, String Function(String) text) {
  final description = text(rune.description);
  final wanted = {
    for (final match in _placeholder.allMatches(description))
      match[1]!.trim().toLowerCase(),
  };
  final values = <String, double>{};
  for (final effect in rune.effects) {
    for (final entry in effect.blackboard) {
      final value = entry.value;
      // Several effects may have the key; the text means the first.
      if (value != null &&
          entry.valueStr == null &&
          wanted.contains(entry.key.toLowerCase())) {
        values.putIfAbsent(entry.key.toLowerCase(), () => value);
      }
    }
  }
  return HologramContract(
    id: rune.id,
    score: rune.score,
    essential: rune.essential,
    group: rune.exclusiveGroupId,
    description: description,
    values: values,
    effects: [for (final effect in rune.effects) ...hologramEffectsOf(effect)],
  );
}

const _singleValueKinds = {
  'global_lifepoint': (HologramEffectKind.lifePoints, 'value'),
  'global_placable_char_num_add': (HologramEffectKind.deployLimit, 'value'),
  'global_squad_num_limit': (HologramEffectKind.squadLimit, 'value'),
  'global_cost_recovery_mul': (HologramEffectKind.costInterval, 'scale'),
  'char_cost_add': (HologramEffectKind.costAdd, 'value'),
  'char_cost_mul': (HologramEffectKind.costFactor, 'scale'),
  'char_respawntime_add': (HologramEffectKind.redeployAdd, 'value'),
  'char_respawntime_mul': (HologramEffectKind.redeployFactor, 'scale'),
};

const _enemyStatKinds = {
  'enemy_attribute_additive_mul': HologramEffectKind.enemyPart,
  'enemy_attribute_mul': HologramEffectKind.enemyFactor,
  'enemy_attackradius_mul': HologramEffectKind.enemyFactor,
  'enemy_attribute_add': HologramEffectKind.enemyAdd,
};

/// What names the target of an effect in its blackboard.
const _targetKeys = {'enemy', 'enemy_exclude', 'enemy_level_type'};

/// The effects one entry of a contract stands for: usually one, two when an
/// attribute entry also sets something that is no enemy stat.
List<HologramEffect> hologramEffectsOf(RawRecalRuneEffect effect) {
  final target = _Target(effect);
  if (target.hasUnknownFilter) {
    return [target.unread()];
  }
  if (_enemyStatKinds[effect.key] case final kind?) {
    final stats = <String, double>{};
    var isRead = true;
    for (final entry in effect.blackboard) {
      if (_targetKeys.contains(entry.key)) {
        continue;
      }
      final field = StageRuneApplier.enemyField(effect.key, entry.key);
      final value = entry.value;
      if (field == null || value == null || entry.valueStr != null) {
        isRead = false;
      } else {
        stats[field] = value;
      }
    }
    return [
      if (stats.isNotEmpty)
        HologramEffect(
          kind: kind,
          stats: stats,
          enemies: target.enemies,
          enemiesExcept: target.enemiesExcept,
          levelTypes: target.levelTypes,
        ),
      if (!isRead || stats.isEmpty) target.unread(),
    ];
  }
  if (_singleValueKinds[effect.key] case (final kind, final key)) {
    final value = _entry(effect, key)?.value;
    return [
      value == null
          ? target.unread()
          : HologramEffect(
              kind: kind,
              value: value,
              professions: target.professions,
              position: target.position,
            ),
    ];
  }
  switch (effect.key) {
    case 'level_enemy_replace':
      final from = _entry(effect, 'key')?.valueStr;
      final to = _entry(effect, 'value')?.valueStr;
      if (from != null && to != null) {
        return [
          HologramEffect(
            kind: HologramEffectKind.enemyReplace,
            from: from,
            to: to,
          ),
        ];
      }
    case 'level_hidden_group_enable' || 'level_hidden_group_disable':
      final groups = _ids(_entry(effect, 'key')?.valueStr);
      if (groups.isNotEmpty) {
        return [
          HologramEffect(
            kind: effect.key == 'level_hidden_group_enable'
                ? HologramEffectKind.groupsOn
                : HologramEffectKind.groupsOff,
            groups: groups,
          ),
        ];
      }
    case 'char_exclude':
      return [
        HologramEffect(
          kind: HologramEffectKind.exclude,
          professions: target.professions,
          position: target.position,
        ),
      ];
    case 'global_forbid_location':
      final tiles = [
        for (final match
            in _tile.allMatches(_entry(effect, 'location')?.valueStr ?? ''))
          '${match[1]},${match[2]}',
      ];
      if (tiles.isNotEmpty) {
        return [
          HologramEffect(
            kind: HologramEffectKind.forbidTiles,
            tiles: tiles.toSet().toList(),
          ),
        ];
      }
  }
  return [target.unread()];
}

final _tile = RegExp(r'\((\d+)\s*,\s*(\d+)\)');

RawBlackboard? _entry(RawRecalRuneEffect effect, String key) =>
    effect.blackboard.where((entry) => entry.key == key).firstOrNull;

/// The ids of an `a|b` list.
List<String> _ids(String? text) => [
      for (final id in (text ?? '').split('|'))
        if (id.trim().isNotEmpty) id.trim(),
    ];

/// Whom an effect is for: its selector, and what its blackboard adds.
final class _Target {
  _Target(this.effect)
      : enemies = {
          ..._ids(_entry(effect, 'enemy')?.valueStr),
          ...rawStringList(effect.selector['enemyIdFilter']),
        }.toList(),
        enemiesExcept = {
          ..._ids(_entry(effect, 'enemy_exclude')?.valueStr),
          ...rawStringList(effect.selector['enemyIdExcludeFilter']),
        }.toList(),
        levelTypes = {
          ..._ids(_entry(effect, 'enemy_level_type')?.valueStr),
          ...rawStringList(effect.selector['enemyLevelTypeFilter']),
        }.toList(),
        professions = hologramProfessions(effect.selector['professionMask']),
        position = switch (effect.selector['buildableMask']) {
          'MELEE' => 'MELEE',
          'RANGED' => 'RANGED',
          _ => null,
        };

  final RawRecalRuneEffect effect;
  final List<String> enemies;
  final List<String> enemiesExcept;
  final List<String> levelTypes;
  final List<String> professions;
  final String? position;

  static const _readFilters = {
    'enemyIdFilter',
    'enemyIdExcludeFilter',
    'enemyLevelTypeFilter',
  };

  /// Whether the selector narrows the effect in a way the pack does not
  /// read. No contract does so far; one that did would get numbers it does
  /// not have.
  bool get hasUnknownFilter => effect.selector.entries.any(
        (entry) =>
            entry.key.endsWith('Filter') &&
            !_readFilters.contains(entry.key) &&
            switch (entry.value) {
              null => false,
              final List<Object?> list => list.isNotEmpty,
              final Map<Object?, Object?> map => map.isNotEmpty,
              _ => true,
            },
      );

  /// The effect as one that only the text describes.
  ///
  /// It is about enemies when its key says so (`enemy_skill_blackb_mul`), or
  /// it names some, or it is a battle-wide buff that selects no unit of the
  /// player.
  HologramEffect unread() {
    final mask = effect.selector['professionMask'];
    final isBuff = effect.key.startsWith('env_');
    final onEnemies = effect.key.startsWith('enemy_') ||
        enemies.isNotEmpty ||
        (isBuff &&
            (mask == null || mask == 'NONE' || mask == 0) &&
            _entry(effect, 'char') == null);
    return HologramEffect(
      kind: HologramEffectKind.other,
      onEnemies: onEnemies,
      enemies: enemies,
      enemiesExcept: enemiesExcept,
      levelTypes: levelTypes,
      talents: enemies.isEmpty && effect.key.startsWith('enemy_talent_')
          ? [
              for (final entry in effect.blackboard)
                if (!_targetKeys.contains(entry.key)) entry.key,
            ]
          : const [],
    );
  }
}

/// The bits of a `professionMask` written as a number. The tables do not
/// spell them out; the contracts' texts do (22 is 重装、狙击和辅助). 128 and
/// 256 are summoned units and devices.
const _professionBits = {
  1: 'WARRIOR',
  2: 'SNIPER',
  4: 'TANK',
  8: 'MEDIC',
  16: 'SUPPORT',
  32: 'CASTER',
  64: 'SPECIAL',
  512: 'PIONEER',
};

/// The classes of a `professionMask`, a name, several (`WARRIOR|MEDIC`) or a
/// bit set, by the names the app uses; empty for all of them and for none.
List<String> hologramProfessions(Object? mask) {
  final names = switch (mask) {
    final num bits => [
        for (final MapEntry(key: bit, value: name) in _professionBits.entries)
          if (bits.toInt() & bit != 0) name,
      ],
    final String text => [
        for (final part in text.split(RegExp(r'[|,\s]+')))
          if (_professionBits.containsValue(part)) part,
      ],
    _ => const <String>[],
  };
  return names.length == _professionBits.length
      ? const []
      : [for (final name in names) humanizeProfession(name)];
}
