import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The archive files of an operator.
///
/// A stub: W2-OPFILES replaces this file, keeps the name
/// `operatorFilesSection`, gives [OperatorSection.titleKey] a string and
/// sets `available: true`.
const operatorFilesSection = OperatorSection(
  id: 'files',
  titleKey: 'rd.operators.detail2.sections.files',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
