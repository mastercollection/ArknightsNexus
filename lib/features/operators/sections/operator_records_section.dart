import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The operator records (story sets) of an operator.
///
/// A stub: W4-OPX replaces this file, keeps the name
/// `operatorRecordsSection`, gives [OperatorSection.titleKey] a string and
/// sets `available: true`.
const operatorRecordsSection = OperatorSection(
  id: 'records',
  titleKey: 'rd.operators.detail2.sections.records',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
