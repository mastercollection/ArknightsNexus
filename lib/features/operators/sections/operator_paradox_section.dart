import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The paradox simulation of an operator.
///
/// A stub: W4-OPX replaces this file, keeps the name
/// `operatorParadoxSection`, gives [OperatorSection.titleKey] a string and
/// sets `available: true`.
const operatorParadoxSection = OperatorSection(
  id: 'paradox',
  titleKey: 'rd.operators.detail2.sections.paradox',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
