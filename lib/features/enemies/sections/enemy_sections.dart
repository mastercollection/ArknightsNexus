import 'package:flutter/widgets.dart';

import '../../../services/enemy_service.dart';
import '../enemy_section_widgets.dart';
import '../enemy_stat_widgets.dart';
import 'enemy_appearances_section.dart';
import 'enemy_section.dart';

export 'enemy_section.dart';

/// The blocks of the enemy page, in the order it shows them. A new block is
/// a file in this folder and a line here.
const enemySections = <EnemySection>[
  EnemySection(
    id: 'abilities',
    titleKey: 'stages.abilities',
    build: _abilities,
  ),
  EnemySection(id: 'stats', titleKey: 'enemies.section.stats', build: _stats),
  EnemySection(id: 'range', titleKey: 'stages.col.range', build: _range),
  EnemySection(
    id: 'status',
    titleKey: 'enemies.section.status',
    build: _status,
  ),
  EnemySection(
    id: 'linked',
    titleKey: 'enemies.section.linked',
    build: _linked,
  ),
  EnemySection(
    id: 'parameters',
    titleKey: 'enemies.section.parameters',
    build: _parameters,
  ),
  enemyAppearancesSection,
];

Widget? _abilities(BuildContext context, EnemySectionData data) =>
    EnemyAbilityList(
      i18n: data.i18n,
      lines: enemyAbilityLines(data.enemy),
      terms: data.terms,
    );

Widget? _stats(BuildContext context, EnemySectionData data) => EnemyStatGrid(
      i18n: data.i18n,
      codex: data.codex,
      stats: data.stats,
      base: data.level == 0 ? null : data.base,
      isAhead: data.ahead != null,
    );

Widget? _range(BuildContext context, EnemySectionData data) =>
    data.stats.rangeRadius <= 0
        ? null
        : EnemyRangeDiagram(i18n: data.i18n, radius: data.stats.rangeRadius);

Widget? _status(BuildContext context, EnemySectionData data) =>
    EnemyStatusPanel(
      i18n: data.i18n,
      immunities: data.stats.immunities,
      info: data.immunity,
    );

Widget? _linked(BuildContext context, EnemySectionData data) {
  final ahead = data.ahead;
  final linked = ahead == null
      ? data.codex.linked(data.enemy)
      : ahead.linked(data.enemy, data.codex);
  return linked.isEmpty
      ? null
      : EnemyLinkedEnemies(
          i18n: data.i18n,
          enemies: linked,
          onOpen: data.onOpenEnemy,
          sourceOf: ahead?.sourceOf,
        );
}

Widget? _parameters(BuildContext context, EnemySectionData data) {
  final base = data.level == 0 ? null : data.base;
  return EnemyParameterTable.hasContent(data.stats, base)
      ? EnemyParameterTable(i18n: data.i18n, stats: data.stats, base: base)
      : null;
}
