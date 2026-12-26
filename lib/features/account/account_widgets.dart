import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show NexusMessageType, showNexusMessage;
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart';
import 'roster.dart';

/// Widest the content of the page gets on a PC.
const accountPageWidth = 1120.0;

/// Card of the account page: a heading, an optional line below it and the
/// content.
class AccountCard extends StatelessWidget {
  const AccountCard({
    required this.compact,
    required this.children,
    this.title,
    this.description,
    this.trailing,
    super.key,
  });

  final bool compact;
  final String? title;
  final String? description;

  /// Beside the heading.
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final description = this.description;
    return RdCard(
      padding: EdgeInsets.all(compact ? 16 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: RdText.sectionTitle),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
            if (description != null) ...[
              const SizedBox(height: 4),
              Text(description, style: RdText.caption),
            ],
            SizedBox(height: compact ? 10 : 12),
          ],
          ...children,
        ],
      ),
    );
  }
}

/// A small label over a number.
class AccountFigure extends StatelessWidget {
  const AccountFigure({
    required this.label,
    required this.value,
    this.detail,
    super.key,
  });

  final String label;
  final String value;

  /// After the number, smaller (`/ 134`).
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: RdColors.inner,
        borderRadius: BorderRadius.circular(RdRadii.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: RdText.small,
          ),
          const SizedBox(height: 2),
          Text.rich(
            TextSpan(
              text: value,
              children: [
                if (detail != null)
                  TextSpan(
                    text: ' $detail',
                    style: RdText.mono(fontSize: 12, color: RdColors.text3),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: RdText.mono(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// How many of the 6-star operators are owned, as a ring.
class SixStarRing extends StatelessWidget {
  const SixStarRing({
    required this.owned,
    required this.total,
    required this.label,
    this.size = 84,
    super.key,
  });

  final int owned;
  final int total;

  /// Below the ring; read together with the numbers.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label $owned / $total',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            painter: _RingPainter(total == 0 ? 0 : owned / total),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: FittedBox(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$owned',
                        style: RdText.mono(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '/ $total',
                        style: RdText.mono(
                          fontSize: 11,
                          color: RdColors.text3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, style: RdText.small),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.share);

  final double share;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 7.0;
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = RdColors.surface3;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint);
    if (share > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * share.clamp(0, 1),
        false,
        paint
          ..color = RdColors.rarity
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) => share != oldDelegate.share;
}

/// Text field in the redesign's control style (like [RdSearchField]).
class AccountTextField extends StatelessWidget {
  const AccountTextField({
    required this.controller,
    required this.height,
    required this.hint,
    required this.onSubmitted,
    this.keyboardType,
    this.autofillHints,
    this.enabled = true,
    this.semanticLabel,
    super.key,
  });

  final TextEditingController controller;
  final double height;
  final String hint;
  final TextInputType? keyboardType;
  final List<String>? autofillHints;
  final bool enabled;
  final String? semanticLabel;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: enabled ? RdColors.field : RdColors.surface2,
        borderRadius: BorderRadius.circular(RdRadii.control),
        border: Border.all(color: RdColors.border),
      ),
      child: Semantics(
        label: semanticLabel,
        child: TextField(
          controller: controller,
          enabled: enabled,
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          autocorrect: false,
          onSubmitted: onSubmitted,
          style: const TextStyle(fontSize: 15, color: RdColors.text),
          cursorColor: RdColors.accent,
          decoration: InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            hintText: hint,
            hintMaxLines: 1,
            hintStyle: const TextStyle(fontSize: 15, color: RdColors.text3),
          ),
        ),
      ),
    );
  }
}

/// Copies [text] and says [done]. When the clipboard refuses (some browsers
/// do), the text is shown for copying by hand.
Future<void> copyAccountText(
  BuildContext context,
  NexusI18n i18n,
  String text, {
  required String done,
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      showNexusMessage(context, done, type: NexusMessageType.success);
    }
  } catch (_) {
    if (context.mounted) {
      await showRdSheet<void>(
        context: context,
        builder: (context) => RdSheetFrame(
          title: i18n.t('account.copy.manual'),
          closeLabel: i18n.t('common.close'),
          child: SelectableText(
            text,
            key: const Key('account-copy-manual'),
            style: RdText.mono(fontSize: 13),
          ),
        ),
      );
    }
  }
}

/// `잠재 6`: the game counts potential from 1, the data from 0.
String potentialLabel(NexusI18n i18n, int potential) =>
    i18n.t('account.operator.potential', {'value': potential + 1});

/// One owned operator with its training: elite and level, potential,
/// masteries and modules.
class RosterOperatorTile extends StatelessWidget {
  const RosterOperatorTile({
    required this.operator,
    required this.i18n,
    required this.onTap,
    super.key,
  });

  /// Height at the normal text size.
  static const height = 72.0;

  final RosterOperator operator;
  final NexusI18n i18n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final detail = operator.detail;
    final training = operator.training;
    final source = detail.unreleasedSource;
    return Semantics(
      button: true,
      child: Material(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.inner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                RdPortrait(
                  charId: detail.id,
                  name: detail.name,
                  size: 48,
                  radius: RdRadii.control,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            '${detail.rarity}★',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: RdColors.rarity,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              detail.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: RdColors.text,
                              ),
                            ),
                          ),
                          if (source != null) ...[
                            const SizedBox(width: 6),
                            UnreleasedBadge(
                              label: unreleasedLabel(i18n, source),
                              small: true,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      if (training == null)
                        Text(i18n.t('account.notOwned'), style: RdText.small)
                      else
                        _Training(operator: operator, i18n: i18n),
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
}

class _Training extends StatelessWidget {
  const _Training({required this.operator, required this.i18n});

  final RosterOperator operator;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final training = operator.training!;
    final mastered = [
      for (final mastery in operator.masteries)
        if (mastery > 0) mastery,
    ]..sort((left, right) => right.compareTo(left));
    // One line on a phone; what does not fit is cut off at the end.
    return ClipRect(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        child: Row(
          children: [
            RdEliteIcon(training.elite, size: 16),
            const SizedBox(width: 4),
            Text('Lv.${training.level}', style: RdText.mono(fontSize: 12)),
            const SizedBox(width: 8),
            Text(potentialLabel(i18n, training.potential), style: RdText.small),
            if (mastered.isNotEmpty) ...[
              const SizedBox(width: 8),
              for (final mastery in mastered)
                RdMasteryIcon(
                  mastery + 7,
                  size: 16,
                  semanticLabel: i18n.t(
                    'rd.operators.detail.mastery',
                    {'value': mastery},
                  ),
                ),
            ],
            for (final MapEntry(key: module, value: stage)
                in operator.unlocked.entries) ...[
              const SizedBox(width: 6),
              RdPill(
                label: module.typeName2.isEmpty
                    ? '$stage'
                    : '${module.typeName2}·$stage',
                color: RdColors.accentSoft,
                textColor: RdColors.accentText,
                fontSize: 11,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens and closes the rest of a long list.
class ShowAllButton extends StatelessWidget {
  const ShowAllButton({
    required this.i18n,
    required this.compact,
    required this.open,
    required this.count,
    required this.onPressed,
    super.key,
  });

  final NexusI18n i18n;
  final bool compact;
  final bool open;

  /// Entries of the whole list.
  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return RdButton(
      label: open
          ? i18n.t('account.showLess')
          : i18n.t('account.showAll', {'count': count}),
      icon: open ? Icons.expand_less : Icons.expand_more,
      variant: RdButtonVariant.ghost,
      height: compact ? 44 : 36,
      expand: true,
      onPressed: onPressed,
    );
  }
}

/// Stands in for what needs the region's data when there is none (a first
/// start offline).
class NoRegionDataPanel extends StatelessWidget {
  const NoRegionDataPanel({
    required this.i18n,
    required this.onRetry,
    super.key,
  });

  final NexusI18n i18n;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return RdStatePanel(
      kind: RdStateKind.empty,
      title: i18n.t('account.noData'),
      action: RdButton(label: i18n.t('kit.retry'), onPressed: onRetry),
    );
  }
}
