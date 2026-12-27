import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/packs/autochess.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../enemies/enemies_tool.dart';
import '../../enemies/enemy_providers.dart';
import '../../enemies/enemy_widgets.dart';
import 'guide_filter.dart';
import 'guide_labels.dart';
import 'guide_widgets.dart';

/// The modes of a season by how they are played: as cards where the tables
/// say what each is like, else (act3, twenty levels) one row each with the
/// numbers they differ in.
class InfoModes extends ConsumerWidget {
  const InfoModes({required this.season, super.key});

  final AutochessSeason season;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final hasEffects = season.modes.any((mode) => mode.effects.isNotEmpty);
    final byType = <AutochessModeType, List<AutochessMode>>{};
    for (final mode in season.modes) {
      (byType[mode.type] ??= []).add(mode);
    }
    return RdCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RdHeading(i18n.t('autochess.info.modes')),
          for (final MapEntry(key: type, value: modes) in byType.entries) ...[
            const SizedBox(height: 14),
            Text(
              autochessModeTypeLabel(i18n, type),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RdColors.text2,
              ),
            ),
            const SizedBox(height: 8),
            if (hasEffects)
              RdAutoGrid(
                minTileWidth: 230,
                equalHeight: true,
                gap: 8,
                children: [
                  for (final mode in modes)
                    _ModeCard(
                      mode: mode,
                      i18n: i18n,
                      onTap: () => _showModeSheet(context, season, mode),
                    ),
                ],
              )
            else
              for (final mode in modes)
                _ModeRow(
                  mode: mode,
                  i18n: i18n,
                  onTap: () => _showModeSheet(context, season, mode),
                ),
          ],
        ],
      ),
    );
  }
}

const _nameStyle = TextStyle(
  fontSize: 14,
  height: 1.35,
  fontWeight: FontWeight.w600,
  color: RdColors.text,
);

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.i18n,
    required this.onTap,
  });

  final AutochessMode mode;
  final NexusI18n i18n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          key: ValueKey('autochess-mode-${mode.id}'),
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.inner),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.inner),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mode.name, style: _nameStyle),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (mode.code.isNotEmpty) mode.code,
                      i18n.t(
                        'autochess.mode.rounds',
                        {'count': mode.rounds.length},
                      ),
                    ].join(' · '),
                    style: RdText.small,
                  ),
                  if (mode.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    GuideText(mode.description, style: GuideText.smallStyle),
                  ],
                  for (final line in mode.effects)
                    GuideBullet(autochessEffectLine(line)),
                ],
              ),
            ),
          ),
        ),
      );
}

class _ModeRow extends StatelessWidget {
  const _ModeRow({
    required this.mode,
    required this.i18n,
    required this.onTap,
  });

  final AutochessMode mode;
  final NexusI18n i18n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final off = mode.inactiveEnemyIds.length;
    final facts = Text(
      [
        i18n.t('autochess.mode.rounds', {'count': mode.rounds.length}),
        i18n.t('autochess.mode.bonds', {'count': mode.bondIds.length}),
        if (off > 0) i18n.t('autochess.mode.enemiesOff', {'count': off}),
      ].join(' · '),
      style: RdText.small.copyWith(height: 1.45),
    );
    final name = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: mode.name, style: _nameStyle),
          if (mode.code.isNotEmpty)
            TextSpan(text: '  ${mode.code}', style: RdText.small),
        ],
      ),
    );
    final isWide = context.rdLayout != RdLayout.compact;
    return Semantics(
      button: true,
      child: Material(
        key: ValueKey('autochess-mode-${mode.id}'),
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: RdColors.line)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Text(
                    mode.difficultyText,
                    style: RdText.mono(
                      fontSize: 14,
                      color: RdColors.gold,
                    ),
                  ),
                ),
                if (isWide) ...[
                  Expanded(flex: 2, child: name),
                  const SizedBox(width: 12),
                  Expanded(flex: 3, child: facts),
                ] else
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [name, facts],
                    ),
                  ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: RdColors.text3,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showModeSheet(
  BuildContext context,
  AutochessSeason season,
  AutochessMode mode,
) =>
    showGuideSheet(
      context,
      builder: (_) => _ModeSheet(season: season, mode: mode),
    );

class _ModeSheet extends ConsumerWidget {
  const _ModeSheet({required this.season, required this.mode});

  final AutochessSeason season;
  final AutochessMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    void open(String location) => Navigator.of(context).pop(location);
    final codex = ref.watch(enemyCodexProvider).valueOrNull;
    final off = mode.inactiveEnemyIds;
    final missing = [
      for (final bond in season.bonds)
        if (mode.bondIds.isNotEmpty && !mode.bondIds.contains(bond.id)) bond,
    ];
    final bossRounds = [
      for (final round in mode.rounds)
        if (round.battles.any((battle) => battle.bossId != null)) round.number,
    ];
    final factor = mode.factor;

    return GuideSheet(
      title: mode.name,
      season: season,
      i18n: i18n,
      pills: [
        if (mode.code.isNotEmpty) RdPill(label: mode.code),
        Text(autochessModeTypeLabel(i18n, mode.type), style: RdText.small),
      ],
      children: [
        if (mode.description.isNotEmpty) GuideText(mode.description),
        for (final line in mode.effects) GuideBullet(autochessEffectLine(line)),
        if (mode.unlockText.isNotEmpty) ...[
          const SizedBox(height: 10),
          GuideNote('${i18n.t('autochess.mode.unlock')}: ${mode.unlockText}'),
        ],
        const SizedBox(height: 14),
        RdAutoGrid(
          minTileWidth: 130,
          gap: 8,
          children: [
            if (mode.difficultyText.isNotEmpty)
              GuideFact(
                label: i18n.t('autochess.mode.difficulty'),
                value: mode.difficultyText,
              ),
            GuideFact(
              label: i18n.t('autochess.mode.roundCount'),
              value: '${mode.rounds.length}',
            ),
            GuideFact(
              label: i18n.t('autochess.page.bonds'),
              value: '${mode.bondIds.length}',
            ),
            GuideFact(
              label: i18n.t('autochess.mode.enemiesOffLabel'),
              value: '${off.length}',
            ),
          ],
        ),
        if (bossRounds.isNotEmpty) ...[
          const SizedBox(height: 10),
          GuideNote(
            i18n.t(
              'autochess.mode.bossRounds',
              {'rounds': bossRounds.join(', ')},
            ),
          ),
        ],
        if (factor != null && factor > 0) ...[
          const SizedBox(height: 12),
          GuideReadingNote(
            text: i18n.t(
              'autochess.mode.factor',
              {'factor': autochessValue(factor, percent: false)},
            ),
            i18n: i18n,
          ),
        ],
        if (mode.shopLevels.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.mode.shop'),
            children: [
              GuideTable(
                header: [
                  i18n.t('autochess.mode.shop.level'),
                  i18n.t('autochess.page.operators'),
                  i18n.t('autochess.mode.shop.items'),
                  i18n.t('autochess.mode.shop.upgrade'),
                ],
                rows: [
                  for (final level in mode.shopLevels)
                    [
                      Text('${level.level}'),
                      Text('${level.pieceCount}'),
                      Text('${level.itemCount}'),
                      Text(
                        level.upgradePrice == 0 ? '–' : '${level.upgradePrice}',
                      ),
                    ],
                ],
              ),
              GuideNote(i18n.t('autochess.mode.shop.note')),
            ],
          ),
        if (missing.isNotEmpty)
          GuideBlock(
            title: i18n.t('autochess.mode.bondsMissing'),
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final bond in missing)
                    RdChip(
                      label: bond.name,
                      onPressed: () =>
                          open(autochessBondPath(season.info.id, bond.id)),
                    ),
                ],
              ),
            ],
          ),
        // Their names are in the region's archive, once that is loaded.
        if (off.isNotEmpty && codex != null)
          GuideBlock(
            title: i18n.t('autochess.mode.enemiesOffLabel'),
            children: [
              GuideLinkGrid(
                minTileWidth: 200,
                children: [
                  for (final id in off)
                    if (codex[id] case final enemy?)
                      GuideLink(
                        key: ValueKey('autochess-enemy-$id'),
                        leading: EnemyPortrait(enemyId: id, size: 32),
                        label: enemy.name,
                        onTap: () => open(enemyPath(id)),
                      ),
                ],
              ),
              if (off.where((id) => codex[id] == null).length case final count
                  when count > 0)
                GuideNote(
                  i18n.t('autochess.mode.enemiesUnknown', {'count': count}),
                ),
            ],
          ),
      ],
    );
  }
}
