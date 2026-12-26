import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The voice lines of an operator.
///
/// A stub: W2-OPFILES replaces this file, keeps the name
/// `operatorVoiceSection`, gives [OperatorSection.titleKey] a string and
/// sets `available: true`.
const operatorVoiceSection = OperatorSection(
  id: 'voice',
  titleKey: 'rd.operators.detail2.sections.voice',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
