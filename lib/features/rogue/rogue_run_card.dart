import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/rogue_guide.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'rogue_providers.dart';
import 'rogue_run.dart';
import 'rogue_tool.dart';
import 'rogue_widgets.dart';

/// The run that is being played: how many collectibles are marked, the switch
/// that shows only them, what they change about the bosses, and the button
/// that starts over.
class RogueRunCard extends ConsumerWidget {
  const RogueRunCard({required this.topicId, required this.guide, super.key});

  final String topicId;
  final RogueGuide guide;

  Future<void> _startOver(BuildContext context, WidgetRef ref) async {
    final i18n = ref.read(i18nProvider);
    final run = ref.read(rogueRunProvider);
    final confirmed = await showRdSheet<bool>(
      context: context,
      builder: (context) => RdSheetFrame(
        title: i18n.t('rogue.run.new'),
        closeLabel: i18n.t('kit.viewer.close'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              i18n.t(
                'rogue.run.newText',
                {'count': run.heldIn(topicId).length},
              ),
              style: RdText.secondary.copyWith(height: 1.5),
            ),
            const SizedBox(height: 16),
            RdButton(
              key: const ValueKey('rogue-run-clear'),
              label: i18n.t('rogue.run.clear'),
              variant: RdButtonVariant.danger,
              expand: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (confirmed ?? false) {
      run.startNewRun(topicId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final run = ref.watch(rogueRunProvider);
    final held = run.heldIn(topicId);
    // The guide leaves out what the "include unreleased" preference hides.
    final shown = guide.relics.where((relic) => held.contains(relic.id)).length;
    final provider = rogueRelicFilterProvider(topicId);
    final heldOnly = ref.watch(provider.select((filter) => filter.heldOnly));
    final changes = rogueBossChanges(guide, held);
    return RdCard.tile(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                i18n.t('rogue.run.count', {'count': shown}),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: RdColors.text,
                ),
              ),
              RdChip(
                key: const ValueKey('rogue-held-only'),
                label: i18n.t('rogue.run.heldOnly'),
                selected: heldOnly,
                height: 40,
                onPressed: () {
                  final notifier = ref.read(provider.notifier);
                  notifier.state = notifier.state.copyWith(heldOnly: !heldOnly);
                },
              ),
              RdButton(
                key: const ValueKey('rogue-run-new'),
                label: i18n.t('rogue.run.new'),
                icon: Icons.restart_alt,
                variant: RdButtonVariant.ghost,
                height: 40,
                onPressed: held.isEmpty ? null : () => _startOver(context, ref),
              ),
            ],
          ),
          if (held.isEmpty) ...[
            const SizedBox(height: 8),
            Text(i18n.t('rogue.run.hint'), style: RdText.small),
          ],
          if (held.length > shown) ...[
            const SizedBox(height: 8),
            Text(
              i18n.t('rogue.run.hidden', {'count': held.length - shown}),
              style: RdText.small.copyWith(height: 1.5),
            ),
          ],
          if (changes.isNotEmpty) ...[
            const SizedBox(height: 14),
            RdHeading(i18n.t('rogue.run.bosses'), fontSize: 14),
            const SizedBox(height: 8),
            RdAutoGrid(
              minTileWidth: 280,
              gap: 8,
              children: [
                for (final change in changes)
                  RogueLink(
                    key: ValueKey(
                      'rogue-run-swap-${change.from}-${change.to}',
                    ),
                    leading: const Icon(
                      Icons.swap_horiz,
                      size: 18,
                      color: RdColors.text2,
                    ),
                    label: guide.operation(change.to)?.name ?? change.to,
                    badge: RogueUnreleasedBadge.inLine(
                      i18n,
                      guide.operation(change.to)?.unreleasedSource,
                    ),
                    note: '${i18n.t('rogue.swap.from', {
                          'name':
                              guide.operation(change.from)?.name ?? change.from,
                        })}\n'
                        '${change.relics.map((relic) => relic.name).join(', ')}',
                    onTap: () =>
                        context.push(rogueOperationPath(topicId, change.to)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Marks a collectible as held in the current run.
class RogueHeldButton extends StatelessWidget {
  const RogueHeldButton({
    required this.relic,
    required this.isHeld,
    required this.i18n,
    required this.onPressed,
    super.key,
  });

  final RogueRelic relic;
  final bool isHeld;
  final NexusI18n i18n;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => RdIconButton(
        icon: isHeld ? Icons.check_circle : Icons.add_circle_outline,
        tooltip: i18n.t(
          isHeld ? 'rogue.run.unmark' : 'rogue.run.mark',
          {'name': relic.name},
        ),
        filled: false,
        toggled: isHeld,
        iconColor: isHeld ? RdColors.accentText : RdColors.text3,
        onPressed: onPressed,
      );
}
