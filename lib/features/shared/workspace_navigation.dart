import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Opens [path], the entry picked in a master-detail workspace whose pane
/// is its route.
///
/// The stack does not grow while entries are picked. A workspace opened over
/// another page (an operator from the recruitment calculator, an enemy from
/// a stage) keeps that page below it, so back returns there; [paneOpen]
/// false is such a workspace that shows its list alone, which then stays
/// below the entry.
void openInWorkspace(
  BuildContext context,
  String path, {
  required bool paneOpen,
}) {
  if (!context.canPop()) {
    context.go(path);
  } else if (paneOpen) {
    context.replace(path);
  } else {
    context.push(path);
  }
}

/// Closes the pane of such a workspace: back to the page it was opened over,
/// else to the list at [listPath].
void closeWorkspacePane(BuildContext context, {required String listPath}) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(listPath);
  }
}
