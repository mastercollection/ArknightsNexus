import 'package:flutter/material.dart';

import '../../data_sources/region_code.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../operators/operators_common.dart'
    show UnreleasedBadge, unreleasedLabel;

/// Where the texts and files of a set come from: [source], the region ahead
/// that has it (`StorySet.unreleasedSource`), or else the [selected] one.
RegionCode storyTextRegion(String? source, RegionCode selected) =>
    source == null ? selected : RegionCode.parse(source);

/// What the scripts of a set from [source] call the player.
String storyDoctorWord(NexusI18n i18n, String? source) =>
    NexusI18n(storyTextRegion(source, i18n.region)).t('stories.doctor');

/// Marks a story, or the pictures of one, that the selected region lacks and
/// the region ahead [source] has.
class StorySourceBadge extends StatelessWidget {
  const StorySourceBadge({
    required this.source,
    required this.i18n,
    this.small = false,
    super.key,
  });

  final String source;
  final NexusI18n i18n;

  /// In a line of a list card.
  final bool small;

  /// The badge for a line that names something from [source]; null for what
  /// the region has.
  static Widget? inLine(NexusI18n i18n, String? source) => source == null
      ? null
      : StorySourceBadge(source: source, i18n: i18n, small: true);

  @override
  Widget build(BuildContext context) => UnreleasedBadge(
        label: unreleasedLabel(i18n, source),
        tooltip: _note(i18n, source),
        small: small,
      );
}

/// [StorySourceBadge] with what it means: the texts below are the original
/// ones of that region.
class StorySourceNote extends StatelessWidget {
  const StorySourceNote({
    required this.source,
    required this.i18n,
    this.pictures = false,
    super.key,
  });

  final String source;

  /// Whether pictures follow. The site they come from gets those of a new
  /// story months after the story, so each one that is asked for would say
  /// that it is missing.
  final bool pictures;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          UnreleasedBadge(label: unreleasedLabel(i18n, source)),
          Text(_note(i18n, source), style: RdText.small),
          if (pictures)
            Text(
              i18n.t('stories.unreleased.pictures'),
              style: RdText.small,
            ),
        ],
      );
}

String _note(NexusI18n i18n, String source) =>
    i18n.t('stories.unreleased.note', {'source': source.toUpperCase()});
