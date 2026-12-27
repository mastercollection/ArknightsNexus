import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/item.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/plan_cost_service.dart';
import '../../ui/nexus_media.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart' show UnreleasedBadge;
import '../shared/number_format.dart';
import 'plan_labels.dart';

export '../shared/number_format.dart' show formatPlanNumber;

/// Plan-page roles of the palette-A tokens.
class PlanColors {
  const PlanColors._();

  /// Shortage counts.
  static const shortage = RdColors.dangerText;

  /// Validation messages.
  static const validation = RdColors.dangerText;
  static const validationFill = RdColors.dangerFill;
  static const validationBorder = RdColors.dangerLine;

  /// Removal (selection mode) colours.
  static const dangerBorder = RdColors.dangerLine;
  static const dangerFill = RdColors.dangerFill;
  static const dangerText = RdColors.dangerText;
  static const pendingFill = RdColors.dangerFill;
  static const pendingBorder = RdColors.dangerLine;

  /// Muted footnote / separator colour.
  static const faint = RdColors.text3;

  /// Error toast.
  static const toastFill = RdColors.dangerSolid;

  /// Item icon outline tints by material tier (gold, violet, iris, green,
  /// then neutral), at 45–60% so the icon stays the focus.
  static Color tierTint(int tier) => switch (tier) {
        5 => const Color(0x99F2B544),
        4 => const Color(0x8CC39BFF),
        3 => const Color(0x807C8CFF),
        2 => const Color(0x734ADE9A),
        1 => RdColors.white20,
        _ => RdColors.border,
      };

  /// EXP (gold) and LMD (violet) resource icon outlines.
  static const expTint = Color(0x8CF2B544);
  static const lmdTint = Color(0x8CC39BFF);
}

/// `max(0, required - owned)`: owned counts come from the item inventory.
double planShortage(num required, int? owned) =>
    math.max(0, required.toDouble() - (owned ?? 0));

/// Skill levels 1-7 read `Lv.n`; 8-10 are masteries M1-M3.
String planSkillLevelLabel(int level) =>
    level <= 7 ? 'Lv.$level' : 'Rank ${level - 7}';

/// Material tier of an item rarity (`TIER_4` is 4); 0 without a number.
int planTierOf(String? rarity) {
  final matched = RegExp(r'\d+').firstMatch(rarity ?? '');
  return matched == null ? 0 : int.parse(matched.group(0)!);
}

/// Why a plan could not be counted, one sentence per issue, without
/// repeats (an aggregate reports an operator once per issue).
List<String> planIssueMessages(NexusI18n i18n, List<PlanIssue> issues) {
  final messages = <String>{};
  for (final issue in issues) {
    final params = {
      'name': issue.operatorName,
      'index': (issue.skillIndex ?? 0) + 1,
      'module': issue.moduleName ?? '',
    };
    messages.add(
      i18n.t(
        switch (issue.kind) {
          PlanIssueKind.level => 'rd.plan.issue.level',
          PlanIssueKind.skillLevel => 'rd.plan.issue.skillLevel',
          PlanIssueKind.mastery => 'rd.plan.issue.mastery',
          PlanIssueKind.module => 'rd.plan.issue.module',
        },
        params,
      ),
    );
  }
  return messages.toList();
}

/// Mastery badge images the user asked for wherever M1-M3 is shown.
String? rdMasteryAsset(int level) =>
    level >= 8 && level <= 10 ? 'assets/icons/skill/$level.png' : null;

bool _isCompact(BuildContext context) => context.rdLayout == RdLayout.compact;

/// Page body of a plan screen: the header stays pinned above the scrolling
/// content on phones and scrolls with it on wider layouts, as the canvas
/// draws it. [overlay] (the autosave error toast) floats above everything.
///
/// [side] stands beside the content and scrolls on its own, so it stays in
/// view; a caller gives it on wide windows only ([sideFits]).
class PlanPageFrame extends StatelessWidget {
  const PlanPageFrame({
    required this.header,
    required this.children,
    this.side,
    this.overlay,
    super.key,
  });

  static const sideWidth = 380.0;

  static bool sideFits(BuildContext context) =>
      context.rdLayout == RdLayout.expanded;

  final Widget header;
  final List<Widget> children;
  final Widget? side;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final padding = rdPagePadding(context);
    final gap = compact ? 12.0 : 18.0;
    final content = <Widget>[
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        children[i],
      ],
    ];

    final Widget body;
    if (compact) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(
            child: SingleChildScrollView(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: content,
              ),
            ),
          ),
        ],
      );
    } else {
      final side = this.side;
      final main = SingleChildScrollView(
        padding:
            side == null ? padding : padding.copyWith(right: padding.right / 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, SizedBox(height: gap), ...content],
        ),
      );
      body = side == null
          ? main
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: main),
                SizedBox(
                  width: sideWidth,
                  child: SingleChildScrollView(
                    padding: padding.copyWith(left: padding.left / 2),
                    child: side,
                  ),
                ),
              ],
            );
    }

    // A plain Scaffold only provides a ScaffoldMessenger target and text
    // selection; navigation chrome comes from the shell.
    return Scaffold(
      backgroundColor: RdColors.bg,
      body: Stack(
        children: [
          Positioned.fill(child: body),
          if (overlay != null) overlay!,
        ],
      ),
    );
  }
}

/// 44px accent-filled icon button (phone "add operator").
class PlanAccentIconButton extends StatelessWidget {
  const PlanAccentIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: RdColors.accent,
          borderRadius: BorderRadius.circular(RdRadii.control),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(icon, size: 22, color: RdColors.onAccent),
            ),
          ),
        ),
      ),
    );
  }
}

/// Star row (`★` x rarity) in the canvas gold.
class PlanStars extends StatelessWidget {
  const PlanStars({required this.rarity, this.fontSize = 10, super.key});

  final int rarity;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Text(
      '★' * math.max(0, rarity),
      maxLines: 1,
      softWrap: false,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: fontSize,
        height: 1,
        letterSpacing: fontSize * 0.04,
        color: RdColors.rarity,
        shadows: const [Shadow(color: RdColors.barrier, blurRadius: 4)],
      ),
    );
  }
}

enum PlanTileMode { open, pick, favorite }

/// Operator tile of the plan grid: portrait (stars overlay), name, and the
/// mode-specific decoration (removal checkbox, favorite badge + add hint).
/// An operator the region has not released carries the unreleased badge of
/// the operator list on its portrait.
class PlanOperatorTile extends StatelessWidget {
  const PlanOperatorTile({
    required this.operatorId,
    required this.name,
    required this.rarity,
    required this.mode,
    required this.onTap,
    required this.semanticLabel,
    this.pending = false,
    this.classLabel,
    this.footer,
    this.unreleasedSource,
    super.key,
  });

  final String operatorId;
  final String name;
  final int rarity;
  final PlanTileMode mode;
  final bool pending;
  final VoidCallback onTap;
  final String semanticLabel;

  /// `OperatorSummary.unreleasedSource`: the region whose data and name the
  /// tile shows, or null for a released operator.
  final String? unreleasedSource;

  /// The class of a form, which has the name of its base operator.
  final String? classLabel;

  /// "+ 플랜에 추가" under favorite tiles.
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final portrait = compact ? 76.0 : 84.0;
    final (Color fill, Color border) = switch (mode) {
      PlanTileMode.open => (RdColors.inner, RdColors.line2),
      PlanTileMode.favorite => (RdColors.inner, RdColors.accentLine),
      PlanTileMode.pick => pending
          ? (PlanColors.pendingFill, PlanColors.pendingBorder)
          : (RdColors.surface3, RdColors.border),
    };
    final radius = BorderRadius.circular(RdRadii.tile);

    Widget? badge;
    if (mode == PlanTileMode.pick) {
      badge = Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: pending ? RdColors.dangerSolid : RdColors.surface1,
          border: Border.all(
            color: pending ? RdColors.dangerLine : RdColors.border,
          ),
        ),
        child: Icon(
          Icons.check,
          size: 14,
          color: pending ? PlanColors.shortage : RdColors.text3,
        ),
      );
    } else if (mode == PlanTileMode.favorite) {
      badge = Container(
        width: compact ? 22 : 24,
        height: compact ? 22 : 24,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: RdColors.rarity,
        ),
        child: const Text(
          '★',
          style: TextStyle(fontSize: 12, color: RdColors.bg),
        ),
      );
    }

    return Semantics(
      button: true,
      selected: mode == PlanTileMode.pick ? pending : null,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: border),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(6, 10, 6, 12)
                : const EdgeInsets.fromLTRB(10, 14, 10, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    RdPortrait(
                      charId: classLabel == null
                          ? operatorId
                          : planFormPortraitId(operatorId),
                      name: name,
                      size: portrait,
                      radius: RdRadii.control,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: compact ? 3 : 4,
                      child: PlanStars(
                        rarity: rarity,
                        fontSize: compact ? 9 : 10,
                      ),
                    ),
                    if (badge != null)
                      Positioned(top: -6, right: -6, child: badge),
                    // Top left: the bottom edge has the stars, the top right
                    // corner the selection and favorite marks.
                    if (unreleasedSource case final source?)
                      Positioned(
                        top: -4,
                        left: -4,
                        child: UnreleasedBadge(
                          key: ValueKey('plan-unreleased-$operatorId'),
                          label: source.toUpperCase(),
                          small: true,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: compact ? 6 : 8),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 13 : 14,
                    fontWeight: FontWeight.w700,
                    color: RdColors.text,
                  ),
                ),
                if (classLabel case final label?) ...[
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RdText.caption,
                  ),
                ],
                if (footer != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    footer!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 11 : 12,
                      color: RdColors.link,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Real item icon in a tier-tinted outline; tapping opens the item page.
class PlanItemIconLink extends StatelessWidget {
  const PlanItemIconLink({
    required this.itemId,
    required this.name,
    required this.semanticLabel,
    required this.onTap,
    this.iconId,
    this.size = 48,
    this.tint = const Color(0x2EFFFFFF),
    super.key,
  });

  final String itemId;
  final String? iconId;
  final String name;
  final String semanticLabel;
  final VoidCallback? onTap;
  final double size;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.27);
    return Semantics(
      link: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: RdColors.portrait,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: tint),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: ItemIcon(
              itemId: itemId,
              iconId: iconId,
              name: name,
              size: size,
            ),
          ),
        ),
      ),
    );
  }
}

/// The icon of [item] in its tier's outline, without a tap of its own.
class PlanItemThumb extends StatelessWidget {
  const PlanItemThumb({required this.item, required this.size, super.key});

  final ItemEntry item;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: RdColors.portrait,
        borderRadius: BorderRadius.circular(size * 0.27),
        border: Border.all(
          color: PlanColors.tierTint(planTierOf(item.rarity)),
        ),
      ),
      child: ItemIcon(
        itemId: item.itemId,
        iconId: item.iconId,
        name: item.name,
        size: size,
      ),
    );
  }
}

/// EXP / LMD total with its item icon and the LMD shortage line.
class PlanResourceCard extends StatelessWidget {
  const PlanResourceCard({
    required this.label,
    required this.itemId,
    required this.itemName,
    required this.value,
    required this.linkLabel,
    required this.tint,
    this.iconId,
    this.shortageLabel,
    this.inset = false,
    this.onOpenItem,
    super.key,
  });

  final String label;
  final String itemId;
  final String? iconId;
  final String itemName;
  final String value;
  final String linkLabel;
  final Color tint;

  /// Shown only when the owned count does not cover the requirement.
  final String? shortageLabel;

  /// Inset block inside the detail result card instead of its own card.
  final bool inset;
  final VoidCallback? onOpenItem;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            letterSpacing: inset ? 0 : 0.96,
            color: inset ? RdColors.secondary2 : RdColors.muted,
          ),
        ),
        SizedBox(height: compact ? 6 : 8),
        PlanItemIconLink(
          itemId: itemId,
          iconId: iconId,
          name: itemName,
          semanticLabel: linkLabel,
          size: compact ? 48 : 52,
          tint: tint,
          onTap: onOpenItem,
        ),
        SizedBox(height: compact ? 6 : 8),
        Text(
          value,
          textAlign: TextAlign.center,
          style: RdText.mono(fontSize: compact ? 17 : 19),
        ),
        if (shortageLabel != null) ...[
          const SizedBox(height: 4),
          Text(
            shortageLabel!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: PlanColors.shortage,
            ),
          ),
        ],
      ],
    );
    final padding = EdgeInsets.symmetric(
      horizontal: compact ? 8 : 12,
      vertical: compact ? 12 : 14,
    );
    if (inset) {
      return RdInset(padding: padding, child: Center(child: content));
    }
    return RdCard(
      radius: RdRadii.tile,
      padding: padding,
      child: Center(child: content),
    );
  }
}

/// Farming row: label (stage code in mono) + runs / sanity chip.
class PlanFarmingRow extends StatelessWidget {
  const PlanFarmingRow({
    required this.label,
    required this.chip,
    this.code,
    this.gold = false,
    this.boxed = false,
    super.key,
  });

  final String label;
  final String? code;
  final String chip;

  /// Gold sanity chip instead of the blue runs chip.
  final bool gold;

  /// Its own inset row (summary) instead of a plain row (detail).
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final fontSize = boxed && !compact ? 14.0 : 13.0;
    // The chip keeps room for the label in a narrow panel or at a large
    // text scale.
    final row = LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: code == null ? label : '$label ',
                children: [
                  if (code != null)
                    TextSpan(
                      text: code,
                      style: RdText.mono(
                        fontSize: fontSize,
                        color: RdColors.secondary,
                      ),
                    ),
                ],
              ),
              style: TextStyle(fontSize: fontSize, color: RdColors.secondary),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.65),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: gold ? RdColors.warningFill : RdColors.accentSoft,
              borderRadius: BorderRadius.circular(RdRadii.chip),
            ),
            child: Text(
              chip,
              style: TextStyle(
                fontSize: 12,
                fontWeight: gold ? FontWeight.w700 : FontWeight.w400,
                color: gold ? RdColors.warningText : RdColors.accentText,
              ),
            ),
          ),
        ],
      ),
    );
    if (!boxed) {
      return row;
    }
    return RdInset(
      padding:
          EdgeInsets.symmetric(horizontal: 12, vertical: compact ? 10 : 12),
      child: row,
    );
  }
}

/// The runs and sanity of a farming estimate: one row per supply stage that
/// still has runs, the sanity total, or a note that the inventory covers
/// the plan.
class PlanFarmingRows extends StatelessWidget {
  const PlanFarmingRows({
    required this.farming,
    required this.i18n,
    required this.expLabel,
    required this.lmdLabel,
    this.boxed = false,
    super.key,
  });

  final PlanFarmingEstimate farming;
  final NexusI18n i18n;
  final String expLabel;
  final String lmdLabel;

  /// See [PlanFarmingRow.boxed].
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final (label, stage) in [
        (expLabel, farming.expStage),
        (lmdLabel, farming.lmdStage),
      ])
        if (stage.runs > 0)
          PlanFarmingRow(
            boxed: boxed,
            label: label,
            code: stage.code,
            chip: i18n.t('planPage.summary.runs', {
              'count': formatPlanNumber(stage.runs),
            }),
          ),
      if (farming.totalSanity > 0)
        PlanFarmingRow(
          boxed: boxed,
          gold: true,
          label: '$expLabel + $lmdLabel',
          chip: i18n.t('planPage.summary.totalSanity', {
            'count': formatPlanNumber(farming.totalSanity),
          }),
        )
      else
        Text(
          i18n.t('rd.plan.farming.covered'),
          key: const Key('plan-farming-covered'),
          style: const TextStyle(fontSize: 12, color: RdColors.success),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          rows[i],
        ],
      ],
    );
  }
}

/// Validation messages (`role="alert"` red block).
class PlanValidationBox extends StatelessWidget {
  const PlanValidationBox({required this.messages, this.title, super.key});

  final String? title;
  final List<String> messages;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(
          title == null ? 12 : (compact ? 14 : 16),
        ),
        decoration: BoxDecoration(
          color: PlanColors.validationFill,
          borderRadius: BorderRadius.circular(
            title == null ? RdRadii.inner : RdRadii.tile,
          ),
          border: Border.all(color: PlanColors.validationBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: RdColors.text,
                ),
              ),
              const SizedBox(height: 8),
            ],
            for (var i = 0; i < messages.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              Text(
                messages[i],
                style: TextStyle(
                  fontSize: compact && title == null ? 12 : 13,
                  color: PlanColors.validation,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum PlanSaveStatus { idle, saving, saved, failed }

/// Autosave status pill in the operator plan header.
class PlanSaveStatusPill extends StatelessWidget {
  const PlanSaveStatusPill({
    required this.status,
    required this.label,
    super.key,
  });

  final PlanSaveStatus status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final failed = status == PlanSaveStatus.failed;
    final dotColor = switch (status) {
      PlanSaveStatus.idle => RdColors.muted,
      PlanSaveStatus.saving => RdColors.accent,
      PlanSaveStatus.saved => RdColors.success,
      PlanSaveStatus.failed => RdColors.danger,
    };
    final textColor = switch (status) {
      PlanSaveStatus.idle => RdColors.secondary2,
      PlanSaveStatus.failed => PlanColors.dangerText,
      _ => RdColors.text,
    };
    Widget dot = Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
    );
    if (status == PlanSaveStatus.saving) {
      dot = RdPulse(child: dot);
    }
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: Container(
        key: const Key('plan-save-status'),
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: failed ? PlanColors.toastFill : RdColors.inner2,
          borderRadius: BorderRadius.circular(RdRadii.chip),
          border: Border.all(
            color: failed ? RdColors.dangerLine : RdColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            dot,
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: _isCompact(context) ? 120 : 240,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: textColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top-centred error toast (autosave failure message), dismissible.
class PlanErrorToast extends StatelessWidget {
  const PlanErrorToast({
    required this.message,
    required this.dismissLabel,
    required this.onDismiss,
    super.key,
  });

  final String message;
  final String dismissLabel;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    return Positioned(
      top: compact ? 72 : 20,
      left: 16,
      right: 16,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Semantics(
              liveRegion: true,
              child: Material(
                key: const Key('plan-save-error-toast'),
                color: PlanColors.toastFill,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(RdRadii.control),
                  side: const BorderSide(color: PlanColors.dangerBorder),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 2, 2),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 18,
                          color: RdColors.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            message,
                            style: const TextStyle(
                              fontSize: 13,
                              color: PlanColors.dangerText,
                            ),
                          ),
                        ),
                        RdIconButton(
                          icon: Icons.close,
                          tooltip: dismissLabel,
                          filled: false,
                          onPressed: onDismiss,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Chips of the level all skills of an operator share (1-7).
class PlanSkillLevelPicker extends StatelessWidget {
  const PlanSkillLevelPicker({
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    required this.chipKeyPrefix,
    this.maxLevel = 7,
    this.locked = false,
    super.key,
  });

  final int selected;
  final ValueChanged<int> onChanged;
  final String semanticLabel;

  /// Each chip gets `Key('$chipKeyPrefix-$level')`.
  final String chipKeyPrefix;
  final int maxLevel;

  /// A mastered skill holds the level at [maxLevel]: the lower chips are
  /// switched off until the masteries are taken back.
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Row(
        children: [
          for (var level = 1; level <= maxLevel; level++) ...[
            if (level > 1) SizedBox(width: compact ? 4 : 6),
            Expanded(
              child: _PlanLevelChip(
                key: Key('$chipKeyPrefix-$level'),
                selected: level == selected,
                enabled: !locked || level == maxLevel,
                height: compact ? 44 : 40,
                semanticLabel: planSkillLevelLabel(level),
                onTap: () => onChanged(level),
                child: Text('$level'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Chips of one skill's mastery: none, then M1-M3 as the mastery images.
class PlanMasteryPicker extends StatelessWidget {
  const PlanMasteryPicker({
    required this.selected,
    required this.onChanged,
    required this.semanticLabel,
    required this.chipKeyPrefix,
    required this.masteryLabel,
    required this.noneLabel,
    this.maxRank = 3,
    super.key,
  });

  /// 0 (no mastery) to [maxRank].
  final int selected;
  final ValueChanged<int> onChanged;
  final String semanticLabel;

  /// Each chip gets `Key('$chipKeyPrefix-$rank')`.
  final String chipKeyPrefix;

  /// Spoken label of a mastery chip (`마스터리 {rank}`).
  final String Function(int rank) masteryLabel;

  /// Spoken label of the first chip (`마스터리 없음`).
  final String noneLabel;
  final int maxRank;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Row(
        children: [
          for (var rank = 0; rank <= maxRank; rank++) ...[
            if (rank > 0) SizedBox(width: compact ? 4 : 6),
            Expanded(
              child: _PlanLevelChip(
                key: Key('$chipKeyPrefix-$rank'),
                selected: rank == selected,
                mastery: rank > 0,
                height: compact ? 44 : 40,
                semanticLabel: rank == 0 ? noneLabel : masteryLabel(rank),
                onTap: () => onChanged(rank),
                child: rank == 0
                    ? const Text('–')
                    : RdMasteryIcon(
                        7 + rank,
                        size: 24,
                        fallbackStyle: RdText.mono(
                          fontSize: 12,
                          color: RdColors.warningText,
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One option of the skill level and mastery pickers.
class _PlanLevelChip extends StatelessWidget {
  const _PlanLevelChip({
    required this.selected,
    required this.height,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.enabled = true,
    this.mastery = false,
    super.key,
  });

  final bool selected;
  final bool enabled;

  /// Gold tint of the mastery chips.
  final bool mastery;
  final double height;
  final String semanticLabel;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color border, Color text) = selected
        ? (RdColors.accentSoft, RdColors.accentLine, RdColors.accentText)
        : mastery
            ? (RdColors.warningFill, RdColors.border, RdColors.warningText)
            : (RdColors.surface3, RdColors.border, RdColors.text2);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.35,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            side: BorderSide(color: border),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: selected || !enabled ? null : onTap,
            child: SizedBox(
              height: height,
              child: Center(
                child: DefaultTextStyle.merge(
                  style: RdText.mono(fontSize: 13, color: text),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// `Lv.n` text, or the mastery image for levels 8-10.
class PlanSkillLevelBadge extends StatelessWidget {
  const PlanSkillLevelBadge({
    required this.level,
    required this.masteryLabel,
    this.fontSize = 12,
    super.key,
  });

  final int level;
  final String Function(int rank) masteryLabel;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    if (rdMasteryAsset(level) == null) {
      return Text(
        planSkillLevelLabel(level),
        style: RdText.mono(fontSize: fontSize, color: RdColors.secondary),
      );
    }
    return RdMasteryIcon(
      level,
      size: fontSize + 8,
      semanticLabel: masteryLabel(level - 7),
      fallbackStyle:
          RdText.mono(fontSize: fontSize, color: RdColors.warningText),
    );
  }
}

/// A mastery rank as its image; a dash for none.
class PlanMasteryBadge extends StatelessWidget {
  const PlanMasteryBadge({
    required this.rank,
    required this.masteryLabel,
    required this.noneLabel,
    this.fontSize = 12,
    super.key,
  });

  final int rank;
  final String Function(int rank) masteryLabel;
  final String noneLabel;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    if (rank <= 0) {
      return Text(
        '–',
        semanticsLabel: noneLabel,
        style: RdText.mono(fontSize: fontSize, color: RdColors.secondary),
      );
    }
    return RdMasteryIcon(
      7 + rank,
      size: fontSize + 8,
      semanticLabel: masteryLabel(rank),
      fallbackStyle:
          RdText.mono(fontSize: fontSize, color: RdColors.warningText),
    );
  }
}

/// The plan's EXP as battle records: the region's records with the owned
/// count and each one's share of the shortage, then need, owned and
/// shortage in EXP. Nothing when the region's data names no record.
class PlanExpRecordsBlock extends StatelessWidget {
  const PlanExpRecordsBlock({
    required this.records,
    required this.i18n,
    required this.expLabel,
    required this.onOpenItem,
    this.inset = false,
    super.key,
  });

  final PlanExpRecords records;
  final NexusI18n i18n;

  /// The word after the three amounts, as the EXP card above names it.
  final String expLabel;
  final ValueChanged<String> onOpenItem;

  /// Inset block inside the detail result card instead of its own card.
  final bool inset;

  @override
  Widget build(BuildContext context) {
    if (records.records.isEmpty) {
      return const SizedBox.shrink();
    }
    final compact = _isCompact(context);
    final largest = records.largest!;
    String equivalent(int count) => i18n.t('rd.plan.records.equivalent', {
          'name': largest.name,
          'count': formatPlanNumber(count),
        });

    final content = Column(
      key: const Key('plan-exp-records'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          i18n.t('rd.plan.records.title'),
          style: TextStyle(
            fontSize: inset ? 14 : 15,
            fontWeight: FontWeight.w700,
            color: RdColors.text,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          i18n.t('rd.plan.records.description'),
          style: TextStyle(
            fontSize: compact ? 11 : 12,
            color: RdColors.secondary2,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < records.records.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _recordTile(records.records[i])),
            ],
          ],
        ),
        const SizedBox(height: 10),
        _RecordLine(
          label: i18n.t('rd.plan.records.need'),
          value: formatPlanNumber(records.need),
          unit: expLabel,
          note: equivalent(records.needInLargest),
        ),
        const SizedBox(height: 6),
        _RecordLine(
          label: i18n.t('rd.plan.records.owned'),
          value: formatPlanNumber(records.ownedExp),
          unit: expLabel,
        ),
        const SizedBox(height: 6),
        if (records.shortage > 0)
          _RecordLine(
            key: const Key('plan-exp-records-short'),
            label: i18n.t('rd.plan.records.short'),
            value: formatPlanNumber(records.shortage),
            unit: expLabel,
            note: equivalent(records.shortageInLargest),
            danger: true,
          )
        else
          Text(
            i18n.t('rd.plan.records.covered'),
            key: const Key('plan-exp-records-covered'),
            style: const TextStyle(fontSize: 12, color: RdColors.success),
          ),
      ],
    );
    if (inset) {
      return RdInset(child: content);
    }
    return RdCard.tile(
      padding: EdgeInsets.all(compact ? 14 : 16),
      child: content,
    );
  }

  Widget _recordTile(PlanExpRecord record) {
    final item = record.item;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PlanItemIconLink(
          itemId: item.itemId,
          iconId: item.iconId,
          name: item.name,
          semanticLabel: i18n.t('rd.plan.itemDetail', {'name': item.name}),
          size: 40,
          tint: PlanColors.tierTint(planTierOf(item.rarity)),
          onTap: () => onOpenItem(item.itemId),
        ),
        const SizedBox(height: 4),
        Text(
          i18n.t('rd.plan.records.ownedCount', {
            'count': formatPlanNumber(item.ownedCount),
          }),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: RdColors.secondary2),
        ),
        if (record.short > 0)
          Text(
            i18n.t('rd.plan.records.shortCount', {
              'count': formatPlanNumber(record.short),
            }),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: PlanColors.shortage,
            ),
          ),
      ],
    );
  }
}

/// `label ........ value unit` with an optional note under the value.
class _RecordLine extends StatelessWidget {
  const _RecordLine({
    required this.label,
    required this.value,
    required this.unit,
    this.note,
    this.danger = false,
    super.key,
  });

  final String label;
  final String value;
  final String unit;
  final String? note;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? PlanColors.shortage : RdColors.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: danger ? FontWeight.w700 : FontWeight.w400,
            color: danger ? PlanColors.shortage : RdColors.secondary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              // The unit is a word of the language, so it keeps the text
              // font; only the number is monospace.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: value,
                      style: RdText.mono(fontSize: 13, color: color),
                    ),
                    TextSpan(text: ' $unit'),
                  ],
                ),
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 12, color: color),
              ),
              if (note != null)
                Text(
                  note!,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 11,
                    color: RdColors.secondary2,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Asks before a bulk change of the plan: warning badge, [title], [message],
/// cancel and confirm. True only when confirmed; a barrier tap, Esc and
/// Android back cancel.
Future<bool> showPlanConfirm({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmText,
  required String cancelText,
}) async {
  final result = await showRdSheet<bool>(
    context: context,
    mode: RdSheetMode.dialog,
    maxWidth: 460,
    builder: (dialogContext) {
      final compact = _isCompact(dialogContext);
      final height = compact ? 48.0 : 40.0;
      final cancel = RdButton(
        key: const Key('plan-confirm-cancel'),
        label: cancelText,
        variant: RdButtonVariant.ghost,
        height: height,
        expand: compact,
        onPressed: () => Navigator.of(dialogContext).pop(false),
      );
      final confirm = RdButton(
        key: const Key('plan-confirm-apply'),
        label: confirmText,
        variant: RdButtonVariant.primary,
        height: height,
        expand: compact,
        onPressed: () => Navigator.of(dialogContext).pop(true),
      );
      return RdSheetFrame(
        title: title,
        titleLeading: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: RdColors.warningFill,
          ),
          child: const ExcludeSemantics(
            child: Text(
              '!',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: RdColors.warning,
              ),
            ),
          ),
        ),
        dialogPadding: EdgeInsets.all(compact ? 20 : 22),
        scrollable: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.6,
                    color: RdColors.secondary,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (compact)
              Row(
                children: [
                  Expanded(child: cancel),
                  const SizedBox(width: 8),
                  Expanded(child: confirm),
                ],
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [cancel, const SizedBox(width: 8), confirm],
              ),
          ],
        ),
      );
    },
  );
  return result == true;
}

/// Level input with -/+ steppers and the `/ cap` hint.
class PlanLevelStepper extends StatelessWidget {
  const PlanLevelStepper({
    required this.value,
    required this.max,
    required this.onChanged,
    required this.decreaseLabel,
    required this.increaseLabel,
    required this.fieldLabel,
    this.min = 1,
    this.inputKey,
    super.key,
  });

  final int value;

  /// The lowest level the field reports. A number below it counts as [min],
  /// but its text stays while it is typed: it may be the start of a higher
  /// one.
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final String decreaseLabel;
  final String increaseLabel;
  final String fieldLabel;
  final Key? inputKey;

  @override
  Widget build(BuildContext context) {
    final compact = _isCompact(context);
    final upper = math.max(min, max);
    return Row(
      children: [
        RdStepButton(
          increase: false,
          tooltip: decreaseLabel,
          width: compact ? 44 : 40,
          height: 44,
          onPressed:
              value > min ? () => onChanged(math.max(min, value - 1)) : null,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: RdNumberInput(
            key: inputKey,
            value: value,
            min: min,
            max: upper,
            semanticLabel: fieldLabel,
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 6),
        RdStepButton(
          increase: true,
          tooltip: increaseLabel,
          width: compact ? 44 : 40,
          height: 44,
          onPressed: value < upper
              ? () => onChanged(math.min(upper, value + 1))
              : null,
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: compact ? 34 : 38,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '/ $upper',
              maxLines: 1,
              softWrap: false,
              style: RdText.mono(
                fontSize: compact ? 11 : 12,
                color: RdColors.muted,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
