import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../services/sim/sim_layout.dart';
import '../tools/nexus_tool.dart';
import 'sim_board_screen.dart';
import 'sim_picker_screen.dart';
import 'sim_shared_screen.dart';

const simTool = NexusTool(
  id: 'sim',
  slug: 'sim',
  group: NexusToolGroup.planners,
  icon: Icons.grid_on_outlined,
  routes: simRoutes,
  available: true,
  order: 20,
);

/// Routes under `/tools/sim`, written with absolute paths like the routes
/// in `router.dart`.
List<RouteBase> simRoutes(NexusPageBuilder page) => [
      GoRoute(
        path: '/tools/sim',
        name: SimPickerScreen.routeName,
        pageBuilder: (context, state) {
          final shared = state.uri.queryParameters[simLayoutParameter];
          return page(
            state,
            shared == null || shared.trim().isEmpty
                ? const SimPickerScreen()
                : SimSharedScreen(code: findSimLayoutCode(shared) ?? shared),
          );
        },
      ),
      GoRoute(
        path: '/tools/sim/:stageId',
        name: SimBoardScreen.routeName,
        pageBuilder: (context, state) => page(
          state,
          SimBoardScreen(stageId: state.pathParameters['stageId']!),
        ),
      ),
    ];

/// The simulator on the map of one stage.
String simPath(String stageId) => '/tools/sim/${Uri.encodeComponent(stageId)}';

/// The preview of the layout [code].
String simLayoutPath(String code) => Uri(
      path: simTool.path,
      queryParameters: {simLayoutParameter: code},
    ).toString();
