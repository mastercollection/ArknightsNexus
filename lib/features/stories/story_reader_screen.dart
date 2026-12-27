import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/packs/stories.dart';
import '../../domain/story_script.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import '../shared/region_async.dart';
import '../shared/workspace_navigation.dart';
import '../stages/stage_providers.dart';
import '../stages/stages_screen.dart';
import 'stories_controller.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'stories_state.dart';
import 'stories_tool.dart';
import 'stories_widgets.dart';
import 'story_blocks.dart';
import 'story_set_screen.dart' show StoryMissing;
import 'story_sheets.dart';
import 'story_source.dart';
import 'story_synopsis.dart';

/// `/tools/stories/:setId/:episodeId`: one episode as a text.
class StoryReaderScreen extends ConsumerWidget {
  const StoryReaderScreen({
    required this.setId,
    required this.episodeId,
    super.key,
  });

  static const routeName = 'story-episode';

  final String setId;

  /// See `storyEpisodeIdOf`.
  final String episodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final data = ref.watch(storiesDataProvider).orLoading;
    final set = data.valueOrNull?.set(setId);
    final region =
        storyTextRegion(set?.unreleasedSource, ref.watch(regionProvider));
    final index = set?.indexOf(episodeId) ?? -1;
    final episode = index < 0 ? null : set!.episodes[index];

    Widget top(Widget child) => SingleChildScrollView(child: child);
    final loading = top(RdToolLoading(i18n: i18n));

    return RdToolPage(
      title: episode == null
          ? (set?.name ?? i18n.t(storiesTool.titleKey))
          : storyEpisodeTitle(set!, episode),
      subtitle: episode == null
          ? null
          : [set!.name, if (episode.tag.isNotEmpty) episode.tag].join(' · '),
      backTooltip: i18n.t('kit.back'),
      backFallback: set == null ? storiesTool.path : storySetPath(setId),
      scrollable: false,
      actions: [
        RdIconButton(
          key: const Key('story-settings'),
          icon: Icons.text_fields,
          tooltip: i18n.t('stories.settings.title'),
          onPressed: () => showStorySettings(context, i18n),
        ),
      ],
      child: data.when(
        skipLoadingOnReload: true,
        loading: () => loading,
        error: (error, _) => top(
          ToolFailureView(
            i18n: i18n,
            error: error,
            onRetry: () => ref.invalidate(storiesDataOfProvider),
          ),
        ),
        data: (data) {
          if (set == null || episode == null) {
            return StoryMissing(i18n: i18n);
          }
          final loaded = ref.watch(
            storiesControllerProvider.select((stories) => stories.loaded),
          );
          final key = (region, episode.script);
          return ref.watch(storyScriptOfProvider(key)).orWaiting.when(
                loading: () => loading,
                error: (error, _) => top(
                  ToolFailureView(
                    i18n: i18n,
                    error: error,
                    onRetry: () => ref.invalidate(storyScriptOfProvider(key)),
                  ),
                ),
                data: (script) => !loaded
                    ? loading
                    : _Reader(
                        // The page stays when another episode replaces this
                        // one; its place does not.
                        key: ValueKey(key),
                        data: data,
                        set: set,
                        index: index,
                        script: script ?? const StoryScript(),
                        i18n: i18n,
                      ),
              );
        },
      ),
    );
  }
}

extension on AsyncValue<StoryScript?> {
  /// This, but loading while a failed one is asked for again. Null is an
  /// answer here, so `orLoading` does not fit.
  AsyncValue<StoryScript?> get orWaiting =>
      isLoading && hasError ? const AsyncLoading() : this;
}

/// The text column is no wider than this: about 45 Korean or 90 Latin
/// letters.
const _textWidth = 720.0;

class _Reader extends ConsumerStatefulWidget {
  const _Reader({
    required this.data,
    required this.set,
    required this.index,
    required this.script,
    required this.i18n,
    super.key,
  });

  final StoriesData data;
  final StorySet set;
  final int index;

  /// Empty when there is no text upstream.
  final StoryScript script;
  final NexusI18n i18n;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> {
  static const _center = Key('story-center');

  final _viewport = GlobalKey();
  final _end = GlobalKey();

  /// The blocks that are built, by their place.
  final _built = <int, BuildContext>{};

  final _openPictures = <String>{};
  final _branches = <String, bool>{};

  /// The block the text was opened at: the list grows up and down from it,
  /// so a place in the middle needs no height of what is above.
  late int _start;

  /// Counts the times the text was opened anew, at another block.
  int _opening = 0;

  /// Whether the way back to the beginning is offered: from opening the text
  /// in the middle until the first scroll, then it would be in the way.
  late bool _offersStart;

  /// The block at the top now.
  late int _top;
  bool _finished = false;

  StoryEpisode get _episode => widget.set.episodes[widget.index];
  List<StoryBlock> get _blocks => widget.script.blocks;
  bool get _hasText => !widget.script.isEmpty;

  @override
  void initState() {
    super.initState();
    final place =
        ref.read(storiesControllerProvider).state.places[widget.set.id];
    // A finished episode is read again from its beginning.
    _start = _hasText &&
            place != null &&
            place.episodeId == _episode.id &&
            !place.finished &&
            place.block < _blocks.length
        ? place.block
        : 0;
    _top = _start;
    _offersStart = _start > 0;
    _noteSoon();
  }

  /// Opens the text anew at [block].
  void _openAt(int block) {
    setState(() {
      _start = block;
      _top = block;
      _offersStart = false;
      _opening++;
    });
    _noteSoon();
  }

  /// After the next frame: a scroll ends before its last step is laid out.
  void _noteSoon() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) {
          _note();
        }
      })
      ..ensureVisualUpdate();
  }

  /// Keeps the place the page shows now.
  void _note() {
    if (!_hasText) {
      return;
    }
    final viewport = _viewport.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) {
      return;
    }
    double edge(BuildContext context, {required bool bottom}) {
      final box = context.findRenderObject()! as RenderBox;
      return box
          .localToGlobal(
            bottom ? Offset(0, box.size.height) : Offset.zero,
            ancestor: viewport,
          )
          .dy;
    }

    // Half a line of a block is not worth going back to.
    const margin = 12.0;
    int? top;
    for (final MapEntry(key: index, value: context) in _built.entries) {
      if ((top == null || index < top) &&
          edge(context, bottom: true) > margin) {
        top = index;
      }
    }
    _top = top ?? _blocks.length - 1;
    if (_end.currentContext case final end?) {
      _finished |= edge(end, bottom: false) <= viewport.size.height;
    }
    ref.read(storiesControllerProvider).setPlace(
          widget.set.id,
          StoryPlace(
            _episode.id,
            block: _finished ? 0 : _top,
            finished: _finished,
          ),
        );
  }

  @override
  Widget build(BuildContext context) {
    // Not the whole state, which changes with every scroll.
    final (fontSize, doctorName, scenePictures) = ref.watch(
      storiesControllerProvider.select(
        (stories) => (
          stories.state.fontSize,
          stories.state.doctorName,
          stories.state.scenePictures,
        ),
      ),
    );
    // Every height changes with these, so the text is opened anew where it
    // is.
    ref.listen(
      storiesControllerProvider.select(
        (stories) => (stories.state.fontSize, stories.state.scenePictures),
      ),
      (_, __) => _openAt(_top),
    );
    final style = StoryBlockStyle(
      i18n: widget.i18n,
      operators:
          ref.watch(storyOperatorsProvider).valueOrNull ?? StoryOperators.empty,
      source: widget.set.unreleasedSource,
      fontSize: fontSize.toDouble(),
      doctorName: doctorName,
      scenePictures: scenePictures,
      openPictures: _openPictures,
      branches: _branches,
      onSpeaker: (operator) => unawaited(
        showStorySpeaker(context, operator: operator, i18n: widget.i18n),
      ),
    );

    Widget block(int index) => _Column(
          child: _Built(
            index: index,
            built: _built,
            child: StoryBlockView(
              key: ValueKey('story-block-$index'),
              block: _blocks[index],
              place: '$index',
              showsSpeaker:
                  index == _start || storyShowsSpeaker(_blocks, index),
              style: style,
            ),
          ),
        );

    final head = SliverToBoxAdapter(
      key: _start == 0 ? _center : null,
      child: _Column(
        child: _Head(set: widget.set, episode: _episode, i18n: widget.i18n),
      ),
    );
    return NotificationListener<ScrollEndNotification>(
      onNotification: (_) {
        _noteSoon();
        if (_offersStart) {
          setState(() => _offersStart = false);
        }
        return false;
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomScrollView(
              key: ValueKey(_opening),
              center: _center,
              slivers: [
                head,
                if (_hasText) ...[
                  if (_start > 0)
                    SliverList.builder(
                      itemCount: _start,
                      itemBuilder: (_, index) => block(_start - 1 - index),
                    ),
                  SliverList.builder(
                    key: _start == 0 ? null : _center,
                    itemCount: _blocks.length - _start,
                    itemBuilder: (_, index) => block(_start + index),
                  ),
                ] else
                  SliverToBoxAdapter(
                    child: _Column(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: RdStatePanel(
                          kind: RdStateKind.empty,
                          title: widget.i18n.t('stories.reader.noText'),
                          message: widget.i18n.t('stories.reader.noTextNote'),
                        ),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: _Column(
                    child: _End(
                      key: _end,
                      data: widget.data,
                      set: widget.set,
                      index: widget.index,
                      i18n: widget.i18n,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(child: SizedBox.expand(key: _viewport)),
          ),
          if (_offersStart)
            Align(
              alignment: Alignment.bottomRight,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: RdButton(
                  key: const Key('story-to-start'),
                  label: widget.i18n.t('stories.reader.toStart'),
                  icon: Icons.vertical_align_top,
                  onPressed: () => _openAt(0),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tells [built] that the block [index] is on the page.
class _Built extends StatefulWidget {
  const _Built({required this.index, required this.built, required this.child});

  final int index;
  final Map<int, BuildContext> built;
  final Widget child;

  @override
  State<_Built> createState() => _BuiltState();
}

class _BuiltState extends State<_Built> {
  @override
  void initState() {
    super.initState();
    widget.built[widget.index] = context;
  }

  @override
  void didUpdateWidget(_Built oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _leave(oldWidget.index);
      widget.built[widget.index] = context;
    }
  }

  @override
  void dispose() {
    _leave(widget.index);
    super.dispose();
  }

  /// Another one may have taken the place already.
  void _leave(int index) {
    if (identical(widget.built[index], context)) {
      widget.built.remove(index);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Column extends StatelessWidget {
  const _Column({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _textWidth),
          child: SizedBox(width: double.infinity, child: child),
        ),
      );
}

class _Head extends ConsumerWidget {
  const _Head({
    required this.set,
    required this.episode,
    required this.i18n,
  });

  final StorySet set;
  final StoryEpisode episode;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Phones show the title on one line and no subtitle.
    final compact = context.rdLayout == RdLayout.compact;
    final stages = ref.watch(storyStagesProvider).valueOrNull;
    // The stage of a story of a region ahead is one of its coming stages.
    final stage = stages?[episode.stageId] ??
        (set.unreleasedSource == null
            ? null
            : ref
                .watch(stagesAheadProvider)
                .valueOrNull
                ?.stageOf(episode.stageId ?? ''));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (compact)
          Text.rich(
            TextSpan(
              text: storyEpisodeTitle(set, episode),
              children: [
                if (episode.tag.isNotEmpty)
                  TextSpan(text: '  ${episode.tag}', style: RdText.muted),
              ],
            ),
            style: RdText.sectionTitle,
          ),
        if (set.unreleasedSource case final source?)
          StorySourceNote(source: source, i18n: i18n, pictures: true),
        RdInset(
          color: RdColors.surface2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(i18n.t('stories.synopsis.title'), style: RdText.small),
              StorySynopsis(path: episode.info, source: set.unreleasedSource),
            ],
          ),
        ),
        if (stage != null)
          StoryLinkRow(
            key: const Key('story-stage'),
            caption: i18n.t('stories.reader.stage'),
            label: [
              stage.code,
              if (stage.name.isNotEmpty) stage.name,
            ].join(' '),
            onTap: () => context.push(StagesScreen.detailPath(stage.stageId)),
          ),
      ],
    );
  }
}

/// The location of the page under the one on top.
String? _pageBelow(BuildContext context) {
  final pages = <String>[];
  void visit(List<RouteMatchBase> matches) {
    for (final match in matches) {
      if (match is ShellRouteMatch) {
        visit(match.matches);
      } else {
        pages.add(match.matchedLocation);
      }
    }
  }

  visit(GoRouter.of(context).routerDelegate.currentConfiguration.matches);
  return pages.elementAtOrNull(pages.length - 2);
}

/// Where to go from the end of an episode.
class _End extends StatelessWidget {
  const _End({
    required this.data,
    required this.set,
    required this.index,
    required this.i18n,
    super.key,
  });

  final StoriesData data;
  final StorySet set;
  final int index;
  final NexusI18n i18n;

  void _open(BuildContext context, StoryEpisode episode) => openInWorkspace(
        context,
        storyEpisodePath(set.id, episode.id),
        paneOpen: true,
      );

  /// Back to the set where the reader was opened from it. Opened from the
  /// list, the search or another page, the set takes the reader's place.
  void _openSet(BuildContext context) {
    final path = storySetPath(set.id);
    if (!context.canPop()) {
      context.go(path);
    } else if (_pageBelow(context) == path) {
      context.pop();
    } else {
      context.pushReplacement(path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final previous = index == 0 ? null : set.episodes[index - 1];
    final next = set.episodes.elementAtOrNull(index + 1);
    final place = data.placeOf(set.id);
    final nextSet = place == null || place.line.independent
        ? null
        : data.set(
            place.line.steps.elementAtOrNull(place.index + 1)?.setId ?? '',
          );
    return Padding(
      padding: EdgeInsets.only(top: 36, bottom: rdPagePadding(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const Divider(height: 1, thickness: 1, color: RdColors.border),
          const SizedBox(height: 4),
          if (next != null)
            StoryLinkRow(
              key: const Key('story-next'),
              caption: i18n.t('stories.reader.next'),
              label: storyEpisodeTitle(set, next),
              note: next.tag,
              onTap: () => _open(context, next),
            )
          else ...[
            Text(
              i18n.t('stories.reader.end'),
              textAlign: TextAlign.center,
              style: RdText.muted,
            ),
            if (nextSet != null)
              StoryLinkRow(
                key: const Key('story-next-set'),
                caption: i18n.t(
                  'stories.reader.nextSet',
                  {'line': place!.line.name},
                ),
                label: nextSet.name,
                badge: StorySourceBadge.inLine(i18n, nextSet.unreleasedSource),
                onTap: () => context.push(storySetPath(nextSet.id)),
              ),
          ],
          if (previous != null)
            StoryLinkRow(
              key: const Key('story-previous'),
              caption: i18n.t('stories.reader.previous'),
              label: storyEpisodeTitle(set, previous),
              note: previous.tag,
              onTap: () => _open(context, previous),
            ),
          RdButton(
            key: const Key('story-to-set'),
            label: i18n.t('stories.reader.toSet'),
            variant: RdButtonVariant.ghost,
            onPressed: () => _openSet(context),
          ),
        ],
      ),
    );
  }
}
