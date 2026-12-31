import 'package:flutter/material.dart';

import '../../domain/operator.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'sections/operator_related_block.dart';

/// What the operator page says between its header and its tabs: the switch
/// between the classes of one operator, why an operator has no buttons, and
/// the links to other versions.

/// The switch between an operator and its forms (Amiya's three classes).
/// Under it, for a form, what has to be cleared before it can be used.
class OperatorClassSwitch extends StatelessWidget {
  const OperatorClassSwitch({
    required this.classes,
    required this.selected,
    required this.i18n,
    required this.compact,
    required this.onSelect,
    this.unlockStages = const [],
    this.onStageTap,
    super.key,
  });

  /// The operator first, then its forms: id and raw profession.
  final List<(String id, String profession)> classes;
  final String selected;
  final NexusI18n i18n;
  final bool compact;
  final ValueChanged<String> onSelect;

  /// The stages that unlock the shown form: id and code.
  final List<(String id, String code)> unlockStages;
  final ValueChanged<String>? onStageTap;

  @override
  Widget build(BuildContext context) {
    final title = i18n.t('rd.operators.detail2.forms.title');
    final onStageTap = this.onStageTap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 12, color: RdColors.text3),
        ),
        RdSegmented<String>(
          key: const ValueKey('operator-class-switch'),
          semanticLabel: title,
          height: compact ? 44 : 40,
          selected: selected,
          segments: [
            for (final (id, profession) in classes)
              RdSegment(id, i18n.profession(profession)),
          ],
          onChanged: (id) {
            if (id != selected) {
              onSelect(id);
            }
          },
        ),
        for (final (id, code) in unlockStages)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RdChip(
              key: ValueKey('operator-form-unlock-$id'),
              label: i18n.t('rd.operators.detail2.forms.unlock', {
                'code': code,
              }),
              height: compact ? 40 : 32,
              leading: const Icon(
                Icons.lock_open_outlined,
                size: 14,
                color: RdColors.text2,
              ),
              onPressed: onStageTap == null ? null : () => onStageTap(id),
            ),
          ),
      ],
    );
  }
}

/// Says that nobody can obtain the operator, and that its page therefore
/// lacks the buttons of the others.
class OperatorReserveNote extends StatelessWidget {
  const OperatorReserveNote({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return RdInset.section(
      key: const ValueKey('operator-reserve-note'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline, size: 18, color: RdColors.text3),
          ),
          Expanded(
            child: Text(
              i18n.t('rd.operators.detail2.reserve.note'),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                color: RdColors.text2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Links to the other versions of an operator, with rarity and class.
class OperatorVersionLinks extends StatelessWidget {
  const OperatorVersionLinks({
    required this.operators,
    required this.i18n,
    required this.onSelect,
    super.key,
  });

  final List<OperatorSummary> operators;
  final NexusI18n i18n;
  final ValueChanged<OperatorSummary> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('operator-versions'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          i18n.t('rd.operators.detail2.versions.title'),
          style: const TextStyle(fontSize: 12, color: RdColors.text3),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final operator in operators)
              OperatorLinkCard(
                key: ValueKey('operator-version-${operator.id}'),
                operator: operator,
                i18n: i18n,
                showClass: true,
                onTap: () => onSelect(operator),
              ),
          ],
        ),
      ],
    );
  }
}

/// A pack could not be loaded: versions, classes or modules may be missing.
class OperatorExtrasFailed extends StatelessWidget {
  const OperatorExtrasFailed({
    required this.i18n,
    required this.onRetry,
    super.key,
  });

  final NexusI18n i18n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      key: const ValueKey('operator-extras-failed'),
      spacing: 12,
      children: [
        Expanded(
          child: Text(
            i18n.t('rd.operators.detail2.extras.failed'),
            style: RdText.small,
          ),
        ),
        RdButton(
          key: const ValueKey('operator-extras-retry'),
          label: i18n.t('kit.retry'),
          variant: RdButtonVariant.tonal,
          onPressed: onRetry,
        ),
      ],
    );
  }
}
