import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../autochess/autochess_tool.dart';
import '../crisis/crisis_tool.dart';
import '../dps/dps_tool.dart';
import '../enemies/enemies_tool.dart';
import '../events/events_tool.dart';
import '../farm/farm_tool.dart';
import '../gacha/gacha_tool.dart';
import '../gacha_planner/gacha_planner_tool.dart';
import '../gallery/gallery_tool.dart';
import '../medals/medals_tool.dart';
import '../modules/modules_tool.dart';
import '../ra/ra_tool.dart';
import '../recruit/recruit_tool.dart';
import '../rogue/rogue_tool.dart';
import '../sim/sim_tool.dart';
import '../skin_planner/skin_planner_tool.dart';
import '../skins/skins_tool.dart';
import '../sss/sss_tool.dart';
import '../stories/stories_tool.dart';
import 'nexus_tool.dart';

/// Every tool of the app. A tool stays hidden until its owner sets
/// `available: true` in its own file.
const List<NexusTool> nexusTools = [
  enemiesTool,
  eventsTool,
  recruitTool,
  farmTool,
  skinsTool,
  dpsTool,
  gachaTool,
  modulesTool,
  simTool,
  rogueTool,
  sssTool,
  gachaPlannerTool,
  skinPlannerTool,
  storiesTool,
  galleryTool,
  crisisTool,
  raTool,
  autochessTool,
  medalsTool,
];

/// The registered tools. Tests override this; nothing reads `nexusTools`
/// directly except this provider.
final nexusToolsProvider = Provider<List<NexusTool>>((ref) => nexusTools);

/// True once any registered tool is available: the shell then shows the Tools
/// section and the 5-tab phone bar.
final toolsHubEnabledProvider = Provider<bool>(
  (ref) => ref.watch(nexusToolsProvider).any((tool) => tool.available),
);
