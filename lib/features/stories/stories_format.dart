import 'package:flutter/painting.dart';

import '../../domain/packs/stories.dart';
import '../../domain/story_script.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_tokens.dart';
import '../events/events_format.dart' show formatEventDate;
import '../shared/chapter_label.dart';
import 'stories_providers.dart';
import 'stories_state.dart';

/// The chapter [set] is; null for another set.
String? storyChapterLabel(NexusI18n i18n, StorySet set) =>
    switch (set.chapter) {
      final chapter? => chapterLabel(i18n, chapter),
      null => null,
    };

/// What the set belongs to: its chapter, its date or its operator; else the
/// kind of set. A date of a region ahead comes after that region's name.
String storySetLabel(NexusI18n i18n, StorySet set, StoryOperators operators) {
  if (storyChapterLabel(i18n, set) case final chapter?) {
    return chapter;
  }
  if (set.startTime case final time?) {
    return [
      if (set.unreleasedSource case final source?) source.toUpperCase(),
      formatEventDate(time),
    ].join(' ');
  }
  return operators.byId[set.operatorId]?.name ??
      i18n.t('stories.tab.${set.kind.name}');
}

/// `1-7 절해고도`: the code and the name of an episode of [set], or whatever
/// there is of them, and its part when others are called the same.
String storyEpisodeTitle(StorySet set, StoryEpisode episode) => [
      if (episode.code.isNotEmpty) episode.code,
      if (episode.name.isNotEmpty) episode.name,
      if (episode.code.isEmpty && episode.name.isEmpty) episode.id,
      if (storyEpisodePart(set, episode) case final part?) part,
    ].join(' ');

/// `(1/2)` where [set] has several episodes of one code, name and tag, as
/// the stories of some operators do; else null.
String? storyEpisodePart(StorySet set, StoryEpisode episode) {
  if (episode.code.isEmpty && episode.name.isEmpty) {
    return null;
  }
  final alike = [
    for (final other in set.episodes)
      if (other.code == episode.code &&
          other.name == episode.name &&
          other.tag == episode.tag)
        other.id,
  ];
  return alike.length < 2
      ? null
      : '(${alike.indexOf(episode.id) + 1}/${alike.length})';
}

/// Where reading [set] goes on, and whether that is a place in the middle
/// ([resume]), the episode after a finished one ([next]), the whole set again
/// ([again]) or its beginning ([start]).
enum StoryEntry {
  start('start'),
  resume('continue'),
  next('next'),
  again('again');

  const StoryEntry(this.key);

  /// The end of its string, `stories.resume.<key>`.
  final String key;
}

(StoryEpisode, StoryEntry)? storyEntryOf(StorySet set, StoryPlace? place) {
  if (set.episodes.isEmpty) {
    return null;
  }
  final index = place == null ? -1 : set.indexOf(place.episodeId);
  if (index < 0) {
    return (set.episodes.first, StoryEntry.start);
  }
  if (!place!.finished) {
    return (set.episodes[index], StoryEntry.resume);
  }
  return index + 1 < set.episodes.length
      ? (set.episodes[index + 1], StoryEntry.next)
      : (set.episodes.first, StoryEntry.again);
}

/// [text] with the Doctor's name in it. The scripts write the player's name
/// with a title: `Dr.{@nickname}`, `ドクター{@nickname}`, `{@nickname} 박사님`.
/// Without a [name] the title alone ([word], the region's own) stays:
/// 'Doctor', 'ドクター', '박사님'.
String storyWithDoctor(
  String text, {
  required String name,
  required String word,
}) {
  if (!text.contains(storyDoctorToken)) {
    return text;
  }
  if (name.isNotEmpty) {
    return text.replaceAll(storyDoctorToken, name);
  }
  final token = RegExp.escape(storyDoctorToken);
  final title = RegExp.escape(word);
  return text.replaceAll(
    RegExp('(?:(?:\\bDr\\.|$title)\\s*)?$token(?:\\s*$title)?'),
    word,
  );
}

/// A color of the game's white-on-black page is kept where it can be read on
/// ours (the 4.5:1 of WCAG AA).
Color? storySpanColor(int? rgb) {
  if (rgb == null) {
    return null;
  }
  final color = Color(0xff000000 | rgb);
  final contrast = (color.computeLuminance() + 0.05) /
      (RdColors.bg.computeLuminance() + 0.05);
  return contrast >= 4.5 ? color : null;
}

/// [text] for a `Text.rich` in the style around it.
TextSpan storyTextSpan(
  StoryText text, {
  required String doctorName,
  required String doctorWord,
}) =>
    TextSpan(
      children: [
        for (final span in text.spans)
          TextSpan(
            text: storyWithDoctor(
              span.text,
              name: doctorName,
              word: doctorWord,
            ),
            style: TextStyle(
              fontStyle: span.italic ? FontStyle.italic : null,
              fontWeight: span.bold ? FontWeight.w700 : null,
              color: storySpanColor(span.color),
            ),
          ),
      ],
    );

/// The page of an operator named in a story.
String storyOperatorPath(String operatorId) =>
    '/operators/${Uri.encodeComponent(operatorId)}';
