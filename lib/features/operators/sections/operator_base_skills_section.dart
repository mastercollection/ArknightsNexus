import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/operator.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../services/rich_description.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/region_snapshot_providers.dart';
import '../operator_detail_widgets.dart';
import '../operators_common.dart';
import 'operator_section.dart';

/// The base (RIIC) skills of an operator.
const operatorBaseSkillsSection = OperatorSection(
  id: 'base',
  titleKey: 'rd.operators.detail2.sections.base',
  builder: _build,
  available: true,
  appliesTo: _hasBaseSkills,
);

bool _hasBaseSkills(OperatorDetail operator) => operator.baseSkills.isNotEmpty;

Widget _build(BuildContext context, OperatorSectionContext section) {
  return OperatorBaseSkillsPanel(
    skills: section.operator.baseSkills,
    i18n: section.i18n,
    onTermTap: section.onTermTap,
  );
}

/// The colour the game gives a base skill's badge (`#005752`); null when
/// the text is not a six-digit hex colour.
Color? baseSkillColor(String hex) {
  final match = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  return match == null
      ? null
      : Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}

/// One card per base skill, in the game's order: slot by slot, and inside a
/// slot from the skill of the first promotion to the one that replaces it
/// later. Each card names its room and the promotion that unlocks it.
///
/// The game has no icon files for these skills upstream, so a card shows the
/// room's name with the skill badge's colour instead.
class OperatorBaseSkillsPanel extends ConsumerWidget {
  const OperatorBaseSkillsPanel({
    required this.skills,
    required this.i18n,
    required this.onTermTap,
    super.key,
  });

  final List<OperatorBaseSkill> skills;
  final NexusI18n i18n;
  final TermTapCallback onTermTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rooms = ref.watch(regionReferenceProvider).valueOrNull?.rooms ??
        const <String, String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final (index, skill) in skills.indexed)
          RdInset.section(
            key: ValueKey('base-skill-$index'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                DetailHeaderWrap(
                  children: [
                    Text(
                      skill.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: RdColors.text,
                      ),
                    ),
                    if (skill.roomType.isNotEmpty)
                      _RoomChip(
                        // A room the region's table does not name keeps its id.
                        name: rooms[skill.roomType] ?? skill.roomType,
                        color: baseSkillColor(skill.color),
                      ),
                    DetailChip(
                      caution: true,
                      children: [
                        Text(i18n.t('operatorDetail.labels.unlockCondition')),
                        if (rdEliteAsset(skill.unlockElite) != null)
                          RdEliteIcon(skill.unlockElite, size: 18),
                        Text(
                          i18n.t(
                            'operatorDetail.labels.conditionLevel',
                            {'level': skill.unlockLevel},
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (skill.description.isNotEmpty)
                  RichTextContent(
                    segments: parseRichMarkup(
                      skill.description,
                      highlightFamilies: const {'ba', 'cc'},
                    ),
                    style: detailBodyStyle,
                    onTermTap: onTermTap,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The room a base skill works in, with the colour of the skill's badge.
class _RoomChip extends StatelessWidget {
  const _RoomChip({required this.name, required this.color});

  final String name;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return OpChip(
      children: [
        if (color != null)
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(3),
              // Some badge colours are close to the chip's own dark fill.
              border: Border.all(color: RdColors.white20),
            ),
          ),
        Text(name),
      ],
    );
  }
}
