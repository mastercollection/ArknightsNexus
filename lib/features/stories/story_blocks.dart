import 'package:flutter/material.dart';

import '../../domain/operator.dart';
import '../../domain/story_script.dart';
import '../../i18n/nexus_i18n.dart';
import '../../ui/redesign/rd_widgets.dart';
import 'stories_format.dart';
import 'stories_providers.dart';
import 'story_picture.dart';
import 'story_source.dart';

/// What the blocks of a page have in common.
class StoryBlockStyle {
  const StoryBlockStyle({
    required this.i18n,
    required this.operators,
    required this.fontSize,
    required this.doctorName,
    required this.scenePictures,
    required this.openPictures,
    required this.branches,
    required this.onSpeaker,
    this.source,
  });

  final NexusI18n i18n;
  final StoryOperators operators;

  /// The region ahead the script comes from; null for the page's own.
  final String? source;
  final double fontSize;

  /// Empty for the game's own word.
  final String doctorName;
  final bool scenePictures;

  /// See [StoryPictureView.opened].
  final Set<String> openPictures;

  /// Whether a branch is open, by its place; the ones never tapped are not
  /// in here. Kept by the page like [openPictures].
  final Map<String, bool> branches;
  final ValueChanged<OperatorDetail> onSpeaker;

  InlineSpan span(StoryText text) => storyTextSpan(
        text,
        doctorName: doctorName,
        doctorWord: storyDoctorWord(i18n, source),
      );
}

/// Whether the block at [index] says who speaks: not when the same speaker
/// just did.
bool storyShowsSpeaker(List<StoryBlock> blocks, int index) {
  final block = blocks[index];
  final before = index == 0 ? null : blocks[index - 1];
  return block is StoryLine &&
      !(before is StoryLine && before.speaker == block.speaker);
}

/// One block of a script, or of a branch in it.
class StoryBlockView extends StatelessWidget {
  const StoryBlockView({
    required this.block,
    required this.place,
    required this.style,
    this.showsSpeaker = true,
    super.key,
  });

  final StoryBlock block;

  /// Where the block is in the script, branches included.
  final String place;
  final StoryBlockStyle style;
  final bool showsSpeaker;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize;
    final body = TextStyle(fontSize: size, height: 1.7, color: RdColors.text);
    return switch (block) {
      StoryLine(:final speaker, :final text) => Padding(
          padding: EdgeInsets.only(top: showsSpeaker ? 18 : 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showsSpeaker) _Speaker(speaker: speaker, style: style),
              Text.rich(style.span(text), style: body),
            ],
          ),
        ),
      StoryNarration(:final text) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Text.rich(
            style.span(text),
            style: body.copyWith(color: RdColors.text2),
          ),
        ),
      StoryCaption(:final text) => Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 4),
          child: Center(
            child: Text.rich(
              style.span(text),
              textAlign: TextAlign.center,
              style: body.copyWith(color: RdColors.accentText),
            ),
          ),
        ),
      StoryPicture(:final ids, :final vertical) => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: StoryPictureView(
            ids: ids,
            vertical: vertical,
            opened: style.openPictures,
          ),
        ),
      StoryScene(:final backgroundId) => _Scene(
          backgroundId: backgroundId,
          style: style,
        ),
      final StoryChoice choice => Padding(
          padding: const EdgeInsets.only(top: 18),
          child: _Choice(choice: choice, place: place, style: style),
        ),
    };
  }
}

class _Speaker extends StatelessWidget {
  const _Speaker({required this.speaker, required this.style});

  final String speaker;
  final StoryBlockStyle style;

  @override
  Widget build(BuildContext context) {
    final operator = style.operators.named(speaker, source: style.source);
    // The scripts call the Doctor by name as well.
    final name = storyWithDoctor(
      speaker,
      name: style.doctorName,
      word: storyDoctorWord(style.i18n, style.source),
    );
    final text = Text(
      name,
      style: TextStyle(
        fontSize: style.fontSize - 2,
        height: 1.5,
        fontWeight: FontWeight.w700,
        color: operator == null ? RdColors.text3 : RdColors.link,
      ),
    );
    if (operator == null) {
      return text;
    }
    return Semantics(
      button: true,
      label: style.i18n.t('stories.speaker.show', {'name': name}),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(RdRadii.chip),
        onTap: () => style.onSpeaker(operator),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: text,
        ),
      ),
    );
  }
}

class _Scene extends StatelessWidget {
  const _Scene({required this.backgroundId, required this.style});

  final String? backgroundId;
  final StoryBlockStyle style;

  @override
  Widget build(BuildContext context) {
    const line = Expanded(
      child: Divider(height: 1, thickness: 1, color: RdColors.border),
    );
    final backgroundId = this.backgroundId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 30, bottom: 12),
          child: Semantics(
            label: style.i18n.t('stories.reader.scene'),
            child: const Row(
              spacing: 12,
              children: [
                line,
                Icon(Icons.diamond_outlined, size: 10, color: RdColors.handle),
                line,
              ],
            ),
          ),
        ),
        if (style.scenePictures && backgroundId != null)
          StoryPictureView(
            ids: [backgroundId],
            background: true,
            opened: style.openPictures,
          ),
      ],
    );
  }
}

/// The Doctor's answers. Where they lead to different texts, all of these
/// are here, each under its answers: the first open, the others closed.
class _Choice extends StatefulWidget {
  const _Choice({
    required this.choice,
    required this.place,
    required this.style,
  });

  final StoryChoice choice;
  final String place;
  final StoryBlockStyle style;

  @override
  State<_Choice> createState() => _ChoiceState();
}

class _ChoiceState extends State<_Choice> {
  @override
  Widget build(BuildContext context) {
    final options = widget.choice.options;
    final branches = widget.choice.branches;
    final withText = {for (final branch in branches) ...branch.options};
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: RdColors.surface2,
        borderRadius: BorderRadius.circular(RdRadii.control),
        border: Border.all(color: RdColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.style.i18n.t('stories.reader.choice'),
            style: RdText.small,
          ),
          for (final (index, branch) in branches.indexed)
            _branch(index, branch),
          for (final (index, option) in options.indexed)
            if (!withText.contains(index)) _option(option),
        ],
      ),
    );
  }

  Widget _option(StoryText option) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: widget.style.fontSize * 0.55),
              child: const Icon(
                Icons.circle,
                size: 6,
                color: RdColors.accent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                widget.style.span(option),
                style: TextStyle(
                  fontSize: widget.style.fontSize,
                  height: 1.5,
                  color: RdColors.text,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _branch(int index, StoryBranch branch) {
    final key = '${widget.place}.$index';
    final open = widget.style.branches[key] ?? index == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          hint: widget.style.i18n.t('stories.reader.branch'),
          child: InkWell(
            key: ValueKey('story-branch-$key'),
            borderRadius: BorderRadius.circular(RdRadii.chip),
            onTap: () => setState(() {
              widget.style.branches[key] = !open;
            }),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final option in branch.options)
                          _option(widget.choice.options[option]),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    open ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: RdColors.text3,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Container(
            margin: const EdgeInsets.only(left: 2, top: 4, bottom: 8),
            padding: const EdgeInsets.only(left: 13),
            decoration: const BoxDecoration(
              border: Border(
                left: BorderSide(color: RdColors.accentLine, width: 2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (at, block) in branch.blocks.indexed)
                  StoryBlockView(
                    block: block,
                    place: '$key.$at',
                    style: widget.style,
                    showsSpeaker: storyShowsSpeaker(branch.blocks, at),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
