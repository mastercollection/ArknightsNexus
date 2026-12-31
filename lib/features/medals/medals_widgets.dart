import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/medals.dart';
import '../../i18n/nexus_i18n.dart';
import '../../services/medal_service.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../../widgets/cached_image.dart';
import '../operators/operators_common.dart';
import 'medals_catalog.dart';
import 'medals_format.dart';
import 'medals_providers.dart';
import 'medals_settings.dart';

/// The picture of a medal. One that is [covered], still loading or without a
/// picture leaves the same room for it.
class MedalIcon extends StatelessWidget {
  const MedalIcon({
    required this.medal,
    required this.size,
    this.covered = false,
    super.key,
  });

  final Medal medal;
  final double size;
  final bool covered;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: covered
            ? _stand(Icons.lock_outline)
            : CachedImage(
                kind: CachedImageKind.medalIcon,
                id: medal.id,
                size: size,
                shape: BoxShape.rectangle,
                borderRadius: BorderRadius.zero,
                fit: BoxFit.contain,
                loading: SizedBox.square(dimension: size),
                placeholder: _stand(Icons.military_tech_outlined),
              ),
      );

  Widget _stand(IconData icon) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.control),
        ),
        child: Icon(icon, size: size * 0.5, color: RdColors.text3),
      );
}

/// The grade of a medal; nothing for one nobody knows.
class MedalGradePill extends StatelessWidget {
  const MedalGradePill({required this.medal, required this.i18n, super.key});

  final Medal medal;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final grade = medalGradeOf(medal);
    if (grade == null) {
      return const SizedBox.shrink();
    }
    final (color, fill) = switch (grade) {
      MedalGrade.advanced => (RdColors.accentText, RdColors.accentSoft),
      MedalGrade.third => (RdColors.gold, RdColors.goldFill),
      _ => (RdColors.text2, RdColors.white5),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(RdRadii.chip),
      ),
      child: Text(
        medalGradeLabel(i18n, grade),
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: 11,
          height: 1.4,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// Marks what the region does not have yet.
class MedalUnreleasedBadge extends StatelessWidget {
  const MedalUnreleasedBadge({
    required this.source,
    required this.i18n,
    this.small = true,
    this.noteKey = 'medals.unreleased.note',
    super.key,
  });

  final String source;
  final NexusI18n i18n;
  final bool small;
  final String noteKey;

  @override
  Widget build(BuildContext context) => UnreleasedBadge(
        label: unreleasedLabel(i18n, source),
        tooltip: i18n.t(noteKey, {'source': source.toUpperCase()}),
        small: small,
      );
}

/// The badges of [medal]: its grade, whether a region ahead only has it and
/// whether its time is running or not.
class MedalBadges extends StatelessWidget {
  const MedalBadges({
    required this.medal,
    required this.i18n,
    required this.now,
    this.oneLine = false,
    super.key,
  });

  final Medal medal;
  final NexusI18n i18n;
  final int now;

  /// Cuts the last one short instead of starting another line.
  final bool oneLine;

  @override
  Widget build(BuildContext context) {
    // The dates of a medal ahead are another region's and not kept.
    final status = medalTimingAt(medal, now).status;
    final badges = [
      if (medalGradeOf(medal) != null) MedalGradePill(medal: medal, i18n: i18n),
      if (medal.unreleasedSource case final source?)
        MedalUnreleasedBadge(source: source, i18n: i18n),
      if (status == MedalStatus.running)
        _status(
          i18n.t('medals.trait.running'),
          Icons.schedule,
          RdColors.success,
        )
      else if (status != MedalStatus.unlimited)
        _status(
          i18n.t('medals.trait.closed'),
          Icons.event_busy_outlined,
          RdColors.text3,
        ),
    ];
    if (oneLine) {
      return Row(
        children: [
          for (final (index, badge) in badges.indexed) ...[
            if (index > 0) const SizedBox(width: 6),
            if (index == badges.length - 1) Flexible(child: badge) else badge,
          ],
        ],
      );
    }
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: badges,
    );
  }

  Widget _status(String label, IconData icon, Color color) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, height: 1.4, color: color),
            ),
          ),
        ],
      );
}

/// A medal in a grid: picture, name, condition and badges. A hidden medal
/// shows none of them until a tap.
class MedalTile extends ConsumerWidget {
  const MedalTile({
    required this.medal,
    required this.onTap,
    this.color = RdColors.card,
    this.whole = false,
    super.key,
  });

  final Medal medal;

  /// Not called for the tap that uncovers a hidden medal.
  final VoidCallback onTap;
  final Color color;

  /// As high as its texts need. Otherwise they are cut to fit [height], for a
  /// grid that has to know it beforehand.
  final bool whole;

  static const _iconSize = 60.0;
  static const _padding = 12.0;
  static const _nameStyle = TextStyle(
    fontSize: 13.5,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: RdColors.text,
  );
  static const _textStyle =
      TextStyle(fontSize: 12, height: 1.4, color: RdColors.text2);

  /// The narrowest tile that reads well.
  static double minWidth(BuildContext context) =>
      272 * (MediaQuery.textScalerOf(context).scale(10) / 10).clamp(1, 1.4);

  /// The height of a tile that is not [whole]: room for three lines of name
  /// and condition, and for the badges.
  static double height(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    // Lines are laid out in whole pixels, of this height whatever font a
    // script falls back to ([_lines]).
    int lines(TextStyle style, int count) =>
        (scaler.scale(style.fontSize!) * style.height!).ceil() * count;
    return (_padding * 2 +
            lines(_nameStyle, 2) +
            4 +
            lines(_textStyle, 1) +
            6 +
            scaler.scale(12) * 1.4 +
            4)
        .ceilToDouble();
  }

  /// Keeps the lines of [style] at the height it gives.
  static StrutStyle _lines(TextStyle style) =>
      StrutStyle.fromTextStyle(style, forceStrutHeight: true);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final covered = ref.watch(
      medalsSettingsProvider.select((settings) => settings.isCovered(medal)),
    );
    final now = medalsNow(ref.watch(medalsClockProvider));
    final name = covered ? i18n.t('medals.hidden') : medal.name;
    final condition =
        covered ? i18n.t('medals.hidden.tap') : medalConditionText(i18n, medal);
    final radius = BorderRadius.circular(RdRadii.tile);
    return Semantics(
      button: true,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: RdColors.line2),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: covered
              ? () => ref.read(medalsSettingsProvider).uncover(medal)
              : onTap,
          child: Padding(
            padding: const EdgeInsets.all(_padding),
            child: Row(
              children: [
                MedalIcon(medal: medal, size: _iconSize, covered: covered),
                const SizedBox(width: 12),
                Expanded(
                  child: whole
                      ? _texts(
                          name: Text(name, style: _nameStyle),
                          condition: Text(condition, style: _textStyle),
                          badges: covered
                              ? null
                              : MedalBadges(medal: medal, i18n: i18n, now: now),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) => _texts(
                            name: Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _nameStyle,
                              strutStyle: _lines(_nameStyle),
                            ),
                            condition: Text(
                              condition,
                              // A long name takes one of its lines.
                              maxLines:
                                  _wraps(context, name, constraints.maxWidth)
                                      ? 1
                                      : 2,
                              overflow: TextOverflow.ellipsis,
                              style: _textStyle,
                              strutStyle: _lines(_textStyle),
                            ),
                            badges: covered
                                ? null
                                // One line of them, whatever the width.
                                : SizedBox(
                                    height: MediaQuery.textScalerOf(context)
                                                .scale(12) *
                                            1.4 +
                                        4,
                                    child: ClipRect(
                                      child: MedalBadges(
                                        medal: medal,
                                        i18n: i18n,
                                        now: now,
                                        oneLine: true,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _texts({
    required Widget name,
    required Widget condition,
    required Widget? badges,
  }) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          name,
          const SizedBox(height: 4),
          condition,
          if (badges != null) ...[const SizedBox(height: 6), badges],
        ],
      );

  /// Whether [name] needs a second line in [width].
  static bool _wraps(BuildContext context, String name, double width) {
    final painter = TextPainter(
      text: TextSpan(
        text: name,
        style: DefaultTextStyle.of(context).style.merge(_nameStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout(maxWidth: width);
    final wraps = painter.didExceedMaxLines;
    painter.dispose();
    return wraps;
  }
}

/// Shows the hidden medals of the game, or covers them again.
class MedalsHiddenChip extends ConsumerWidget {
  const MedalsHiddenChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final settings = ref.watch(medalsSettingsProvider);
    final shown = settings.showHidden;
    return RdChip(
      key: const Key('medals-hidden'),
      label: i18n.t('medals.hidden.show'),
      selected: shown,
      leading: Icon(
        shown ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 16,
        color: shown ? RdColors.accentText : RdColors.text2,
      ),
      onPressed: settings.isLoaded ? () => settings.showHidden = !shown : null,
    );
  }
}

/// A line that leads somewhere, with room for an icon and a badge.
class MedalLink extends StatelessWidget {
  const MedalLink({
    required this.label,
    required this.onTap,
    required this.leading,
    this.badge,
    this.note = '',
    super.key,
  });

  final String label;
  final VoidCallback onTap;
  final Widget leading;
  final Widget? badge;

  /// A quiet line below the label.
  final String note;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Material(
          color: RdColors.surface3,
          borderRadius: BorderRadius.circular(RdRadii.control),
          child: InkWell(
            borderRadius: BorderRadius.circular(RdRadii.control),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                child: Row(
                  children: [
                    leading,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: RdColors.link,
                                ),
                              ),
                              if (badge != null) badge!,
                            ],
                          ),
                          if (note.isNotEmpty) Text(note, style: RdText.small),
                        ],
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
        ),
      );
}
