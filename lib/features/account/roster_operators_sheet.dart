import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart' show UnreleasedBadge;
import 'account_widgets.dart';
import 'roster.dart';

/// The operators behind a number of the account page, with their training. A
/// tap opens the operator over the page below. [unreleased] is the text of the
/// badge when [title] names something only unreleased operators have.
Future<void> showRosterOperatorsSheet(
  BuildContext context, {
  required NexusI18n i18n,
  required String title,
  required List<RosterOperator> operators,
  String? unreleased,
}) async {
  final sorted = sortedByTraining(operators);
  final picked = await showRdSheet<String>(
    context: context,
    builder: (context) => RdSheetFrame(
      title: title,
      closeLabel: i18n.t('common.close'),
      scrollable: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (unreleased != null) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: UnreleasedBadge(label: unreleased),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            i18n.t('account.tiles.count', {'count': sorted.length}),
            style: RdText.secondary,
          ),
          const SizedBox(height: 10),
          if (sorted.isEmpty)
            Text(i18n.t('account.tiles.none'), style: RdText.muted)
          else
            Flexible(
              child: ListView.separated(
                key: const Key('roster-operators'),
                shrinkWrap: true,
                itemCount: sorted.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (context, index) => RosterOperatorTile(
                  key: ValueKey('roster-operator-${sorted[index].detail.id}'),
                  operator: sorted[index],
                  i18n: i18n,
                  onTap: () =>
                      Navigator.of(context).pop(sorted[index].detail.id),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  if (picked != null && context.mounted) {
    await context.push('/operators/${Uri.encodeComponent(picked)}');
  }
}

/// Highest rarity first, then the furthest trained; the newest first among
/// equals.
List<RosterOperator> sortedByTraining(List<RosterOperator> operators) {
  int compare(RosterOperator left, RosterOperator right) {
    for (final value in <int Function(RosterOperator)>[
      (operator) => operator.detail.rarity,
      (operator) => operator.training?.elite ?? -1,
      (operator) => operator.training?.level ?? 0,
      (operator) => operator.training?.potential ?? 0,
    ]) {
      final byValue = value(right).compareTo(value(left));
      if (byValue != 0) {
        return byValue;
      }
    }
    return 0;
  }

  // List.sort is not stable.
  final indexed = operators.indexed.toList()
    ..sort((left, right) {
      final byTraining = compare(left.$2, right.$2);
      return byTraining != 0 ? byTraining : left.$1.compareTo(right.$1);
    });
  return [for (final (_, operator) in indexed) operator];
}
