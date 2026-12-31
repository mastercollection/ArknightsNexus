import 'raw_helpers.dart';

/// The operator of each set of operator stories, by set id, from the
/// `handbookAvgList` of `handbook_info_table.json`.
Map<String, String> rawStoryOperators(Map<String, Object?> json) => {
      for (final MapEntry(key: operatorId, :value)
          in rawMap(json['handbookDict']).entries)
        for (final setId in rawListOf(
          rawMap(value)['handbookAvgList'],
          (story) => rawString(story, 'storySetId'),
        ))
          if (setId.isNotEmpty) setId: operatorId,
    };
