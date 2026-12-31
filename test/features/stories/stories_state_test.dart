import 'dart:convert';

import 'package:arknight_nexus/features/stories/stories_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  StoriesState reload(StoriesState state) => StoriesState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Map<String, Object?>,
      );

  test('is empty until something is changed', () {
    expect(const StoriesState().toJson(), isEmpty);
    final state = StoriesState.fromJson(null);
    expect(state.fontSize, StoriesState.defaultFontSize);
    expect(state.scenePictures, isFalse);
  });

  test('survives saving, the last read set at the end', () {
    final state = reload(
      const StoriesState(fontSize: 20, doctorName: '이름', scenePictures: true)
          .withPlace('main_1', const StoryPlace('a', block: 7))
          .withPlace('main_6', const StoryPlace('b', finished: true))
          .withPlace('main_1', const StoryPlace('c', block: 3)),
    );
    expect(state.fontSize, 20);
    expect(state.doctorName, '이름');
    expect(state.scenePictures, isTrue);
    expect(state.places, {
      'main_6': const StoryPlace('b', finished: true),
      'main_1': const StoryPlace('c', block: 3),
    });
    expect(state.places.keys.last, 'main_1');
  });

  test('keeps the 200 sets read last, within what a tool may store', () {
    var state = const StoriesState();
    for (var i = 0; i < 230; i++) {
      state = state.withPlace(
        'story_longest_operator_name_set_$i',
        StoryPlace('story_longest_operator_name_$i', block: 600),
      );
    }
    expect(state.places, hasLength(StoriesState.maxPlaces));
    expect(state.places.keys.first, 'story_longest_operator_name_set_30');
    expect(utf8.encode(jsonEncode(state.toJson())).length, lessThan(32 * 1024));
  });

  test('leaves out what makes no sense', () {
    final state = StoriesState.fromJson(const {
      'font': 900,
      'doctor': 'a\nvery  long name that nobody has',
      'scenes': 'yes',
      'sets': [
        ['main_1', 'a', 2],
        ['main_2', 'a', -5],
        ['main_3', 4, 2],
        ['main_4'],
        7,
      ],
    });
    expect(state.fontSize, StoriesState.maxFontSize);
    expect(state.doctorName, 'a very long name tha');
    expect(state.scenePictures, isFalse);
    expect(state.places.keys, ['main_1']);
    expect(StoriesState.fromJson(const {'sets': 3}).places, isEmpty);
  });
}
