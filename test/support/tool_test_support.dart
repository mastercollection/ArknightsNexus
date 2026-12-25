import 'package:arknight_nexus/features/tools/nexus_tool.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps the app shell with [tool] registered at [location] in a window of
/// [size]. [overrides] are added after the defaults (fake services, a
/// `nexusToolsProvider` override with [tool] and [otherTools]).
Future<void> pumpTool(
  WidgetTester tester, {
  required NexusTool tool,
  String? location,
  Size size = const Size(1440, 900),
  List<Override> overrides = const [],
  List<NexusTool> otherTools = const [],
}) {
  throw UnimplementedError();
}

/// A tool with one page showing [label], for shell and hub tests.
NexusTool fakeTool(
  String id, {
  bool available = true,
  NexusToolGroup group = NexusToolGroup.reference,
  int order = 0,
}) {
  throw UnimplementedError();
}
