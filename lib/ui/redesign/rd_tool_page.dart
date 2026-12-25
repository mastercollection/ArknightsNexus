import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import 'rd_feedback.dart';

/// Back inside a tool: pops when the page was pushed, else goes to [fallback].
void toolBack(BuildContext context, {String fallback = '/tools'}) {
  throw UnimplementedError();
}

/// Page frame of a tool: header with back button, padding, scrolling body.
class RdToolPage extends StatelessWidget {
  const RdToolPage({
    required this.title,
    required this.backTooltip,
    this.subtitle,
    this.actions = const [],
    this.headerBottom,
    this.onBack,
    this.backFallback = '/tools',
    this.scrollable = true,
    required this.child,
    super.key,
  });

  final String title;
  final String backTooltip;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? headerBottom;
  final VoidCallback? onBack;
  final String backFallback;
  final bool scrollable;
  final Widget child;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}

/// The loading state of a tool page or section.
class RdToolLoading extends StatelessWidget {
  const RdToolLoading({
    required this.i18n,
    this.label,
    this.layout = RdStateLayout.centered,
    super.key,
  });

  final NexusI18n i18n;
  final String? label;
  final RdStateLayout layout;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}

/// Failure state with a retry button; knows `PackUnavailableFailure`.
class ToolFailureView extends StatelessWidget {
  const ToolFailureView({
    required this.i18n,
    required this.error,
    this.onRetry,
    this.layout = RdStateLayout.centered,
    super.key,
  });

  final NexusI18n i18n;
  final Object error;
  final VoidCallback? onRetry;
  final RdStateLayout layout;

  @override
  Widget build(BuildContext context) => throw UnimplementedError();
}
