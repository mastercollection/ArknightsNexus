import 'dart:async';

import 'package:flutter/widgets.dart';

/// Rebuilds [builder] with the time of [clock] once a minute, and at
/// [nextChange] when that is sooner: what home shows about the present
/// (what runs, sanity, how old the sync is) goes stale while the page stays
/// open.
class HomeTicker extends StatefulWidget {
  const HomeTicker({
    required this.clock,
    required this.builder,
    this.nextChange,
    super.key,
  });

  final DateTime Function() clock;
  final Widget Function(BuildContext context, DateTime now) builder;

  /// The next moment after the given one at which the content changes.
  final DateTime? Function(DateTime now)? nextChange;

  @override
  State<HomeTicker> createState() => _HomeTickerState();
}

class _HomeTickerState extends State<HomeTicker> {
  static const _interval = Duration(minutes: 1);

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(HomeTicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    final now = widget.clock();
    final change = widget.nextChange?.call(now)?.difference(now);
    final wait = change != null && change > Duration.zero && change < _interval
        ? change
        : _interval;
    _timer = Timer(wait, () {
      setState(() {});
      _schedule();
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.clock());
}
