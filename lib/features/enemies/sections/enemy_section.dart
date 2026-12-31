import 'package:flutter/widgets.dart';

import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/enemy_service.dart';
import '../enemy_immunity.dart';

/// What a section of the enemy page gets to draw itself.
class EnemySectionData {
  const EnemySectionData({
    required this.i18n,
    required this.codex,
    required this.enemy,
    required this.level,
    required this.stats,
    required this.base,
    this.terms = const {},
    this.immunity = const StageImmunityInfo(),
    this.onOpenEnemy,
    this.ahead,
  });

  final NexusI18n i18n;
  final EnemyCodex codex;
  final EnemyEntry enemy;

  /// The level the page shows: 0 is the base one.
  final int level;

  /// The stats of [level].
  final EnemyStats stats;

  /// The stats of the base level.
  final EnemyStats base;

  /// Descriptions of battle terms by key.
  final Map<String, String> terms;
  final StageImmunityInfo immunity;

  /// Opens another enemy's page.
  final ValueChanged<EnemyEntry>? onOpenEnemy;

  /// The enemies of the regions ahead, when [enemy] is one of them; null for
  /// one of the region's own.
  final EnemyAhead? ahead;
}

/// One block of the enemy page.
class EnemySection {
  const EnemySection({
    required this.id,
    required this.titleKey,
    required this.build,
  });

  /// Stable name: the key of the block in the page.
  final String id;

  /// i18n key of the heading.
  final String titleKey;

  /// The content under the heading; null leaves the section out for this
  /// enemy.
  final Widget? Function(BuildContext context, EnemySectionData data) build;
}
