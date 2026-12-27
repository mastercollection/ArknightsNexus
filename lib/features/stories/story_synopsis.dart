import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_controller.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'story_source.dart';

/// The game's own summary of an episode, downloaded when this is first
/// built.
class StorySynopsis extends ConsumerWidget {
  const StorySynopsis({required this.path, this.source, super.key});

  /// `StoryEpisode.info`.
  final String path;

  /// `StorySet.unreleasedSource`.
  final String? source;

  static const _style = TextStyle(
    fontSize: 13,
    height: 1.55,
    color: RdColors.text2,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final doctor = ref.watch(
      storiesControllerProvider.select((stories) => stories.state.doctorName),
    );
    final key = (storyTextRegion(source, ref.watch(regionProvider)), path);
    return ref.watch(storySynopsisOfProvider(key)).when(
          // About the height of the text, so that a list hardly moves.
          loading: () => const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              RdSkeleton(height: 12, widthFactor: 1),
              RdSkeleton(height: 12, widthFactor: 0.6),
            ],
          ),
          error: (_, __) => Semantics(
            button: true,
            child: InkWell(
              onTap: () => ref.invalidate(storySynopsisOfProvider(key)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text.rich(
                  TextSpan(
                    text: '${i18n.t('stories.synopsis.failed')}  ',
                    style: RdText.muted,
                    children: [
                      TextSpan(
                        text: i18n.t('kit.retry'),
                        style: const TextStyle(color: RdColors.link),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          data: (text) => text == null
              ? Text(i18n.t('stories.synopsis.none'), style: RdText.muted)
              : Text(
                  storyWithDoctor(
                    text,
                    name: doctor,
                    word: storyDoctorWord(i18n, source),
                  ),
                  style: _style,
                ),
        );
  }
}
