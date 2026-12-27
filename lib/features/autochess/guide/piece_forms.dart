import 'package:flutter/material.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'guide_widgets.dart';

/// The normal and the golden form of an operator beside each other: how far
/// it is raised and what it does in this mode.
class PieceForms extends StatelessWidget {
  const PieceForms({
    required this.piece,
    required this.i18n,
    this.skillName,
    this.moduleName,
    super.key,
  });

  final AutochessPiece piece;
  final NexusI18n i18n;

  /// As the operator's data has them, when it could be looked up.
  final String? skillName;
  final String? moduleName;

  @override
  Widget build(BuildContext context) {
    final forms = [piece.normal, piece.golden];
    List<Widget> row(String label, String? Function(AutochessPieceForm) of) => [
          Text(label, style: GuideText.smallStyle),
          for (final form in forms) Text(of(form) ?? '–'),
        ];
    final hasModule = forms.any((form) => form.moduleLevel > 0);
    final hasTraits = forms.any((form) => form.traits.isNotEmpty);
    final skill = skillName;
    final module = moduleName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        GuideTable(
          firstFlex: 1.5,
          header: [
            '',
            i18n.t('autochess.form.normal'),
            i18n.t('autochess.form.golden'),
          ],
          rows: [
            row(
              i18n.t('autochess.form.elite'),
              (form) => '${form.elite}',
            ),
            row(i18n.t('autochess.form.level'), (form) => '${form.level}'),
            row(
              skill == null
                  ? i18n.t('autochess.form.skill')
                  : '${i18n.t('autochess.form.skill')}\n$skill',
              (form) => autochessSkillLevel(i18n, form.skillLevel),
            ),
            if (hasModule)
              row(
                module == null
                    ? i18n.t('autochess.form.module')
                    : '${i18n.t('autochess.form.module')}\n$module',
                (form) => form.moduleLevel > 0 ? '${form.moduleLevel}' : null,
              ),
            if (forms.any((form) => form.equipSlots != null))
              row(
                i18n.t('autochess.form.slots'),
                (form) => form.equipSlots?.toString(),
              ),
          ],
        ),
        if (hasTraits)
          GuideBlock(
            title: i18n.t('autochess.trait.title'),
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final cards = [
                    for (final (index, form) in forms.indexed)
                      _Traits(
                        title: i18n.t(
                          index == 0
                              ? 'autochess.form.normal'
                              : 'autochess.form.golden',
                        ),
                        isGolden: index == 1,
                        traits: form.traits,
                        i18n: i18n,
                      ),
                  ];
                  return RdAutoGrid(
                    columns: constraints.maxWidth < 460 ? 1 : 2,
                    gap: 8,
                    children: cards,
                  );
                },
              ),
            ],
          ),
      ],
    );
  }
}

/// `4`, or from 8 on the mastery the game shows instead.
String autochessSkillLevel(NexusI18n i18n, int level) => level > 7
    ? i18n.t('autochess.form.mastery', {'rank': level - 7})
    : '$level';

class _Traits extends StatelessWidget {
  const _Traits({
    required this.title,
    required this.isGolden,
    required this.traits,
    required this.i18n,
  });

  final String title;
  final bool isGolden;
  final List<AutochessTrait> traits;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => RdInset(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isGolden ? RdColors.gold : RdColors.text2,
              ),
            ),
            for (final trait in traits) ...[
              const SizedBox(height: 8),
              if (_moment(trait) case final moment when moment.isNotEmpty) ...[
                Text(moment, style: RdText.small),
                const SizedBox(height: 2),
              ],
              GuideText(trait.text, style: GuideText.smallStyle),
            ],
          ],
        ),
      );

  /// The game's word for the kind of ability, and the moment it happens at
  /// for those the app knows.
  String _moment(AutochessTrait trait) => [
        if (trait.triggerText.isNotEmpty) trait.triggerText,
        if (_triggers.contains(trait.triggerKind))
          i18n.t('autochess.trigger.${trait.triggerKind}'),
      ].join(' · ');
}

const _triggers = {
  'IN_BATTLE',
  'SERVER_GAIN',
  'SERVER_PREP_START',
  'SERVER_PREP_FIN',
  'SERVER_BATTLE_FIN',
  'SERVER_CHESS_SOLD',
  'SERVER_REFRESH_SHOP',
};
