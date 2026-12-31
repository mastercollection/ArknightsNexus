import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'operator_appearances_section.dart';
import 'operator_base_skills_section.dart';
import 'operator_files_section.dart';
import 'operator_paradox_section.dart';
import 'operator_records_section.dart';
import 'operator_section.dart';
import 'operator_skins_section.dart';
import 'operator_voice_section.dart';

export 'operator_section.dart';

/// The sections of the operator page beyond its own tabs, in tab order. A
/// section stays hidden until its owner sets `available: true` in its own
/// file; this list is not edited for that.
const List<OperatorSection> operatorSections = [
  operatorBaseSkillsSection,
  operatorSkinsSection,
  operatorFilesSection,
  operatorVoiceSection,
  operatorRecordsSection,
  operatorAppearancesSection,
  operatorParadoxSection,
];

/// The registered sections. Tests override this; nothing reads
/// [operatorSections] directly except this provider.
final operatorSectionsProvider = Provider<List<OperatorSection>>(
  (ref) => operatorSections,
);
