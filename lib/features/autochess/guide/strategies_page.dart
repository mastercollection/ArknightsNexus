import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import 'guide_filter.dart';
import 'guide_labels.dart';
import 'guide_lookup.dart';
import 'guide_page.dart';
import 'guide_widgets.dart';

/// The strategies a run of the season can start with.
class AutochessStrategiesPage extends ConsumerWidget {
  const AutochessStrategiesPage({
    required this.seasonId,
    this.bandId,
    super.key,
  });

  final String seasonId;

  /// The strategy the address names.
  final String? bandId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    return GuideSeason(
      seasonId: seasonId,
      linkedId: bandId,
      open: (context, season, id) => switch (season.bandById(id)) {
        final band? => () => _showBandSheet(context, season, band),
        null => null,
      },
      builder: (season, {required isLinkUnknown}) {
        final groups = autochessModeGroups(season);
        final related = {
          for (final band in season.bands) ...band.relatedBondIds,
        };
        return GuideList<AutochessBand>(
          listId: '$seasonId/strategies',
          entries: season.bands,
          facets: [
            GuideFacet(
              id: 'mode',
              label: i18n.t('autochess.facet.mode'),
              options: [
                for (final (index, group) in groups.indexed)
                  ('$index', autochessModeRunLabel(i18n, season, group)),
              ],
              valuesOf: (band) => [
                for (final (index, group) in groups.indexed)
                  if (band.modeIds.contains(group.first.id)) '$index',
              ],
            ),
            GuideFacet(
              id: 'bond',
              label: i18n.t('autochess.page.bonds'),
              options: [
                for (final bond in season.bonds)
                  if (related.contains(bond.id)) (bond.id, bond.name),
              ],
              valuesOf: (band) => band.relatedBondIds,
            ),
          ],
          textOf: (band) => [
            band.name,
            band.text,
            for (final skill in band.skills) skill.text,
          ].join('\n'),
          searchHint: i18n.t('autochess.strategy.search'),
          tileHeight: _BandTile.heightOf,
          tileBuilder: (context, band) => _BandTile(
            season: season,
            band: band,
            i18n: i18n,
            onTap: () => _showBandSheet(context, season, band),
          ),
          isLinkUnknown: isLinkUnknown,
        );
      },
    );
  }
}

class _BandTile extends StatelessWidget {
  const _BandTile({
    required this.season,
    required this.band,
    required this.i18n,
    required this.onTap,
  });

  final AutochessSeason season;
  final AutochessBand band;
  final NexusI18n i18n;
  final VoidCallback onTap;

  static double heightOf(BuildContext context) =>
      GuideTile.padding.vertical +
      2 +
      guideLines(context, GuideTileText.title) +
      4 +
      guideLines(context, GuideTileText.line) +
      4 +
      guideLines(context, GuideTileText.body, 4);

  @override
  Widget build(BuildContext context) => GuideTile(
        key: ValueKey('autochess-strategy-${band.id}'),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GuideTileText(band.name, style: GuideTileText.title),
            const SizedBox(height: 4),
            GuideTileText(
              [
                i18n.t('autochess.strategy.hp', {'count': band.totalHp}),
                for (final id in band.relatedBondIds)
                  if (season.bondById(id) case final bond?) bond.name,
              ].join(' · '),
              style: GuideTileText.line,
            ),
            const SizedBox(height: 4),
            GuideTileText(
              autochessPlainText(band.text),
              style: GuideTileText.body,
              maxLines: 4,
            ),
          ],
        ),
      );
}

Future<void> _showBandSheet(
  BuildContext context,
  AutochessSeason season,
  AutochessBand band,
) =>
    showGuideSheet(
      context,
      builder: (_) => _BandSheet(season: season, band: band),
    );

class _BandSheet extends ConsumerWidget {
  const _BandSheet({required this.season, required this.band});

  final AutochessSeason season;
  final AutochessBand band;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    void open(String location) => Navigator.of(context).pop(location);
    final skills = band.skills;
    final ownTexts = autochessOwnSkillTexts(band);
    final bonds = [
      for (final id in band.relatedBondIds)
        if (season.bondById(id) case final bond?) bond,
    ];
    final modes = [
      for (final mode in season.modes)
        if (band.modeIds.contains(mode.id)) mode,
    ];

    return GuideSheet(
      title: band.name,
      season: season,
      i18n: i18n,
      pills: [
        RdPill(label: i18n.t('autochess.strategy.hp', {'count': band.totalHp})),
      ],
      children: [
        GuideText(band.text),
        if (skills.length == 1 && ownTexts.isEmpty) ...[
          // The text above is the skill's.
          if (_factsOf(i18n, skills.single) case final facts
              when facts.isNotEmpty) ...[
            const SizedBox(height: 10),
            GuideNote(facts),
          ],
        ] else if (skills.isNotEmpty)
          GuideBlock(
            title: i18n.t(
              skills.length == 1
                  ? 'autochess.strategy.skill'
                  : 'autochess.strategy.stages',
            ),
            children: [
              for (final (index, skill) in skills.indexed)
                _Stage(
                  number: skills.length == 1 ? null : index + 1,
                  skill: skill,
                  i18n: i18n,
                ),
            ],
          ),
        GuideBlock(
          title: i18n.t('autochess.strategy.modes'),
          children: [
            GuideNote(
              modes.length == season.modes.length
                  ? i18n.t('autochess.strategy.allModes')
                  : autochessModeNames(i18n, season, modes),
            ),
          ],
        ),
        if (bonds.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.strategy.bonds'),
            children: [
              GuideLinkGrid(
                children: [
                  for (final bond in bonds)
                    GuideLink(
                      key: ValueKey('autochess-strategy-bond-${bond.id}'),
                      label: bond.name,
                      note: i18n.t('autochess.bond.kind.${bond.kind.name}'),
                      onTap: () =>
                          open(autochessBondPath(season.info.id, bond.id)),
                    ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}

/// Kind, cost and uses of a skill on one line, as far as the table has them.
String _factsOf(NexusI18n i18n, AutochessBandSkill skill) => [
      if (_skillKinds.contains(skill.kind))
        i18n.t('autochess.skill.kind.${skill.kind}'),
      if (skill.cost > 0) i18n.t('autochess.skill.cost', {'count': skill.cost}),
      if (autochessSkillUses(i18n, skill) case final uses?) uses,
    ].join(' · ');

const _skillKinds = {'ACTIVE', 'PASSIVE', 'NONE'};

class _Stage extends StatelessWidget {
  const _Stage({
    required this.number,
    required this.skill,
    required this.i18n,
  });

  final int? number;
  final AutochessBandSkill skill;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final facts = _factsOf(i18n, skill);
    return RdInset(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (number != null || facts.isNotEmpty) ...[
            Text(
              [if (number != null) '$number', if (facts.isNotEmpty) facts]
                  .join(' · '),
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: RdColors.text2,
              ),
            ),
            const SizedBox(height: 6),
          ],
          GuideText(skill.text, style: GuideText.smallStyle),
        ],
      ),
    );
  }
}
