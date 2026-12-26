import 'package:flutter/widgets.dart';

import 'enemy_section.dart';

/// The stages an enemy appears in. A stub: the section has no content until
/// the level index is on the device, so the page leaves it out. The item
/// that brings the index replaces this file and nothing else.
const enemyAppearancesSection = EnemySection(
  id: 'appearances',
  titleKey: 'enemies.section.appearances',
  build: _build,
);

Widget? _build(BuildContext context, EnemySectionData data) => null;
