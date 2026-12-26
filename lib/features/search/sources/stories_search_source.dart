import 'package:flutter/material.dart';

import 'search_source.dart';

/// Stories by title. W3-STORIES builds this source.
class StoriesSearchSource extends UnavailableSearchSource {
  const StoriesSearchSource();

  @override
  String get id => 'stories';

  @override
  String get titleKey => 'search.group.stories';

  @override
  IconData get icon => Icons.menu_book_outlined;
}
