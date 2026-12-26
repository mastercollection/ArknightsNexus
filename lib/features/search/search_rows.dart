import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/nexus_ui.dart' show ItemIcon;
import '../../ui/redesign/rd_widgets.dart';
import '../enemies/enemy_widgets.dart' show EnemyPortrait;
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedDescription, unreleasedLabel;
import 'sources/search_source.dart';

/// The keys that open the palette, as a hint on its button; null on a device
/// that is used by touch.
String? searchShortcutLabel() => switch (defaultTargetPlatform) {
      TargetPlatform.macOS => '⌘K',
      TargetPlatform.windows || TargetPlatform.linux => 'Ctrl K',
      _ => null,
    };

/// The heading of a group of hits.
class SearchGroupHeader extends StatelessWidget {
  const SearchGroupHeader({
    required this.title,
    this.count,
    this.action,
    super.key,
  });

  final String title;
  final int? count;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
      child: Row(
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: RdColors.text2,
              ),
            ),
          ),
          if (count case final count?) ...[
            const SizedBox(width: 6),
            Text(
              '$count',
              style: RdText.mono(fontSize: 12, color: RdColors.text3),
            ),
          ],
          const Spacer(),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// The frame of a row the arrow keys stop at. It scrolls itself into view
/// when it gets the mark.
class _MarkedRow extends StatefulWidget {
  const _MarkedRow({
    required this.marked,
    required this.onTap,
    required this.child,
  });

  final bool marked;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_MarkedRow> createState() => _MarkedRowState();
}

class _MarkedRowState extends State<_MarkedRow> {
  @override
  void didUpdateWidget(_MarkedRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.marked && !oldWidget.marked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        for (final policy in const [
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        ]) {
          Scrollable.ensureVisible(context, alignmentPolicy: policy);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: widget.marked,
      child: Material(
        color: widget.marked ? RdColors.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(RdRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(RdRadii.control),
          onTap: widget.onTap,
          child: widget.child,
        ),
      ),
    );
  }
}

/// One hit: its picture, code and name over a line that says what it is, and
/// its badges.
class SearchHitRow extends StatelessWidget {
  const SearchHitRow({
    required this.i18n,
    required this.hit,
    required this.sourceIcon,
    required this.marked,
    required this.onTap,
    super.key,
  });

  final NexusI18n i18n;
  final SearchHit hit;

  /// The icon of a hit without a picture or an icon of its own.
  final IconData sourceIcon;
  final bool marked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _MarkedRow(
      marked: marked,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            ExcludeSemantics(child: _art()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        if (hit.code.isNotEmpty)
                          TextSpan(
                            text: '${hit.code} ',
                            style: RdText.mono(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        TextSpan(text: hit.title),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text,
                    ),
                  ),
                  if (hit.subtitle.isNotEmpty)
                    Text(
                      hit.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: RdColors.text3,
                      ),
                    ),
                ],
              ),
            ),
            if (hit.label.isNotEmpty) ...[
              const SizedBox(width: 8),
              RdPill(label: hit.label),
            ],
            if (hit.unreleasedSource case final source?) ...[
              const SizedBox(width: 8),
              UnreleasedBadge(
                label: unreleasedLabel(i18n, source),
                tooltip: unreleasedDescription(i18n, source),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static const _size = 40.0;

  Widget _art() => switch (hit.art) {
        SearchArt.operator => RdPortrait(
            charId: hit.artId,
            name: hit.title,
            size: _size,
            radius: RdRadii.control,
          ),
        SearchArt.enemy => EnemyPortrait(enemyId: hit.artId, size: _size),
        SearchArt.item => ItemIcon(
            itemId: hit.artId,
            name: hit.title,
            size: _size,
          ),
        SearchArt.icon => Container(
            width: _size,
            height: _size,
            decoration: BoxDecoration(
              color: RdColors.surface3,
              borderRadius: BorderRadius.circular(RdRadii.control),
            ),
            child: Icon(
              hit.icon ?? sourceIcon,
              size: 20,
              color: RdColors.text2,
            ),
          ),
      };
}

/// The last row of a group with more hits than it shows.
class SearchMoreRow extends StatelessWidget {
  const SearchMoreRow({
    required this.label,
    required this.marked,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool marked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _MarkedRow(
      marked: marked,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            const SizedBox(
              width: 40,
              child: Icon(Icons.expand_more, size: 20, color: RdColors.link),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: RdColors.link),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the list says under the hits, or instead of them.
class SearchNote extends StatelessWidget {
  const SearchNote({
    required this.title,
    this.message,
    this.action,
    this.busy = false,
    super.key,
  });

  final String title;
  final String? message;
  final Widget? action;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Semantics(
        liveRegion: true,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy) ...[
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: RdColors.text2,
                    ),
                  ),
                ),
              ],
            ),
            if (message case final message?) ...[
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: RdText.muted,
              ),
            ],
            if (action case final action?) ...[
              const SizedBox(height: 14),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// The keys of the palette, along the bottom of its panel.
class SearchKeyHints extends StatelessWidget {
  const SearchKeyHints({required this.i18n, super.key});

  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: const BoxDecoration(
          color: RdColors.surface1,
          border: Border(top: BorderSide(color: RdColors.hairline)),
        ),
        child: Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            for (final (key, label) in [
              ('↑ ↓', 'search.keys.move'),
              ('Enter', 'search.keys.open'),
              ('Esc', 'search.keys.close'),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SearchKeyCap(key),
                  const SizedBox(width: 6),
                  Text(i18n.t(label), style: RdText.small),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A key drawn as a small cap.
class SearchKeyCap extends StatelessWidget {
  const SearchKeyCap(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: RdColors.surface3,
        borderRadius: BorderRadius.circular(RdRadii.chip),
        border: Border.all(color: RdColors.border),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          height: 1.3,
          color: RdColors.text2,
        ),
      ),
    );
  }
}
