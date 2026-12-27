import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The medals of an event, on the page of the event. A stub.
class EventMedalsSection extends ConsumerWidget {
  const EventMedalsSection({required this.eventId, super.key});

  final String eventId;

  /// The section for the page of [eventId]; null while it has nothing to
  /// show, so that the page leaves no gap for it and lays itself out without
  /// it. The page watches with [ref] what this reads.
  static Widget? maybeOf(WidgetRef ref, String eventId) => null;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const SizedBox.shrink();
}
