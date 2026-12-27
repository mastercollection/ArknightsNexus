import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who speaks in a story set, on the page of the set
/// (`storyCastOfProvider`). A stub.
class StoryCastSection extends ConsumerWidget {
  const StoryCastSection({required this.setId, super.key});

  final String setId;

  /// The section for the page of [setId]; null while it has nothing to show,
  /// so that the page leaves no gap for it. The page watches with [ref] what
  /// this reads.
  static Widget? maybeOf(WidgetRef ref, String setId) => null;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox.shrink();
}
