import 'package:flutter/widgets.dart';

import 'operator_section.dart';

/// The outfits of an operator.
///
/// A stub: W2-SKINS replaces this file, keeps the name
/// `operatorSkinsSection`, gives [OperatorSection.titleKey] a string and
/// sets `available: true`.
const operatorSkinsSection = OperatorSection(
  id: 'skins',
  titleKey: 'rd.operators.detail2.sections.skins',
  builder: _build,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    const SizedBox.shrink();
