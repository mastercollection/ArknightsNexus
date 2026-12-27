/// An episode's script as the reader shows it: what is said, told and drawn,
/// without the commands that move sprites and play sounds.
class StoryScript {
  const StoryScript({this.blocks = const []});

  final List<StoryBlock> blocks;

  /// Nothing to read: the file has commands only.
  bool get isEmpty => blocks.every((block) => block is StoryScene);
}

/// Where the player's own name for the Doctor goes; [StoryText] keeps it, the
/// reader replaces it.
const storyDoctorToken = '{@nickname}';

/// A run of text in one style.
class StorySpan {
  const StorySpan(
    this.text, {
    this.italic = false,
    this.bold = false,
    this.color,
  });

  final String text;
  final bool italic;
  final bool bold;

  /// `0xRRGGBB`, as the script asks for it; it may be unreadable on the
  /// reader's background.
  final int? color;

  @override
  bool operator ==(Object other) =>
      other is StorySpan &&
      other.text == text &&
      other.italic == italic &&
      other.bold == bold &&
      other.color == color;

  @override
  int get hashCode => Object.hash(text, italic, bold, color);

  @override
  String toString() => [
        text,
        if (italic) '<i>',
        if (bold) '<b>',
        if (color case final color?) '#${color.toRadixString(16)}',
      ].join(' ');
}

/// A text of the script: at least one span, with `\n` for a line break.
class StoryText {
  const StoryText(this.spans);

  final List<StorySpan> spans;

  /// Without the styles.
  String get plain => [for (final span in spans) span.text].join();

  @override
  String toString() => plain;
}

/// A piece of a [StoryScript].
sealed class StoryBlock {
  const StoryBlock();
}

/// Something [speaker] says.
final class StoryLine extends StoryBlock {
  const StoryLine(this.speaker, this.text);

  /// As the script writes it: often an operator's name, just as often
  /// anybody else's.
  final String speaker;
  final StoryText text;
}

/// A line without a speaker.
final class StoryNarration extends StoryBlock {
  const StoryNarration(this.text);

  final StoryText text;
}

/// Text the game writes over the picture: a place and a time, a letter, the
/// words between two scenes.
final class StoryCaption extends StoryBlock {
  const StoryCaption(this.text);

  final StoryText text;
}

/// How the parts of a [StoryPicture] make one picture.
enum StoryPictureLayout {
  /// From left to right.
  row,

  /// From top to bottom.
  column,

  /// In two columns, line by line.
  grid,
}

/// An illustration, by the ids of its parts (usually one).
final class StoryPicture extends StoryBlock {
  const StoryPicture(this.ids, {this.layout = StoryPictureLayout.row});

  final List<String> ids;

  final StoryPictureLayout layout;
}

/// The scene changes to another background.
final class StoryScene extends StoryBlock {
  const StoryScene([this.backgroundId]);

  /// Null for a plain colour (`bg_black`).
  final String? backgroundId;
}

/// The Doctor's possible answers, and what each leads to.
final class StoryChoice extends StoryBlock {
  const StoryChoice(this.options, {this.branches = const []});

  final List<StoryText> options;

  /// Empty when every answer leads on to the same text.
  final List<StoryBranch> branches;
}

/// What follows some of the answers of a [StoryChoice].
class StoryBranch {
  const StoryBranch(this.options, this.blocks);

  /// The places of its answers in [StoryChoice.options].
  final List<int> options;
  final List<StoryBlock> blocks;
}
