import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The stories an operator speaks in (`storyCastOfProvider`).
///
/// A stub: its owner replaces this file, keeps the name
/// `operatorAppearancesSection` and sets `available: true`.
const operatorAppearancesSection = OperatorSection(
  id: 'appearances',
  titleKey: 'rd.operators.detail2.sections.appearances',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
