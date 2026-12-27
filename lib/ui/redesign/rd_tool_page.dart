import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors/app_failure.dart';
import '../../i18n/nexus_i18n.dart';
import 'rd_widgets.dart';

/// Back inside a tool: pops when the page was pushed, else goes to [fallback].
void toolBack(BuildContext context, {String fallback = '/tools'}) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// Page frame of a tool: header with back button, padding, scrolling body.
///
/// As on the plan pages, the header is a bar pinned above the content on
/// phones and a card that scrolls with it on wider layouts. With
/// [scrollable] false (a page with its own list) [child] fills the height
/// left under the header and the frame adds no bottom padding: the list runs
/// to the window's edge and pads its own end.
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

  /// Extra rows of the header, below the title (search, chips).
  final Widget? headerBottom;

  /// Replaces [toolBack] to [backFallback].
  final VoidCallback? onBack;
  final String backFallback;
  final bool scrollable;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final compact = context.rdLayout == RdLayout.compact;
    final padding = rdPagePadding(context);
    final header = RdPageHeader(
      title: title,
      subtitle: subtitle,
      actions: actions,
      bottom: headerBottom,
      backTooltip: backTooltip,
      onBack: onBack ?? () => toolBack(context, fallback: backFallback),
    );

    final Widget body;
    if (compact) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: scrollable
                ? SingleChildScrollView(padding: padding, child: child)
                : Padding(padding: padding.copyWith(bottom: 0), child: child),
          ),
        ],
      );
    } else {
      const gap = SizedBox(height: 18);
      body = SafeArea(
        left: false,
        child: scrollable
            ? SingleChildScrollView(
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header, gap, child],
                ),
              )
            : Padding(
                padding: padding.copyWith(bottom: 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [header, gap, Expanded(child: child)],
                ),
              ),
      );
    }

    // A plain Scaffold only provides a ScaffoldMessenger target and text
    // selection; navigation chrome comes from the shell.
    return Scaffold(backgroundColor: RdColors.bg, body: body);
  }
}

/// The loading state of a tool page or section. `RdStatePanel` requires a
/// title, so the widget needs the strings: the title is [label], else
/// `kit.loading`.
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
  Widget build(BuildContext context) {
    return RdStatePanel(
      kind: RdStateKind.loading,
      title: label ?? i18n.t('kit.loading'),
      layout: layout,
    );
  }
}

/// What to tell the user about [error].
///
/// Failed downloads and unreadable data have a sentence in the user's
/// language: their messages name addresses and codes and are for the log.
/// Any other error shows its own text.
String failureText(NexusI18n i18n, Object error) => switch (error) {
      PackUnavailableFailure(:final reason) =>
        i18n.t('kit.pack.${reason.name}'),
      NetworkFailure(statusCode: null) => i18n.t('kit.pack.network'),
      NetworkFailure(statusCode: 404) => i18n.t('kit.error.notFound'),
      NetworkFailure(:final statusCode?) =>
        i18n.t('kit.error.server', {'status': statusCode}),
      ParseFailure() => i18n.t('kit.pack.invalid'),
      _ => error.toString(),
    };

/// Failure state with a retry button; says what [failureText] does.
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

  /// Adds the `kit.retry` button.
  final VoidCallback? onRetry;
  final RdStateLayout layout;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    final String? message;
    String? detail;
    // Only the left layout of the panel has the monospace detail line.
    if (error is! AppFailure && layout == RdStateLayout.left) {
      message = null;
      detail = error.toString();
    } else {
      message = failureText(i18n, error);
    }
    final onRetry = this.onRetry;
    return RdStatePanel(
      kind: RdStateKind.error,
      title: i18n.t('kit.error.title'),
      message: message,
      detail: detail,
      layout: layout,
      action: onRetry == null
          ? null
          : RdButton(
              label: i18n.t('kit.retry'),
              onPressed: onRetry,
              variant: RdButtonVariant.tonal,
            ),
    );
  }
}
