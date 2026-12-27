import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads recruitment tags from a picture, on the recruitment page beside the
/// heading of the tags. A stub.
class TagReaderButton extends ConsumerWidget {
  const TagReaderButton({super.key});

  /// The button; null where pictures cannot be read, so that the page leaves
  /// no gap for it. The page watches with [ref] what this reads.
  static Widget? maybeOf(WidgetRef ref) => null;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox.shrink();
}
