import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../domain/packs/stories.dart';
import '../../../domain/packs/story_cast.dart';
import '../../../i18n/nexus_i18n.dart';
import '../../../ui/redesign/rd_widgets.dart';
import '../../shared/number_format.dart';
import '../../shared/story_cast.dart';
import '../stories_format.dart';

/// Our own number: two of three sets have no more speakers, and it is six
/// rows on a phone. The others show the rest in a sheet.
const storyCastShown = 12;

/// Who speaks in a story set, on the page of the set
/// (`storyCastOfProvider`). It opens by a tap, as it tells who appears, and
/// downloads the pack only then.
class StoryCastSection extends ConsumerStatefulWidget {
  const StoryCastSection({required this.setId, super.key});

  final String setId;

  /// The section for the page of [set]; null while the region has no cast,
  /// so that the page leaves no gap for it. The page watches with [ref] what
  /// this reads.
  static Widget? maybeOf(WidgetRef ref, StorySet set) {
    // The pack has the region's own stories only.
    if (set.unreleasedSource != null ||
        !(ref.watch(storyCastListedProvider).valueOrNull ?? false)) {
      return null;
    }
    return StoryCastSection(key: ValueKey(set.id), setId: set.id);
  }

  @override
  ConsumerState<StoryCastSection> createState() => _StoryCastSectionState();
}

class _StoryCastSectionState extends ConsumerState<StoryCastSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    // As in the cards around it (`RdCard.tile`).
    final side = context.rdLayout == RdLayout.compact ? 14.0 : 18.0;
    return Material(
      color: RdColors.card,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(RdRadii.card),
        side: const BorderSide(color: RdColors.line2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: InkWell(
              key: const Key('story-cast-toggle'),
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: side, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            i18n.t('story_cast.title'),
                            style: RdText.sectionTitle,
                          ),
                          if (!_open)
                            Text(
                              i18n.t('story_cast.spoiler'),
                              style: RdText.small,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: RdColors.text3,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: EdgeInsets.fromLTRB(side, 0, side, side),
              child: _opened(i18n),
            ),
        ],
      ),
    );
  }

  Widget _opened(NexusI18n i18n) {
    final cast = ref.watch(storyCastProvider);
    if (cast.valueOrNull case final data?) {
      final speakers = data.ofSet(widget.setId);
      return speakers.isEmpty
          ? Text(i18n.t('story_cast.nobody'), style: RdText.muted)
          : _Cast(speakers: speakers, i18n: i18n);
    }
    if (cast.isLoading && !cast.hasError) {
      return Semantics(
        label: i18n.t('kit.loading'),
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: LinearProgressIndicator(
            key: Key('story-cast-loading'),
            minHeight: 3,
            color: RdColors.accent,
            backgroundColor: RdColors.surface3,
          ),
        ),
      );
    }
    return _Failed(
      i18n: i18n,
      error: cast.error,
      busy: cast.isLoading,
      onRetry: () => ref.invalidate(storyCastOfProvider),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({
    required this.i18n,
    required this.error,
    required this.busy,
    required this.onRetry,
  });

  final NexusI18n i18n;
  final Object? error;
  final bool busy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(i18n.t('story_cast.failed'), style: RdText.muted),
              if (error != null)
                Text(failureText(i18n, error), style: RdText.small),
            ],
          ),
        ),
        const SizedBox(width: 10),
        RdButton(
          key: const Key('story-cast-retry'),
          label: i18n.t('kit.retry'),
          busy: busy,
          onPressed: onRetry,
        ),
      ],
    );
  }
}

/// The speakers with most lines, and the way to all of them.
class _Cast extends StatelessWidget {
  const _Cast({required this.speakers, required this.i18n});

  final List<StorySpeaker> speakers;
  final NexusI18n i18n;

  @override
  Widget build(BuildContext context) {
    final more = speakers.length > storyCastShown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 10,
      children: [
        if (more)
          Text(
            i18n.t('story_cast.most', {'count': storyCastShown}),
            style: RdText.small,
          ),
        RdAutoGrid(
          minTileWidth: MediaQuery.textScalerOf(context).scale(140),
          maxColumns: 3,
          gap: 6,
          equalHeight: true,
          children: [
            for (final speaker in speakers.take(storyCastShown))
              _Speaker(
                speaker: speaker,
                i18n: i18n,
                onOpen: (id) => context.push(storyOperatorPath(id)),
              ),
          ],
        ),
        Text(i18n.t('story_cast.note'), style: RdText.small),
        if (more)
          RdButton(
            key: const Key('story-cast-all'),
            label: i18n.t('story_cast.all', {'count': speakers.length}),
            onPressed: () => _showAll(context),
          ),
      ],
    );
  }

  Future<void> _showAll(BuildContext context) async {
    final picked = await showRdSheet<String>(
      context: context,
      maxWidth: 480,
      builder: (sheetContext) => RdSheetFrame(
        title: i18n.t('story_cast.title'),
        closeLabel: i18n.t('common.close'),
        scrollable: false,
        child: ListView.separated(
          key: const Key('story-cast-list'),
          shrinkWrap: true,
          itemCount: speakers.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (_, index) => index == 0
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(i18n.t('story_cast.note'), style: RdText.small),
                )
              : _Speaker(
                  speaker: speakers[index - 1],
                  i18n: i18n,
                  onOpen: Navigator.of(sheetContext).pop,
                ),
        ),
      ),
    );
    if (picked != null && context.mounted) {
      await context.push(storyOperatorPath(picked));
    }
  }
}

/// A speaker with the lines, which opens the page of an operator.
class _Speaker extends StatelessWidget {
  const _Speaker({
    required this.speaker,
    required this.i18n,
    required this.onOpen,
  });

  final StorySpeaker speaker;
  final NexusI18n i18n;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final operatorId = speaker.operatorId;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(
          children: [
            ExcludeSemantics(
              child: RdPortrait(
                charId: operatorId ?? '',
                name: speaker.name,
                size: 40,
                radius: RdRadii.chip,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    speaker.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color:
                          operatorId == null ? RdColors.text2 : RdColors.text,
                    ),
                  ),
                  Text(
                    i18n.t(
                      'story_cast.lines',
                      {'count': formatWholeNumber(speaker.lines)},
                    ),
                    style: RdText.small,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (operatorId == null) {
      return MergeSemantics(child: row);
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          key: ValueKey('story-cast-$operatorId'),
          color: RdColors.surface3,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(RdRadii.control),
          child: InkWell(onTap: () => onOpen(operatorId), child: row),
        ),
      ),
    );
  }
}
