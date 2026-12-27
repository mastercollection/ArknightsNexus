import 'package:flutter/widgets.dart';

import '../../skins/operator_outfits.dart';
import 'operator_section.dart';

/// The operator's own art and outfits; the widgets are the gallery's
/// (`lib/features/skins`).
const operatorSkinsSection = OperatorSection(
  id: 'skins',
  titleKey: 'skins.outfits.title',
  builder: _build,
  available: true,
);

Widget _build(BuildContext context, OperatorSectionContext section) =>
    withSharedNote(
      section,
      OperatorOutfits(
        operatorId: section.sharedId,
        operatorName: section.operator.name,
      ),
    );
