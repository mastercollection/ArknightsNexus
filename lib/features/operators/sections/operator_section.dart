import 'package:flutter/widgets.dart';

import '../../../domain/operator.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_rich_text.dart';

/// What a section of the operator page gets from the page.
class OperatorSectionContext {
  const OperatorSectionContext({
    required this.operator,
    required this.i18n,
    required this.compact,
    required this.onTermTap,
  });

  final OperatorDetail operator;
  final NexusI18n i18n;

  /// Phone sizes (the full page); false in the PC detail pane.
  final bool compact;

  /// Opens the page's term sheet for a `<$...>` link in a rich text.
  final TermTapCallback onTermTap;
}

typedef OperatorSectionBuilder = Widget Function(
  BuildContext context,
  OperatorSectionContext section,
);

bool _everyOperator(OperatorDetail operator) => true;

/// A section of the operator page that lives in its own file under
/// `sections/` and shows as a tab after the page's own.
///
/// The page calls [builder] only while the section's tab is open, so a
/// section that loads a pack or a table does it then and not with the page:
/// the widget it returns does its own loading (a `ConsumerWidget` watching
/// its provider) and shows its own loading and failure states.
class OperatorSection {
  const OperatorSection({
    required this.id,
    required this.titleKey,
    required this.builder,
    this.available = false,
    this.appliesTo = _everyOperator,
  });

  /// `[a-z][a-z0-9_]*`, unique in the list: the tab's key (`detail-tab-<id>`).
  final String id;

  /// The string of the tab's label.
  final String titleKey;

  /// A top-level function.
  final OperatorSectionBuilder builder;

  /// False keeps the section off every page: a stub, until its owner builds
  /// it.
  final bool available;

  /// Whether the section has anything for an operator; false leaves its tab
  /// out of that operator's page. A top-level function that needs nothing
  /// but the operator: what a section only learns after loading belongs in
  /// its own empty state.
  final bool Function(OperatorDetail operator) appliesTo;
}
