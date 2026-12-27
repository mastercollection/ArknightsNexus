import '../tools/nexus_tool.dart';

/// A season of Reclamation Algorithm: a guide of its own under the tool.
final class RaSeason {
  const RaSeason({
    required this.id,
    required this.titleKey,
    required this.available,
    required this.routes,
  });

  /// `sand` or `anchor`: the segment after `/tools/ra/`.
  final String id;
  final String titleKey;

  /// False hides the season from the tool's first page and from the switch,
  /// and its [routes] are not mounted.
  final bool available;

  /// Written with absolute paths; the first one is `/tools/ra/<id>`.
  final NexusToolRoutes routes;
}
