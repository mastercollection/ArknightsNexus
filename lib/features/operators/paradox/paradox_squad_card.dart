import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/operator.dart';
import '../../../domain/stage.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../stories/stories_providers.dart' show storyOperatorsProvider;
import 'operator_extras_providers.dart';

/// How many operators show on a phone before "show all": the map is below
/// them. Our own number; most squads have three or fewer, the largest nine.
const _shownOnPhone = 3;

/// The operators a Paradox Simulation is played with, above its map. The
/// level gives all of them, which the unit limit of the stage view does not
/// say. Nothing while the level cannot be read: the stage view says that.
class ParadoxSquadCard extends ConsumerStatefulWidget {
  const ParadoxSquadCard({required this.operatorId, super.key});

  /// Whose simulation it is.
  final String operatorId;

  @override
  ConsumerState<ParadoxSquadCard> createState() => _ParadoxSquadCardState();
}

class _ParadoxSquadCardState extends ConsumerState<ParadoxSquadCard> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final load = ref.watch(paradoxSquadProvider(widget.operatorId));
    final squad = load.valueOrNull;
    if (squad == null) {
      return load.isLoading
          ? const RdSkeleton(
              height: 148,
              radius: RdRadii.card,
              color: RdColors.surface2,
            )
          : const SizedBox.shrink();
    }
    if (squad.isEmpty) {
      return const SizedBox.shrink();
    }
    final compact = context.rdLayout == RdLayout.compact;
    final operators = ref.watch(storyOperatorsProvider).valueOrNull?.byId ??
        const <String, OperatorDetail>{};
    final more = compact && squad.length > _shownOnPhone;
    // The squad lists these last, so a cut list would hardly mention them.
    final hidden = squad.where((member) => member.hidden).length;
    final placed = squad
        .where((member) => !member.hidden && member.placedAt != null)
        .length;
    return RdCard(
      padding: EdgeInsets.all(compact ? 14 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          RdHeading(
            i18n.t(
              'rd.operators.detail2.paradox.squad.title',
              {'count': squad.length},
            ),
            description: i18n.t('rd.operators.detail2.paradox.squad.note'),
          ),
          RdAutoGrid(
            minTileWidth: 300,
            gap: 8,
            equalHeight: true,
            children: [
              for (final member
                  in more && !_all ? squad.take(_shownOnPhone) : squad)
                _MemberTile(
                  member: member,
                  operator: operators[member.operatorId],
                  i18n: i18n,
                ),
            ],
          ),
          if (more && !_all && placed + hidden > 0)
            Text(
              [
                if (placed > 0)
                  i18n.t(
                    'rd.operators.detail2.paradox.squad.placedCount',
                    {'count': placed},
                  ),
                if (hidden > 0)
                  i18n.t(
                    'rd.operators.detail2.paradox.squad.hiddenCount',
                    {'count': hidden},
                  ),
              ].join(' · '),
              style: RdText.small,
            ),
          if (more)
            RdButton(
              key: const ValueKey('paradox-squad-all'),
              label: _all
                  ? i18n.t('rd.operators.detail2.paradox.squad.showLess')
                  : i18n.t(
                      'rd.operators.detail2.paradox.squad.showAll',
                      {'count': squad.length},
                    ),
              onPressed: () => setState(() => _all = !_all),
            ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.operator,
    required this.i18n,
  });

  final StageSquadMember member;

  /// Null while the region's data is not read, or lacks the operator.
  final OperatorDetail? operator;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    String t(String key, Map<String, Object?> params) =>
        i18n.t('rd.operators.detail2.paradox.squad.$key', params);
    final operator = this.operator;
    final name = operator?.name ?? member.operatorId;
    final skill = _skill(t);
    final place = member.hidden
        ? t('hidden', const {})
        : switch (member.placedAt) {
            final position? => t('placed', {
                'row': position.row + 1,
                'column': position.col + 1,
              }),
            null => null,
          };
    return Semantics(
      button: operator != null,
      child: Material(
        key: ValueKey('paradox-member-${member.operatorId}'),
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: operator == null
              ? null
              : () => context.push(
                    '/operators/${Uri.encodeComponent(member.operatorId)}',
                  ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                ExcludeSemantics(
                  child: RdPortrait(
                    charId: member.operatorId,
                    name: name,
                    size: 44,
                    radius: RdRadii.chip,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 14,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              color: RdColors.text,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 4,
                            children: [
                              if (rdEliteAsset(member.elite) != null)
                                RdEliteIcon(member.elite, size: 16),
                              Text(
                                'Lv.${member.level}',
                                style: RdText.mono(
                                  fontSize: 12,
                                  color: RdColors.text2,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (skill != null) Text(skill, style: _lineStyle),
                      for (final MapEntry(key: id, value: stage)
                          in member.modules.entries)
                        Text(
                          _module(t, id, stage),
                          style: _lineStyle,
                        ),
                      if (place != null)
                        Text(
                          place,
                          style: _lineStyle.copyWith(
                            color: member.hidden
                                ? RdColors.warningText
                                : RdColors.success,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// `Module · Nine Lives · Stage 3`.
  String _module(
    String Function(String, Map<String, Object?>) t,
    String id,
    int stage,
  ) {
    return [
      t('module', const {}),
      ...?operator?.modules
          .where((module) => module.uniEquipId == id)
          .take(1)
          .map((module) => module.uniEquipName),
      t('moduleStage', {'stage': stage}),
    ].join(' · ');
  }

  /// `Skill 2 · Trap Magic · Mastery 3`; null for an operator without one.
  String? _skill(String Function(String, Map<String, Object?>) t) {
    final index = member.skillIndex;
    if (index == null) {
      return null;
    }
    final skills = operator?.skills ?? const <OperatorSkill>[];
    final level = member.skillLevel;
    return [
      t('skill', {'index': index + 1}),
      if (index < skills.length) skills[index].name,
      level <= 7
          ? 'Lv.$level'
          : i18n.t('rd.operators.detail.mastery', {'value': level - 7}),
    ].join(' · ');
  }
}

const _lineStyle = TextStyle(
  fontSize: 12,
  height: 1.35,
  color: RdColors.text2,
);
