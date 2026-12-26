import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows what the app itself has to say (a new version, what changed) over
/// the page the shell shows.
class AppNotices extends ConsumerWidget {
  const AppNotices({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => child;
}
