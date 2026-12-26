import 'raw_helpers.dart';

/// The parts of `handbook_info_table.json` the archive pack reads.
class RawArchiveHandbookTable {
  const RawArchiveHandbookTable({this.operators = const {}});

  /// `handbookDict` without the characters that are no operators (`npc_`).
  final Map<String, List<RawArchiveSection>> operators;

  factory RawArchiveHandbookTable.fromJson(Map<String, Object?> json) {
    return RawArchiveHandbookTable(
      operators: {
        for (final MapEntry(:key, :value)
            in rawMap(json['handbookDict']).entries)
          if (key.startsWith('char_'))
            key: rawListOf(
              rawMap(value)['storyTextAudio'],
              RawArchiveSection.fromJson,
            ),
      },
    );
  }
}

/// One `storyTextAudio` entry with its one story.
class RawArchiveSection {
  const RawArchiveSection({
    this.title = '',
    this.text = '',
    this.unlockType = '',
    this.unlockParams = const [],
    this.patchIds = const [],
  });

  final String title;
  final String text;

  /// `DIRECT`, `FAVOR`, `AWAKE` or `PATCH`.
  final String unlockType;

  /// `unLockParam`, split at its semicolons (`2;1`).
  final List<String> unlockParams;

  /// The operator's forms the section is about; only Amiya's have any.
  final List<String> patchIds;

  factory RawArchiveSection.fromJson(Map<String, Object?> json) {
    final stories = rawListOf(json['stories'], (story) => story);
    final story = stories.isEmpty ? const <String, Object?>{} : stories.first;
    final param = rawString(story, 'unLockParam');
    return RawArchiveSection(
      title: rawString(json, 'storyTitle'),
      // Every section of the tables has one story; a second one would only
      // add text.
      text: [
        for (final story in stories) rawString(story, 'storyText'),
      ].join('\n\n'),
      unlockType: rawString(story, 'unLockType'),
      unlockParams: param.isEmpty ? const [] : param.split(';'),
      patchIds: rawStringList(story['patchIdList']),
    );
  }
}
