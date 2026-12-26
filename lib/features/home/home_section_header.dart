import 'package:flutter/material.dart';

import '../../ui/redesign/rd_widgets.dart';

/// Heading row of a home section: title, optional muted caption and, with
/// [onLink], a trailing link.
class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({
    required this.title,
    this.caption,
    this.linkLabel,
    this.linkKey,
    this.onLink,
    super.key,
  });

  final String title;
  final String? caption;
  final String? linkLabel;
  final Key? linkKey;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    final onLink = this.onLink;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RdText.sectionTitle,
                    ),
                  ),
                ),
                if (caption != null) ...[
                  const SizedBox(width: 10),
                  Text(caption!, style: RdText.small),
                ],
              ],
            ),
          ),
          if (onLink != null) ...[
            const SizedBox(width: 8),
            Semantics(
              link: true,
              child: InkWell(
                key: linkKey,
                borderRadius: BorderRadius.circular(RdRadii.chip),
                onTap: onLink,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Align(
                      widthFactor: 1,
                      child: Text(
                        linkLabel ?? '',
                        style: const TextStyle(
                          fontSize: 13,
                          color: RdColors.accentHover,
                        ),
                      ),
                    ),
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
