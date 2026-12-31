import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../app/page_transitions.dart';

/// Blocks of the tools hub, in display order.
enum NexusToolGroup { reference, calculators, planners, modes }

/// The `page` closure of `createRouter`: wraps a screen in a `NexusPage`.
typedef NexusPageBuilder = Page<void> Function(
  GoRouterState state,
  Widget child, {
  NexusPageTransition? transition,
});

typedef NexusToolRoutes = List<RouteBase> Function(NexusPageBuilder page);

/// A feature of the Tools section: its place in the hub, its strings and its
/// routes. A feature registers one constant in `nexusTools`.
final class NexusTool {
  const NexusTool({
    required this.id,
    required this.slug,
    required this.group,
    required this.icon,
    required this.routes,
    this.available = false,
    this.order = 0,
  });

  /// `[a-z][a-z0-9_]*`: i18n key prefix and `UserData.toolState` key.
  final String id;

  /// `[a-z][a-z0-9-]*`: the tool's pages live under `/tools/<slug>`.
  final String slug;
  final NexusToolGroup group;
  final IconData icon;

  /// A top-level function; `createRouter` calls it once.
  final NexusToolRoutes routes;

  /// False hides the tool from the hub and from links.
  final bool available;

  /// Position inside the group, lowest first.
  final int order;

  String get path => '/tools/$slug';
  String get titleKey => '$id.tool.title';
  String get summaryKey => '$id.tool.summary';
}

extension NexusToolList on Iterable<NexusTool> {
  /// Whether [tool] is registered and can be opened: a link to it leads
  /// somewhere.
  bool offers(NexusTool tool) =>
      any((known) => known.id == tool.id && known.available);
}
